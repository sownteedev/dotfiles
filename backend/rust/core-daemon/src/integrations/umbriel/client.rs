use anyhow::{Context, Result, bail};
use serde_json::{Value, json};
use std::path::PathBuf;
use std::time::Duration;
use tokio::io::{AsyncBufReadExt, AsyncReadExt, AsyncWriteExt, BufReader};
use tokio::net::UnixStream;
use tokio_util::sync::CancellationToken;

pub(crate) struct Client {
    path: PathBuf,
    cancellation: CancellationToken,
}

impl Client {
    pub(crate) async fn request(&self, command: &str, fields: Value) -> Result<Value> {
        let mut payload = fields.as_object().cloned().unwrap_or_default();
        payload.insert("cmd".into(), json!(command));
        let operation = async {
            let mut stream = UnixStream::connect(&self.path)
                .await
                .context("Connect to Umbriel")?;
            let mut encoded = serde_json::to_vec(&payload)?;
            encoded.push(b'\n');
            stream.write_all(&encoded).await?;
            let mut line = String::new();
            BufReader::new(stream.take(4 * 1024 * 1024 + 1))
                .read_line(&mut line)
                .await?;
            if line.len() > 4 * 1024 * 1024 || !line.ends_with('\n') {
                bail!("Invalid Umbriel response");
            }
            let response: Value = serde_json::from_str(&line)?;
            if let Some(error) = response.get("err") {
                bail!("Umbriel: {error}");
            }
            response
                .get("ok")
                .cloned()
                .context("Missing Umbriel result")
        };
        tokio::select! {
            _ = self.cancellation.cancelled() => bail!("Workspace operation cancelled"),
            result = tokio::time::timeout(Duration::from_secs(3), operation) => result.context("Umbriel request timed out")?,
        }
    }

    pub(crate) async fn action(&self, action: &str, fields: Value) -> Result<()> {
        let mut payload = fields.as_object().cloned().unwrap_or_default();
        payload.insert("action".into(), json!(action));
        self.request("action", Value::Object(payload)).await?;
        Ok(())
    }

    pub(crate) async fn list(&self, command: &str) -> Result<Vec<Value>> {
        self.request(command, json!({}))
            .await?
            .as_array()
            .cloned()
            .context("Invalid Umbriel list")
    }

    pub(crate) fn from_environment(cancellation: CancellationToken) -> Result<Self> {
        let path = if let Some(path) =
            std::env::var_os("UMBRIEL_SOCKET").filter(|path| !path.is_empty())
        {
            PathBuf::from(path)
        } else {
            PathBuf::from(
                std::env::var_os("XDG_RUNTIME_DIR").context("XDG_RUNTIME_DIR is unavailable")?,
            )
            .join(format!(
                "umbriel-{}.sock",
                std::env::var("WAYLAND_DISPLAY").context("WAYLAND_DISPLAY is unavailable")?
            ))
        };
        Ok(Self { path, cancellation })
    }

    pub(crate) fn with_cancellation(&self, cancellation: CancellationToken) -> Self {
        Self {
            path: self.path.clone(),
            cancellation,
        }
    }
}
