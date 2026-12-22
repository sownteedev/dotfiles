use anyhow::{Result, bail};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use tokio::io::{AsyncBufRead, AsyncBufReadExt, AsyncWrite, AsyncWriteExt};

pub(super) const MAX_REQUEST_BYTES: usize = 1024 * 1024;
pub(super) const MAX_RESPONSE_BYTES: usize = 16 * 1024 * 1024;

pub(super) enum BoundedLine {
    Eof,
    InvalidUtf8,
    Line(String),
    TooLarge,
}

#[derive(Deserialize, Serialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct RpcRequest {
    #[serde(default)]
    pub(super) cancel_on_disconnect: bool,
    #[serde(default)]
    pub(super) id: Value,
    pub(super) method: String,
    #[serde(default = "empty_params")]
    pub(super) params: Value,
}

pub(super) fn empty_params() -> Value {
    json!({})
}

#[derive(Debug, Deserialize, Serialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct RpcResponse {
    pub(super) id: Value,
    pub(super) ok: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub(super) result: Option<Value>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub(super) error: Option<RpcErrorBody>,
}

impl RpcResponse {
    pub(super) fn success(id: Value, result: Value) -> Self {
        Self {
            id,
            ok: true,
            result: Some(result),
            error: None,
        }
    }

    pub(super) fn error(id: Value, code: impl Into<String>, message: impl Into<String>) -> Self {
        Self {
            id,
            ok: false,
            result: None,
            error: Some(RpcErrorBody::new(code, message)),
        }
    }
}

#[derive(Debug, Deserialize, Serialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct RpcErrorBody {
    pub(super) code: String,
    pub(super) message: String,
}

impl RpcErrorBody {
    pub(super) fn new(code: impl Into<String>, message: impl Into<String>) -> Self {
        Self {
            code: code.into(),
            message: message.into(),
        }
    }
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct EventEnvelope<'a> {
    pub(super) event: &'a str,
    pub(super) data: Value,
}

pub(super) type RpcResult<T> = std::result::Result<T, RpcError>;

#[derive(Debug)]
pub(super) struct RpcError {
    pub(super) code: &'static str,
    pub(super) message: String,
}

impl RpcError {
    pub(super) fn invalid_params(message: impl Into<String>) -> Self {
        Self {
            code: "invalid_params",
            message: message.into(),
        }
    }

    pub(super) fn invalid_state(message: impl Into<String>) -> Self {
        Self {
            code: "invalid_state",
            message: message.into(),
        }
    }

    pub(super) fn method_not_found(message: impl Into<String>) -> Self {
        Self {
            code: "method_not_found",
            message: message.into(),
        }
    }

    pub(super) fn backend(error: impl std::fmt::Display) -> Self {
        Self {
            code: "backend_error",
            message: error.to_string(),
        }
    }
}

impl std::fmt::Display for RpcError {
    fn fmt(&self, formatter: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(formatter, "{}: {}", self.code, self.message)
    }
}

impl std::error::Error for RpcError {}

pub(super) async fn read_bounded_line<R: AsyncBufRead + Unpin>(
    reader: &mut R,
) -> Result<BoundedLine> {
    read_bounded_line_with_limit(reader, MAX_REQUEST_BYTES).await
}

pub(super) async fn read_bounded_line_with_limit<R: AsyncBufRead + Unpin>(
    reader: &mut R,
    limit: usize,
) -> Result<BoundedLine> {
    let mut bytes = Vec::with_capacity(limit.min(8192));
    let mut oversized = false;

    loop {
        let available = reader.fill_buf().await?;
        if available.is_empty() {
            if bytes.is_empty() && !oversized {
                return Ok(BoundedLine::Eof);
            }
            break;
        }

        let newline = available.iter().position(|byte| *byte == b'\n');
        let consumed = newline.map_or(available.len(), |index| index + 1);
        let payload = newline.map_or(available, |index| &available[..index]);
        if !oversized {
            if bytes.len().saturating_add(payload.len()) > limit {
                oversized = true;
                bytes.clear();
            } else {
                bytes.extend_from_slice(payload);
            }
        }
        reader.consume(consumed);
        if newline.is_some() {
            break;
        }
    }

    if oversized {
        return Ok(BoundedLine::TooLarge);
    }
    if bytes.last() == Some(&b'\r') {
        bytes.pop();
    }
    match String::from_utf8(bytes) {
        Ok(line) => Ok(BoundedLine::Line(line)),
        Err(_) => Ok(BoundedLine::InvalidUtf8),
    }
}

pub(super) async fn write_json_with_limit<W: AsyncWrite + Unpin, T: Serialize>(
    writer: &mut W,
    value: &T,
    limit: usize,
    label: &str,
) -> Result<()> {
    let mut bytes = serde_json::to_vec(value)?;
    if bytes.len() > limit {
        bail!("{label} exceeds {limit} bytes");
    }
    bytes.push(b'\n');
    writer.write_all(&bytes).await?;
    writer.flush().await?;
    Ok(())
}

pub(super) async fn write_json<W: AsyncWrite + Unpin, T: Serialize>(
    writer: &mut W,
    value: &T,
) -> Result<()> {
    write_json_with_limit(writer, value, MAX_RESPONSE_BYTES, "response").await
}

pub(super) async fn write_rpc_response<W: AsyncWrite + Unpin>(
    writer: &mut W,
    response: &RpcResponse,
) -> Result<()> {
    let bytes = serde_json::to_vec(response)?;
    if bytes.len() <= MAX_RESPONSE_BYTES {
        return write_json_with_limit(writer, response, MAX_RESPONSE_BYTES, "response").await;
    }

    write_json(
        writer,
        &RpcResponse::error(
            response.id.clone(),
            "response_too_large",
            "response exceeds 16 MiB",
        ),
    )
    .await
}
