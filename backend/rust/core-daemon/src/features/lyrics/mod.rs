use crate::infrastructure::job::JobRegistry;
mod providers;
mod words;

use crate::infrastructure::network::NetworkClient;
use crate::infrastructure::storage::atomic_write;
use anyhow::{Context, Result, bail};
use regex::Regex;
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use std::collections::BTreeSet;
use std::path::PathBuf;
use std::sync::LazyLock;
use std::time::{Duration, SystemTime, UNIX_EPOCH};
use tokio::sync::Mutex;
use tokio::task::JoinSet;
use tokio_util::sync::CancellationToken;
use unicode_casefold::UnicodeCaseFold;
use unicode_normalization::{UnicodeNormalization, char::is_combining_mark};
pub use words::{normalize_lines, word_lines};

#[derive(Clone)]
pub struct LyricsBackend {
    jobs: JobRegistry,
    network: NetworkClient,
}

impl LyricsBackend {
    pub fn new(jobs: JobRegistry, network: NetworkClient) -> Self {
        Self { jobs, network }
    }

    pub async fn request(&self, mut params: Value) -> Result<Value> {
        let job_id = JobRegistry::take_job_id(&mut params);
        let job = self.jobs.begin(job_id.as_deref());
        Box::pin(lookup(&self.network, params, job.cancellation())).await
    }
}

static CACHE_LOCK: Mutex<()> = Mutex::const_new(());
static STAMP: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"\[(\d+):([0-5]?\d(?:\.\d+)?)\]").unwrap());
static OFFSET: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"(?i)\[offset:\s*([+-]?\d+)\]").unwrap());
static META: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"(?i)^\[[a-z]+:.*\]$").unwrap());
static NORMAL: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"[^\w]+").unwrap());
static MASKED: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"[^\w*]+").unwrap());
static ARTISTS: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"(?i),|;| & | feat\.? | ft\.? ").unwrap());
static MASK_RUN: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"\*+").unwrap());

pub fn normalized(value: &str, keep_masks: bool) -> String {
    let decomposed: String = value
        .case_fold()
        .nfkd()
        .filter(|character| !is_combining_mark(*character))
        .map(|character| {
            if character == '\u{111}' {
                'd'
            } else {
                character
            }
        })
        .collect();
    let pattern = if keep_masks { &*MASKED } else { &*NORMAL };
    pattern
        .replace_all(&decomposed, " ")
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
}

pub(super) fn text<'a>(value: &'a Value, key: &str) -> &'a str {
    value[key].as_str().unwrap_or("")
}
pub(super) fn number(value: &Value) -> f64 {
    value
        .as_f64()
        .or_else(|| value.as_str().and_then(|value| value.parse().ok()))
        .filter(|value| value.is_finite() && *value > 0.0)
        .unwrap_or(0.0)
}
fn artists(value: &str) -> Vec<String> {
    ARTISTS
        .split(value)
        .map(|value| normalized(value, false))
        .filter(|value| !value.is_empty())
        .collect()
}
fn strip_translation(value: &str) -> String {
    value
        .lines()
        .map(|line| line.split('^').next().unwrap_or("").trim_end())
        .collect::<Vec<_>>()
        .join("\n")
        .trim()
        .to_string()
}

fn title_matches(track: &Value, record: &Value) -> bool {
    let wanted = normalized(text(track, "title"), true);
    let actual = normalized(text(record, "trackName"), true);
    if normalized(&wanted, false).is_empty() || normalized(&actual, false).is_empty() {
        return false;
    }
    if wanted == actual {
        return true;
    }
    let album = normalized(text(track, "album"), false);
    if album.is_empty()
        || album != normalized(text(record, "albumName"), false)
        || number(&track["duration"]) == 0.0
        || number(&record["duration"]) == 0.0
        || (number(&track["duration"]) - number(&record["duration"])).abs() > 1.0
    {
        return false;
    }
    [(&wanted, &actual), (&actual, &wanted)]
        .iter()
        .any(|(masked, title)| {
            if !masked.contains('*')
                || title.contains('*')
                || masked
                    .chars()
                    .filter(|character| !character.is_whitespace() && *character != '*')
                    .count()
                    < 3
            {
                return false;
            }
            let pattern = MASK_RUN
                .split(masked)
                .map(regex::escape)
                .collect::<Vec<_>>()
                .join(r"\w+");
            Regex::new(&format!("^(?:{pattern})$")).is_ok_and(|pattern| pattern.is_match(title))
        })
}

pub(super) fn match_score(track: &Value, record: &Value) -> Option<f64> {
    if !title_matches(track, record) {
        return None;
    }
    let wanted = artists(text(track, "artist"));
    let actual = artists(text(record, "artistName"));
    if wanted.is_empty() || !actual.contains(&wanted[0]) {
        return None;
    }
    let duration = number(&record["duration"]);
    let expected = number(&track["duration"]);
    let difference = (duration - expected).abs();
    if expected > 0.0 && (duration == 0.0 || difference > (expected * 0.015).clamp(3.0, 6.0)) {
        return None;
    }
    let bonus = if normalized(text(track, "album"), false)
        == normalized(text(record, "albumName"), false)
    {
        5.0
    } else {
        0.0
    };
    Some(100.0 + bonus - difference)
}

pub fn clean_lyrics(value: &str, duration: f64) -> (String, String) {
    let decoded = html_escape::decode_html_entities(value);
    let offset = OFFSET
        .captures(&decoded)
        .and_then(|found| found[1].parse::<f64>().ok())
        .unwrap_or(0.0)
        / 1000.0;
    let mut lines = BTreeSet::new();
    let mut plain = Vec::new();
    for row in decoded.trim().lines() {
        let content = strip_translation(&STAMP.replace_all(row, ""));
        if content.is_empty() || META.is_match(&content) {
            continue;
        }
        plain.push(content.clone());
        for stamp in STAMP.captures_iter(row) {
            let (Ok(minutes), Ok(seconds)) = (stamp[1].parse::<f64>(), stamp[2].parse::<f64>())
            else {
                continue;
            };
            let position = (minutes * 60.0 + seconds + offset).max(0.0);
            if position.is_finite() && (duration == 0.0 || position <= duration + 3.0) {
                lines.insert(((position * 100.0).round_ties_even() as i64, content.clone()));
            }
        }
    }
    let synced = if lines
        .iter()
        .map(|(position, _)| position)
        .collect::<BTreeSet<_>>()
        .len()
        < 2
    {
        String::new()
    } else {
        lines
            .iter()
            .map(|(position, content)| {
                format!(
                    "[{:02}:{:02}.{:02}]{}",
                    position / 6000,
                    position / 100 % 60,
                    position % 100,
                    content
                )
            })
            .collect::<Vec<_>>()
            .join("\n")
    };
    (plain.join("\n"), synced)
}

pub fn prepare_record(track: &Value, record: &Value, source: &str) -> Option<Value> {
    let score = match_score(track, record)?;
    let content = if !text(record, "syncedLyrics").is_empty() {
        text(record, "syncedLyrics")
    } else {
        text(record, "plainLyrics")
    };
    let (mut plain, mut synced) = clean_lyrics(content, number(&track["duration"]));
    let words = word_lines(record, number(&track["duration"]));
    if !words.is_empty() {
        synced = words::line_lrc(&words);
        plain = words
            .iter()
            .map(|line| text(line, "text"))
            .collect::<Vec<_>>()
            .join("\n");
    }
    if plain.is_empty() && synced.is_empty() && record["instrumental"] != true {
        return None;
    }
    let source_plain = strip_translation(text(record, "plainLyrics"));
    Some(
        json!({"plainLyrics":if source_plain.is_empty() { &plain } else { &source_plain }, "syncedLyrics":synced, "wordLines":words, "instrumental":record["instrumental"] == true && plain.is_empty() && synced.is_empty(), "source":source, "score":score}),
    )
}

pub(super) fn has_words(record: &Value) -> bool {
    record["wordLines"]
        .as_array()
        .is_some_and(|words| !words.is_empty())
}
fn rank(record: &Value) -> (bool, bool, bool) {
    (
        has_words(record),
        !text(record, "syncedLyrics").is_empty(),
        !text(record, "plainLyrics").is_empty(),
    )
}
pub(super) fn choose(best: &mut Option<Value>, candidate: Option<Value>) {
    if let Some(candidate) = candidate {
        if best.as_ref().is_none_or(|best| {
            rank(&candidate) > rank(best)
                || (rank(&candidate) == rank(best)
                    && candidate["score"].as_f64().unwrap_or(0.0)
                        > best["score"].as_f64().unwrap_or(0.0))
        }) {
            *best = Some(candidate);
        }
    }
}

fn cache_path() -> Option<PathBuf> {
    std::env::var_os("XDG_CACHE_HOME")
        .map(PathBuf::from)
        .or_else(|| std::env::var_os("HOME").map(|home| PathBuf::from(home).join(".cache")))
        .map(|path| path.join("sownteeshell/lyrics-v4.json"))
}
fn now() -> f64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_secs_f64()
}
fn read_cache() -> Value {
    let Some(path) = cache_path() else {
        return json!({});
    };
    if !std::fs::metadata(&path).is_ok_and(|metadata| metadata.len() <= 8 * 1024 * 1024) {
        return json!({});
    }
    std::fs::read(&path)
        .ok()
        .and_then(|content| serde_json::from_slice::<Value>(&content).ok())
        .filter(Value::is_object)
        .unwrap_or_else(|| json!({}))
}

pub fn cache_key(track: &Value) -> String {
    let encoded = track
        .as_object()
        .unwrap()
        .iter()
        .map(|(key, value)| {
            let value = serde_json::to_string(value).unwrap();
            let ascii: String = value
                .chars()
                .map(|character| {
                    if character.is_ascii() {
                        character.to_string()
                    } else {
                        character
                            .encode_utf16(&mut [0; 2])
                            .iter()
                            .map(|unit| format!("\\u{unit:04x}"))
                            .collect::<String>()
                    }
                })
                .collect();
            format!("\"{key}\": {ascii}")
        })
        .collect::<Vec<_>>()
        .join(", ");
    format!("{:x}", Sha256::digest(format!("{{{encoded}}}").as_bytes()))
}

async fn save_cache(key: &str, record: &Value) {
    let Some(path) = cache_path() else { return };
    let _guard = CACHE_LOCK.lock().await;
    let mut cache = read_cache();
    cache[key] = json!({"time":now(),"record":record});
    let mut entries: Vec<_> = cache
        .as_object()
        .unwrap()
        .iter()
        .filter(|(_, value)| value.is_object())
        .collect();
    entries
        .sort_by(|(_, left), (_, right)| number(&right["time"]).total_cmp(&number(&left["time"])));
    let kept: serde_json::Map<String, Value> = entries
        .into_iter()
        .take(48)
        .map(|(key, value)| (key.clone(), value.clone()))
        .collect();
    if let Ok(encoded) = serde_json::to_string(&kept) {
        if encoded.len() <= 8 * 1024 * 1024 {
            let _ = atomic_write(&path, &encoded, Some(0o600));
        }
    }
}

pub async fn lookup(
    network: &NetworkClient,
    params: Value,
    cancellation: CancellationToken,
) -> Result<Value> {
    let title = params["title"].as_str().context("title is required")?;
    let artist = params["artist"].as_str().context("artist is required")?;
    let album = text(&params, "album");
    if [title, artist, album]
        .iter()
        .any(|value| value.len() > 4096)
    {
        bail!("Track metadata is too long");
    }
    let duration = number(&params["duration"]);
    let track = json!({"title":title,"artist":artist,"album":album,"duration":if duration == 0.0 { json!(0) } else { json!(duration) }});
    let key = cache_key(&track);
    let cache = read_cache();
    let entry = &cache[&key];
    let age = now() - number(&entry["time"]);
    let ttl = if text(&entry["record"], "syncedLyrics").is_empty() {
        3600.0
    } else {
        7.0 * 86400.0
    };
    if entry["record"].is_object() && (0.0..ttl).contains(&age) {
        return Ok(json!({"record":entry["record"],"done":true,"failed":false}));
    }
    let mut tasks = JoinSet::new();
    for provider in 0..3 {
        let client = network.client()?;
        let track = track.clone();
        tasks.spawn(async move {
            tokio::time::timeout(
                Duration::from_secs(11),
                providers::lookup(provider, client, track),
            )
            .await
            .context("Lyric provider deadline")?
        });
    }
    let (best, failures) = collect_results(tasks, cancellation).await?;
    if let Some(record) = &best {
        if !text(record, "syncedLyrics").is_empty() || failures == 0 {
            save_cache(&key, record).await;
        }
    }
    Ok(json!({"record":best,"done":true,"failed":failures==3}))
}

async fn collect_results(
    mut tasks: JoinSet<Result<Option<Value>>>,
    cancellation: CancellationToken,
) -> Result<(Option<Value>, usize)> {
    let mut best = None;
    let mut failures = 0;
    loop {
        let result = tokio::select! {
            _ = cancellation.cancelled() => bail!("Lyrics lookup cancelled"),
            result = tasks.join_next() => result,
        };
        let Some(result) = result else { break };
        match result {
            Ok(Ok(Some(record))) if has_words(&record) => {
                tasks.abort_all();
                return Ok((Some(record), failures));
            }
            Ok(Ok(record)) => choose(&mut best, record),
            _ => failures += 1,
        }
    }
    Ok((best, failures))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[tokio::test]
    async fn word_result_wins_without_waiting_for_slow_provider() {
        let mut tasks = JoinSet::new();
        tasks.spawn(async { Ok(Some(json!({"plainLyrics":"early", "score":999}))) });
        tasks.spawn(async {
            tokio::time::sleep(Duration::from_millis(10)).await;
            Ok(Some(
                json!({"wordLines":[{"text":"timed"}],"syncedLyrics":"timed","source":"karaoke"}),
            ))
        });
        tasks.spawn(async {
            tokio::time::sleep(Duration::from_secs(30)).await;
            Ok(None)
        });
        let (result, failures) = tokio::time::timeout(
            Duration::from_secs(1),
            collect_results(tasks, CancellationToken::new()),
        )
        .await
        .unwrap()
        .unwrap();
        assert_eq!(result.unwrap()["source"], "karaoke");
        assert_eq!(failures, 0);
    }

    #[tokio::test]
    async fn fallback_waits_and_keeps_best_line_result() {
        let mut tasks = JoinSet::new();
        tasks.spawn(async { Ok(Some(json!({"plainLyrics":"plain","score":200}))) });
        tasks.spawn(async {
            tokio::time::sleep(Duration::from_millis(10)).await;
            Ok(Some(
                json!({"plainLyrics":"line","syncedLyrics":"line","score":100}),
            ))
        });
        tasks.spawn(async { bail!("offline") });
        let (result, failures) = collect_results(tasks, CancellationToken::new())
            .await
            .unwrap();
        assert_eq!(result.unwrap()["syncedLyrics"], "line");
        assert_eq!(failures, 1);
    }

    #[tokio::test]
    async fn cancellation_does_not_wait_for_network() {
        let mut tasks = JoinSet::new();
        tasks.spawn(async {
            tokio::time::sleep(Duration::from_secs(30)).await;
            Ok(None)
        });
        let cancellation = CancellationToken::new();
        cancellation.cancel();
        assert!(
            tokio::time::timeout(Duration::from_secs(1), collect_results(tasks, cancellation))
                .await
                .unwrap()
                .is_err()
        );
    }

    #[tokio::test]
    async fn reports_all_provider_failures() {
        let mut tasks = JoinSet::new();
        for _ in 0..3 {
            tasks.spawn(async { bail!("offline") });
        }
        let (result, failures) = collect_results(tasks, CancellationToken::new())
            .await
            .unwrap();
        assert!(result.is_none());
        assert_eq!(failures, 3);
    }
}
