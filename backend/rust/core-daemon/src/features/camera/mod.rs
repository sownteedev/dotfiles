use crate::infrastructure::command::{command_path, run_bounded};
use crate::infrastructure::job::JobRegistry;
use crate::infrastructure::storage::atomic_write;
use anyhow::{Context, Result, bail};
use regex::Regex;
use serde::Deserialize;
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use std::path::{Path, PathBuf};
use std::sync::LazyLock;
use std::time::Duration;
use tokio::sync::Mutex;
use tokio_util::sync::CancellationToken;

#[derive(Clone)]
pub struct CameraBackend {
    jobs: JobRegistry,
}

impl CameraBackend {
    pub fn new(jobs: JobRegistry) -> Self {
        Self { jobs }
    }

    pub async fn request(&self, mut params: Value) -> Result<Value> {
        let job_id = JobRegistry::take_job_id(&mut params);
        let job = self.jobs.begin(job_id.as_deref());
        Box::pin(request(params, job.cancellation())).await
    }
}

static CAMERA_LOCK: Mutex<()> = Mutex::const_new(());
static CONTROL: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"^\s*([A-Za-z0-9_]+)\s+0x[0-9a-f]+\s+\((int|int64|bool|menu|bitmask|rect|string)\)\s*:\s*(.*)$").unwrap()
});
static NUMBER: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"(min|max|step|default|value)=(-?0x[0-9a-fA-F]+|-?[0-9]+)").unwrap()
});
static MENU: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"^\s*([0-9]+):\s+(.*)$").unwrap());
static LABEL: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"value=(?:0x[0-9a-fA-F]+|[-0-9]+)\s+\(([^)]*)\)").unwrap());

fn integer(value: &str) -> Result<i64> {
    let (negative, digits) = value
        .strip_prefix('-')
        .map(|rest| (true, rest))
        .unwrap_or((false, value));
    let number = if let Some(hex) = digits.strip_prefix("0x") {
        i128::from_str_radix(hex, 16)?
    } else {
        digits.parse::<i128>()?
    };
    Ok(i64::try_from(if negative { -number } else { number })?)
}

pub fn parse_controls(output: &str) -> Vec<Value> {
    let mut controls: Vec<Value> = Vec::new();
    for line in output.lines() {
        if let Some(found) = CONTROL.captures(line) {
            let details = &found[3];
            let mut control = json!({"name": &found[1], "kind": &found[2], "inactive": details.contains("inactive"), "disabled": details.contains("disabled"), "options": []});
            for number in NUMBER.captures_iter(details) {
                if let Ok(value) = integer(&number[2]) {
                    control[&number[1]] = json!(value);
                }
            }
            if let Some(label) = LABEL.captures(details) {
                control["valueLabel"] = json!(&label[1]);
            }
            controls.push(control);
        } else if let Some(control) = controls.last_mut() {
            if control["kind"] == "menu" {
                if let Some(found) = MENU.captures(line) {
                    if let Ok(value) = found[1].parse::<i64>() {
                        control["options"]
                            .as_array_mut()
                            .unwrap()
                            .push(json!({"value": value, "label": found[2].trim()}));
                    }
                }
            }
        }
    }
    controls.retain(|control| match control["kind"].as_str() {
        Some("int" | "int64") => ["value", "min", "max", "step", "default"]
            .iter()
            .all(|key| control[*key].is_i64()),
        Some("menu") => {
            control["value"].is_i64()
                && control["options"]
                    .as_array()
                    .is_some_and(|options| !options.is_empty())
        }
        Some("bool") => control["value"].is_i64(),
        _ => false,
    });
    controls
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Params {
    action: String,
    device: String,
    #[serde(default)]
    name: String,
    #[serde(default)]
    value: Value,
    #[serde(default)]
    values: serde_json::Map<String, Value>,
}

async fn run(device: &str, argument: &str, cancellation: CancellationToken) -> Result<String> {
    let executable = command_path("v4l2-ctl").context("v4l2-ctl is unavailable")?;
    let output = run_bounded(
        &executable,
        &["-d", device, argument],
        Duration::from_secs(5),
        cancellation,
        1024 * 1024,
    )
    .await?;
    if !output.status.success() || output.stdout_truncated || output.stderr_truncated {
        bail!(
            "Camera operation failed: {}",
            String::from_utf8_lossy(&output.stderr)
        );
    }
    Ok(String::from_utf8(output.stdout)?)
}

fn writable(control: &Value) -> bool {
    control["inactive"] != true && control["disabled"] != true
}

async fn set_values(
    device: &str,
    values: &serde_json::Map<String, Value>,
    controls: &[Value],
    cancellation: CancellationToken,
) -> Result<()> {
    for (name, value) in values {
        let Some(control) = controls
            .iter()
            .find(|control| control["name"] == name.as_str() && writable(control))
        else {
            continue;
        };
        let value = if control["kind"] == "bool" {
            i64::from(
                value
                    .as_bool()
                    .unwrap_or_else(|| value.as_i64().unwrap_or(0) != 0),
            )
        } else {
            value
                .as_i64()
                .context("Camera control value must be an integer")?
        };
        run(
            device,
            &format!("--set-ctrl={name}={value}"),
            cancellation.clone(),
        )
        .await?;
    }
    Ok(())
}

fn profile_path(device: &str) -> Result<PathBuf> {
    let identity = std::fs::canonicalize(device)
        .with_context(|| format!("Camera device is unavailable: {device}"))?;
    let cache = std::env::var_os("XDG_CACHE_HOME")
        .filter(|value| !value.is_empty())
        .map(PathBuf::from)
        .or_else(|| std::env::var_os("HOME").map(|home| PathBuf::from(home).join(".cache")))
        .context("No cache directory")?;
    let digest = format!(
        "{:x}",
        Sha256::digest(identity.to_string_lossy().as_bytes())
    );
    Ok(cache
        .join("sownteeshell/camera-controls")
        .join(format!("{}.json", &digest[..20])))
}

pub async fn request(params: Value, cancellation: CancellationToken) -> Result<Value> {
    let params: Params = serde_json::from_value(params)?;
    if !["list", "set", "set-values", "reset", "save", "apply"].contains(&params.action.as_str()) {
        bail!("Unknown camera action");
    }
    if !Path::new(&params.device).is_absolute() {
        bail!("Camera device must be an absolute path");
    }
    let _guard = tokio::select! {
        guard = CAMERA_LOCK.lock() => guard,
        _ = cancellation.cancelled() => bail!("Camera operation cancelled"),
    };
    let profile = profile_path(&params.device)?;
    let mut controls =
        parse_controls(&run(&params.device, "--list-ctrls-menus", cancellation.clone()).await?);
    let message = match params.action.as_str() {
        "list" => String::new(),
        "save" => {
            let values: serde_json::Map<String, Value> = controls
                .iter()
                .filter(|control| writable(control))
                .map(|control| {
                    (
                        control["name"].as_str().unwrap().to_string(),
                        control["value"].clone(),
                    )
                })
                .collect();
            let document =
                json!({"device": std::fs::canonicalize(&params.device)?, "values": values});
            atomic_write(
                &profile,
                &(serde_json::to_string_pretty(&document)? + "\n"),
                Some(0o600),
            )?;
            "Saved camera profile".into()
        }
        action => {
            let values = match action {
                "set" => {
                    if !controls
                        .iter()
                        .any(|control| control["name"] == params.name && writable(control))
                    {
                        bail!("Control is unavailable or read-only: {}", params.name);
                    }
                    let value = match &params.value {
                        Value::String(value) => integer(value)?,
                        value => value
                            .as_i64()
                            .context("Camera control value must be an integer")?,
                    };
                    serde_json::Map::from_iter([(params.name.clone(), json!(value))])
                }
                "reset" => controls
                    .iter()
                    .filter(|control| writable(control) && control["default"].is_i64())
                    .map(|control| {
                        (
                            control["name"].as_str().unwrap().to_string(),
                            control["default"].clone(),
                        )
                    })
                    .collect(),
                "apply" => {
                    let metadata = std::fs::metadata(&profile)
                        .context("No saved profile exists for this camera")?;
                    if metadata.len() > 1024 * 1024 {
                        bail!("Camera profile is too large");
                    }
                    let saved: Value = serde_json::from_slice(&std::fs::read(&profile)?)?;
                    saved["values"]
                        .as_object()
                        .context("Invalid camera profile")?
                        .clone()
                }
                _ => params.values.clone(),
            };
            set_values(&params.device, &values, &controls, cancellation.clone()).await?;
            controls =
                parse_controls(&run(&params.device, "--list-ctrls-menus", cancellation).await?);
            match action {
                "set" => format!("Updated {}", params.name),
                "reset" => "Reset supported controls to driver defaults".into(),
                "apply" => "Applied saved camera profile".into(),
                _ => "Restored camera settings".into(),
            }
        }
    };
    Ok(
        json!({"ok":true, "device": params.device, "controls":controls, "saved":profile.exists(), "message":message}),
    )
}
