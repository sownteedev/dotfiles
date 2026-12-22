use super::{choose, has_words, match_score, number, prepare_record, text};
use anyhow::{Context, Result, bail};
use reqwest::Client;
use serde_json::{Value, json};
use std::time::Duration;

struct Provider {
    client: Client,
    deadline: tokio::time::Instant,
}

async fn request(
    client: &Provider,
    endpoint: &str,
    params: Value,
    referer: Option<&str>,
) -> Result<Value> {
    let remaining = client
        .deadline
        .saturating_duration_since(tokio::time::Instant::now());
    if remaining.is_zero() {
        bail!("Lyric provider deadline");
    }
    let mut request = client
        .client
        .get(endpoint)
        .query(&params)
        .timeout(remaining.min(Duration::from_secs(4)))
        .header("User-Agent", "SownteeShell-Music/1.0")
        .header("Accept", "application/json");
    if let Some(referer) = referer {
        request = request.header("Referer", referer);
    }
    let mut response = request.send().await?.error_for_status()?;
    let mut content = Vec::new();
    while let Some(chunk) = response.chunk().await? {
        if content.len() + chunk.len() > 2 * 1024 * 1024 {
            bail!("Lyric response is too large");
        }
        content.extend_from_slice(&chunk);
    }
    serde_json::from_slice(&content).context("Decode lyric response")
}

async fn prepare(track: &Value, record: &Value, source: &'static str) -> Result<Option<Value>> {
    let track = track.clone();
    let record = record.clone();
    tokio::task::spawn_blocking(move || prepare_record(&track, &record, source))
        .await
        .context("Parse lyric timing")
}

fn items(value: &Value) -> &[Value] {
    value.as_array().map(Vec::as_slice).unwrap_or(&[])
}

async fn lrclib(client: &Provider, track: &Value) -> Result<Option<Value>> {
    let mut queries =
        vec![json!({"track_name":text(track,"title"),"artist_name":text(track,"artist")})];
    if !text(track, "album").is_empty() && number(&track["duration"]) > 0.0 {
        queries.push(json!({"q":format!("{} {}",text(track,"artist"),text(track,"album"))}));
    }
    queries.push(json!({"track_name":text(track,"title")}));
    let mut best = None;
    let mut searched = false;
    let mut last_error = None;
    for query in queries {
        if best.is_some()
            && query
                .as_object()
                .is_some_and(|query| query.len() == 1 && query.contains_key("track_name"))
        {
            continue;
        }
        let records = match request(client, "https://lrclib.net/api/search", query, None).await {
            Ok(records) => {
                searched = true;
                records
            }
            Err(error) => {
                last_error = Some(error);
                continue;
            }
        };
        for record in items(&records) {
            choose(&mut best, prepare(track, record, "LRCLIB").await?);
        }
        if best.as_ref().is_some_and(has_words) {
            return Ok(best);
        }
    }
    if !searched {
        if let Some(error) = last_error {
            return Err(error);
        }
    }
    Ok(best)
}

async fn netease(client: &Provider, track: &Value) -> Result<Option<Value>> {
    let data = request(client, "https://music.163.com/api/search/get", json!({"s":format!("{} {}",text(track,"title"),text(track,"artist")),"type":1,"limit":12,"offset":0}), None).await?;
    if data["code"] != 200 {
        bail!("NetEase search unavailable");
    }
    let mut candidates = Vec::new();
    for song in items(&data["result"]["songs"]) {
        let record = json!({"trackName":song["name"],"artistName":items(&song["artists"]).iter().map(|artist| text(artist,"name")).collect::<Vec<_>>().join(", "), "albumName":song["album"]["name"], "duration":number(&song["duration"])/1000.0});
        if let Some(score) = match_score(track, &record) {
            candidates.push((score, song["id"].clone(), record));
        }
    }
    candidates.sort_by(|left, right| right.0.total_cmp(&left.0));
    let mut best = None;
    for (_, id, mut record) in candidates.into_iter().take(2) {
        let word_result = request(
            client,
            "https://music.163.com/api/song/lyric/v1",
            json!({"id":id,"cp":"false","lv":0,"kv":0,"yv":0,"tv":0,"rv":0,"ytv":0,"yrv":0}),
            None,
        )
        .await;
        let lyrics = match word_result {
            Ok(lyrics) if lyrics["code"] == 200 => lyrics,
            _ => match request(
                client,
                "https://music.163.com/api/song/lyric",
                json!({"id":id,"lv":1}),
                None,
            )
            .await
            {
                Ok(lyrics) => lyrics,
                Err(_) if best.is_some() => break,
                Err(error) => return Err(error),
            },
        };
        if lyrics["code"] != 200 {
            bail!("NetEase lyrics unavailable");
        }
        record["syncedLyrics"] = lyrics["lrc"]["lyric"].clone();
        record["yrc"] = lyrics["yrc"]["lyric"].clone();
        choose(&mut best, prepare(track, &record, "NetEase").await?);
        if best.as_ref().is_some_and(has_words) {
            break;
        }
    }
    Ok(best)
}

async fn qqmusic(client: &Provider, track: &Value) -> Result<Option<Value>> {
    let referer = Some("https://y.qq.com/");
    let data = request(client,"https://c.y.qq.com/soso/fcgi-bin/client_search_cp",json!({"w":format!("{} {}",text(track,"title"),text(track,"artist")),"format":"json","p":1,"n":12}),referer).await?;
    if data["code"] != 0 {
        bail!("QQ Music search unavailable");
    }
    let mut candidates = Vec::new();
    for song in items(&data["data"]["song"]["list"]) {
        let record = json!({"trackName":html_escape::decode_html_entities(text(song,"songname")),"artistName":items(&song["singer"]).iter().map(|artist| html_escape::decode_html_entities(text(artist,"name"))).collect::<Vec<_>>().join(", "),"albumName":song["albumname"],"duration":number(&song["interval"])});
        if let Some(score) = match_score(track, &record) {
            candidates.push((score, song["songmid"].clone(), record));
        }
    }
    candidates.sort_by(|left, right| right.0.total_cmp(&left.0));
    let mut best = None;
    let endpoint = "https://c.y.qq.com/lyric/fcgi-bin/fcg_query_lyric_new.fcg";
    for (_, id, mut record) in candidates.into_iter().take(2) {
        let lyrics = match request(
            client,
            endpoint,
            json!({"songmid":id,"format":"json","nobase64":1}),
            referer,
        )
        .await
        {
            Ok(lyrics) => lyrics,
            Err(_) if best.is_some() => break,
            Err(error) => return Err(error),
        };
        if lyrics["code"] != 0 || lyrics.get("retcode").is_some_and(|value| *value != 0) {
            bail!("QQ Music lyrics unavailable");
        }
        record["syncedLyrics"] = lyrics["lyric"].clone();
        if let Ok(karaoke) = request(
            client,
            endpoint,
            json!({"songmid":id,"format":"json","nobase64":1,"qrc":1}),
            referer,
        )
        .await
        {
            if karaoke["code"] == 0 {
                record["qrc"] = karaoke["lyric"].clone();
            }
        }
        choose(&mut best, prepare(track, &record, "QQ Music").await?);
        if best.as_ref().is_some_and(has_words) {
            break;
        }
    }
    Ok(best)
}

pub async fn lookup(provider: usize, client: Client, track: Value) -> Result<Option<Value>> {
    let client = Provider {
        client,
        deadline: tokio::time::Instant::now() + Duration::from_secs(10),
    };
    match provider {
        0 => lrclib(&client, &track).await,
        1 => netease(&client, &track).await,
        _ => qqmusic(&client, &track).await,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use tokio::io::{AsyncReadExt, AsyncWriteExt};
    use tokio::net::TcpListener;

    #[tokio::test]
    async fn http_query_headers_json_and_size_limit() {
        for oversized in [false, true] {
            let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
            let endpoint = format!("http://{}/lyrics", listener.local_addr().unwrap());
            let server = tokio::spawn(async move {
                let (mut stream, _) = listener.accept().await.unwrap();
                let mut bytes = [0u8; 8192];
                let length = stream.read(&mut bytes).await.unwrap();
                let request = String::from_utf8_lossy(&bytes[..length]).to_lowercase();
                assert!(request.contains("title=hello+world"), "{request}");
                assert!(request.contains("referer: https://y.qq.com/"), "{request}");
                assert!(
                    request.contains("user-agent: sownteeshell-music/1.0"),
                    "{request}"
                );
                let body = if oversized {
                    " ".repeat(2 * 1024 * 1024 + 1)
                } else {
                    "{\"code\":0}".into()
                };
                let response = format!(
                    "HTTP/1.1 200 OK\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                    body.len(),
                    body
                );
                let _ = stream.write_all(response.as_bytes()).await;
            });
            let provider = Provider {
                client: Client::builder().no_proxy().build().unwrap(),
                deadline: tokio::time::Instant::now() + Duration::from_secs(4),
            };
            let result = request(
                &provider,
                &endpoint,
                json!({"title":"hello world"}),
                Some("https://y.qq.com/"),
            )
            .await;
            if oversized {
                assert!(result.is_err());
            } else {
                assert_eq!(result.unwrap()["code"], 0);
            }
            server.await.unwrap();
        }
    }

    #[tokio::test]
    async fn expired_provider_never_opens_connection() {
        let provider = Provider {
            client: Client::new(),
            deadline: tokio::time::Instant::now(),
        };
        assert!(
            request(&provider, "http://127.0.0.1:1/", json!({}), None)
                .await
                .unwrap_err()
                .to_string()
                .contains("deadline")
        );
    }
}
