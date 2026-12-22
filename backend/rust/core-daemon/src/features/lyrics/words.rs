use regex::Regex;
use serde_json::{Value, json};
use std::sync::LazyLock;
use yaml_rust2::{
    Yaml, YamlLoader,
    scanner::{Scanner, TokenType},
};

static HEADER: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"^\[(\d+),(\d+)\]").unwrap());
static YRC: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"\((\d+),(\d+),\d+\)").unwrap());
static QRC: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"(.*?)\((\d+),(\d+)\)").unwrap());

fn milliseconds(value: &Value) -> Option<f64> {
    value
        .as_f64()
        .filter(|value| value.is_finite() && *value >= 0.0)
        .map(|value| value / 1000.0)
}

pub fn normalize_lines(lines: &Value, duration: f64) -> Vec<Value> {
    let Some(lines) = lines.as_array().filter(|lines| lines.len() <= 1500) else {
        return Vec::new();
    };
    let mut result = Vec::new();
    let mut has_words = false;
    for line in lines {
        let Some(original) = line["text"].as_str() else {
            continue;
        };
        let Some(start) = milliseconds(&line["start_ms"]) else {
            continue;
        };
        let end = milliseconds(&line["end_ms"]);
        if (!line["end_ms"].is_null() && end.is_none())
            || (duration > 0.0 && start > duration + 3.0)
        {
            continue;
        }
        let text = original.split('^').next().unwrap_or("").trim_end();
        if text.trim().is_empty() || text.chars().count() > 2000 {
            continue;
        }
        let mut words = Vec::new();
        if let Some(raw) = line["words"].as_array().filter(|words| words.len() <= 400) {
            if !original.contains('^')
                && !raw
                    .iter()
                    .any(|word| word["text"].as_str().unwrap_or("").contains('^'))
            {
                let mut valid = true;
                for (index, word) in raw.iter().enumerate() {
                    let Some(word_text) = word["text"].as_str() else {
                        valid = false;
                        break;
                    };
                    let Some(word_start) = milliseconds(&word["start_ms"]) else {
                        valid = false;
                        break;
                    };
                    let boundary = if !word["end_ms"].is_null() {
                        &word["end_ms"]
                    } else {
                        raw.get(index + 1)
                            .map(|word| &word["start_ms"])
                            .unwrap_or(&Value::Null)
                    };
                    let word_end = if boundary.is_null() {
                        end.unwrap_or(word_start)
                    } else {
                        let Some(boundary) = milliseconds(boundary) else {
                            valid = false;
                            break;
                        };
                        boundary
                    };
                    if word_end < word_start
                        || word_start < start
                        || words.last().is_some_and(|word: &Value| {
                            word_start < word["start"].as_f64().unwrap()
                        })
                        || end.is_some_and(|end| word_end > end + 0.001)
                        || (duration > 0.0 && word_end > duration + 3.0)
                    {
                        valid = false;
                        break;
                    }
                    words.push(json!({"text":word_text,"start":word_start,"end":word_end}));
                }
                let joined: String = words
                    .iter()
                    .map(|word| word["text"].as_str().unwrap())
                    .collect();
                if !valid
                    || joined != text
                    || words
                        .iter()
                        .filter(|word| !word["text"].as_str().unwrap().trim().is_empty())
                        .count()
                        < 2
                {
                    words.clear();
                }
            }
        }
        if end.is_some_and(|end| end < start) {
            words.clear();
        }
        has_words |= !words.is_empty();
        result.push(json!({"time":start,"end":end,"text":text,"words":words}));
    }
    result.sort_by(|left, right| {
        left["time"]
            .as_f64()
            .unwrap()
            .total_cmp(&right["time"].as_f64().unwrap())
    });
    if has_words { result } else { Vec::new() }
}

fn yaml_json(value: &Yaml) -> Value {
    match value {
        Yaml::String(value) => json!(value),
        Yaml::Integer(value) => json!(value),
        Yaml::Real(value) => value
            .parse::<f64>()
            .ok()
            .filter(|value| value.is_finite())
            .map(|value| json!(value))
            .unwrap_or(Value::Null),
        Yaml::Boolean(value) => json!(value),
        Yaml::Array(values) => Value::Array(values.iter().map(yaml_json).collect()),
        Yaml::Hash(values) => Value::Object(
            values
                .iter()
                .filter_map(|(key, value)| {
                    key.as_str().map(|key| (key.to_string(), yaml_json(value)))
                })
                .collect(),
        ),
        _ => Value::Null,
    }
}

fn lyricsfile(value: &str, duration: f64) -> Vec<Value> {
    if value.len() > 1024 * 1024 {
        return Vec::new();
    }
    let mut depth = 0usize;
    let mut scanner = Scanner::new(value.chars());
    for token in scanner.by_ref() {
        match token.1 {
            TokenType::Alias(_)
            | TokenType::Anchor(_)
            | TokenType::Tag(_, _)
            | TokenType::TagDirective(_, _) => return Vec::new(),
            TokenType::BlockSequenceStart
            | TokenType::BlockMappingStart
            | TokenType::FlowSequenceStart
            | TokenType::FlowMappingStart => {
                depth += 1;
                if depth > 24 {
                    return Vec::new();
                }
            }
            TokenType::BlockEnd | TokenType::FlowSequenceEnd | TokenType::FlowMappingEnd => {
                depth = depth.saturating_sub(1)
            }
            _ => (),
        }
    }
    if scanner.get_error().is_some() {
        return Vec::new();
    }
    let Ok(documents) = YamlLoader::load_from_str(value) else {
        return Vec::new();
    };
    if documents.len() != 1 {
        return Vec::new();
    }
    normalize_lines(&yaml_json(&documents[0]["lines"]), duration)
}

fn timed(value: &str, duration: f64, yrc: bool) -> Vec<Value> {
    if value.len() > 1024 * 1024 {
        return Vec::new();
    }
    let mut content = value.to_string();
    if content.trim_start().starts_with('<') {
        if content.to_uppercase().contains("<!DOCTYPE")
            || content.to_uppercase().contains("<!ENTITY")
        {
            return Vec::new();
        }
        let Ok(document) = roxmltree::Document::parse(&content) else {
            return Vec::new();
        };
        content = document
            .descendants()
            .find_map(|node| node.attribute("LyricContent"))
            .unwrap_or("")
            .to_string();
    }
    let mut lines = Vec::new();
    for row in content.lines().take(1500) {
        let row = row.trim();
        let Some(header) = HEADER.captures(row) else {
            continue;
        };
        let (Ok(start), Ok(length)) = (header[1].parse::<f64>(), header[2].parse::<f64>()) else {
            continue;
        };
        let body = &row[header.get(0).unwrap().end()..];
        let mut words = Vec::new();
        if yrc {
            let captures: Vec<_> = YRC.captures_iter(body).take(402).collect();
            for (index, found) in captures.iter().enumerate() {
                let (Ok(word_start), Ok(word_length)) =
                    (found[1].parse::<f64>(), found[2].parse::<f64>())
                else {
                    continue;
                };
                let end = captures
                    .get(index + 1)
                    .map(|next| next.get(0).unwrap().start())
                    .unwrap_or(body.len());
                let text =
                    html_escape::decode_html_entities(&body[found.get(0).unwrap().end()..end]);
                words.push(
                    json!({"text":text,"start_ms":word_start,"end_ms":word_start+word_length}),
                );
            }
        } else {
            for found in QRC.captures_iter(body).take(401) {
                let (Ok(word_start), Ok(word_length)) =
                    (found[2].parse::<f64>(), found[3].parse::<f64>())
                else {
                    continue;
                };
                words.push(json!({"text":html_escape::decode_html_entities(&found[1]),"start_ms":word_start,"end_ms":word_start+word_length}));
            }
        }
        let text: String = words
            .iter()
            .filter_map(|word| word["text"].as_str())
            .collect();
        lines.push(json!({"text":text,"start_ms":start,"end_ms":start+length,"words":words}));
    }
    normalize_lines(&json!(lines), duration)
}

pub fn word_lines(record: &Value, duration: f64) -> Vec<Value> {
    let lines = lyricsfile(record["lyricsfile"].as_str().unwrap_or(""), duration);
    if !lines.is_empty() {
        return lines;
    }
    let lines = timed(record["yrc"].as_str().unwrap_or(""), duration, true);
    if !lines.is_empty() {
        return lines;
    }
    timed(record["qrc"].as_str().unwrap_or(""), duration, false)
}

pub fn line_lrc(lines: &[Value]) -> String {
    lines
        .iter()
        .map(|line| {
            let position = (line["time"].as_f64().unwrap_or(0.0) * 100.0).round_ties_even() as i64;
            format!(
                "[{:02}:{:02}.{:02}]{}",
                position / 6000,
                position / 100 % 60,
                position % 100,
                line["text"].as_str().unwrap_or("")
            )
        })
        .collect::<Vec<_>>()
        .join("\n")
}
