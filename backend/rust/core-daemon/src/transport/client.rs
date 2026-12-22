use super::protocol::*;
use anyhow::{Context, Result, bail};
use serde_json::Value;
use std::path::Path;
use tokio::io::BufReader;
use tokio::net::UnixStream;
use uuid::Uuid;

pub async fn send_request(socket_path: &Path, method: String, params: Value) -> Result<Value> {
    send_request_inner(socket_path, method, params, false).await
}

pub async fn send_cancellable_request(
    socket_path: &Path,
    method: String,
    params: Value,
) -> Result<Value> {
    send_request_inner(socket_path, method, params, true).await
}

async fn send_request_inner(
    socket_path: &Path,
    method: String,
    params: Value,
    cancel_on_disconnect: bool,
) -> Result<Value> {
    let mut stream = UnixStream::connect(socket_path)
        .await
        .with_context(|| format!("connect to core daemon at {}", socket_path.display()))?;
    let id = Value::String(Uuid::new_v4().to_string());
    write_json_with_limit(
        &mut stream,
        &RpcRequest {
            cancel_on_disconnect,
            id: id.clone(),
            method,
            params,
        },
        MAX_REQUEST_BYTES,
        "request",
    )
    .await?;

    let mut reader = BufReader::new(stream);
    let line = match read_bounded_line_with_limit(&mut reader, MAX_RESPONSE_BYTES).await? {
        BoundedLine::Line(line) => line,
        BoundedLine::Eof => bail!("core daemon closed the connection without a response"),
        BoundedLine::InvalidUtf8 => bail!("core daemon returned invalid UTF-8"),
        BoundedLine::TooLarge => bail!("core daemon response exceeds 16 MiB"),
    };
    let response: RpcResponse = serde_json::from_str(&line)?;
    if response.id != id {
        bail!("core daemon returned a response with the wrong id");
    }
    if response.ok {
        Ok(response.result.unwrap_or(Value::Null))
    } else {
        let error = response
            .error
            .unwrap_or_else(|| RpcErrorBody::new("unknown", "unknown daemon error"));
        bail!("{}: {}", error.code, error.message)
    }
}
