mod apply;
mod parser;
mod records;
mod snapshot;
mod source;
mod umbriel;

use crate::infrastructure::job::JobRegistry;
use anyhow::{Context, Result, bail};
use serde_json::Value;
use std::env;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use tokio::sync::Mutex;
use tokio::task;

#[derive(Clone)]
pub struct SettingsBackend {
    jobs: JobRegistry,
    transaction: Arc<Mutex<()>>,
    umbriel: Arc<Mutex<umbriel::Catalog>>,
}

impl SettingsBackend {
    pub fn new(jobs: JobRegistry) -> Self {
        Self {
            jobs,
            transaction: Arc::new(Mutex::new(())),
            umbriel: Arc::default(),
        }
    }

    pub async fn request(&self, method: &str, mut params: Value) -> Result<Option<Value>> {
        if !method.starts_with("settings.") {
            return Ok(None);
        }
        let job_id = JobRegistry::take_job_id(&mut params);
        let job = self.jobs.begin(job_id.as_deref());
        if matches!(
            method,
            "settings.umbriel.snapshot"
                | "settings.umbriel.apply"
                | "settings.umbriel.promote"
                | "settings.umbriel.records"
                | "settings.umbriel.edit"
        ) {
            let mut catalog = self.umbriel.lock().await;
            let result = Box::pin(catalog.request(method, params, job.cancellation())).await?;
            return Ok(Some(result));
        }
        let paths = match SettingsPaths::from_params(&params) {
            Ok(paths) => paths,
            Err(error) => {
                return Ok(Some(serde_json::json!({
                    "ok": false,
                    "message": error.to_string(),
                })));
            }
        };
        let _guard = self.transaction.lock().await;
        let result = match method {
            "settings.snapshot" => task::spawn_blocking(move || snapshot::build(&paths))
                .await
                .context("join settings snapshot")??,
            "settings.quickshell.apply" => {
                Box::pin(apply::quickshell(&paths, &params, job.cancellation())).await
            }
            "settings.gtk.apply" => Box::pin(apply::gtk(&paths, &params, job.cancellation())).await,
            "settings.general.apply" => {
                Box::pin(apply::general(&paths, &params, job.cancellation())).await
            }
            _ => return Ok(None),
        };
        Ok(Some(result))
    }
}

#[derive(Clone, Debug)]
pub struct SettingsPaths {
    pub sownteeshell_dir: PathBuf,
    pub config_qml: PathBuf,
    pub runtime_settings: PathBuf,
}

impl SettingsPaths {
    pub fn from_params(params: &Value) -> Result<Self> {
        let sownteeshell_dir = params
            .get("quickshellDir")
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|value| !value.is_empty())
            .map(PathBuf::from)
            .context("quickshellDir is required")?;
        if !sownteeshell_dir.is_absolute() {
            bail!("quickshellDir must be an absolute path");
        }

        let config_qml = sownteeshell_dir.join("Config.qml");
        require_directory(&sownteeshell_dir, "SownteeShell directory")?;
        require_file(&config_qml, "Quickshell Config.qml")?;

        let cache_home = env::var_os("XDG_CACHE_HOME")
            .map(PathBuf::from)
            .or_else(|| env::var_os("HOME").map(|home| PathBuf::from(home).join(".cache")))
            .context("XDG_CACHE_HOME and HOME are both unavailable")?;

        Ok(Self {
            sownteeshell_dir,
            config_qml,
            runtime_settings: cache_home.join("sownteeshell/settings.json"),
        })
    }
}

fn require_directory(path: &Path, label: &str) -> Result<()> {
    if !path.is_dir() {
        bail!("{label} does not exist: {}", path.display());
    }
    Ok(())
}

fn require_file(path: &Path, label: &str) -> Result<()> {
    if !path.is_file() {
        bail!("{label} does not exist: {}", path.display());
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    #[test]
    fn shell_settings_do_not_require_a_compositor_config() {
        let directory =
            std::env::temp_dir().join(format!("shell-settings-{}", uuid::Uuid::new_v4()));
        std::fs::create_dir_all(&directory).unwrap();
        std::fs::write(directory.join("Config.qml"), "QtObject {}\n").unwrap();
        let result =
            super::SettingsPaths::from_params(&serde_json::json!({"quickshellDir": directory}));
        std::fs::remove_dir_all(&directory).unwrap();
        assert!(result.is_ok(), "{result:?}");
    }
}
