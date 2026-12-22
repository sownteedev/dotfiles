use crate::infrastructure::command::{command_path, run_bounded};
use crate::infrastructure::storage::atomic_write;
use anyhow::{Context, Result, bail, ensure};
use std::collections::BTreeMap;
use std::fs;
use std::path::{Path, PathBuf};
use std::time::Duration;
use tokio::sync::Mutex;
use tokio_util::sync::CancellationToken;
use toml_edit::{DocumentMut, Item, Value};

pub static CONFIG_LOCK: Mutex<()> = Mutex::const_new(());

pub fn config_dir() -> Result<PathBuf> {
    let home = std::env::var_os("XDG_CONFIG_HOME")
        .map(PathBuf::from)
        .or_else(|| std::env::var_os("HOME").map(|home| PathBuf::from(home).join(".config")))
        .context("No configuration home is available")?;
    Ok(home.join("umbriel"))
}

pub async fn command(arguments: &[&str], cancellation: CancellationToken) -> Result<Vec<u8>> {
    let executable = command_path("umbriel").context("Umbriel is not installed")?;
    run_command(&executable, arguments, cancellation).await
}

async fn run_command(
    executable: &Path,
    arguments: &[&str],
    cancellation: CancellationToken,
) -> Result<Vec<u8>> {
    let result = run_bounded(
        executable,
        arguments,
        Duration::from_secs(10),
        cancellation,
        4 * 1024 * 1024,
    )
    .await?;
    if !result.status.success() || result.stdout_truncated || result.stderr_truncated {
        if arguments.starts_with(&["config", "validate"])
            && let Ok(report) = serde_json::from_slice::<serde_json::Value>(&result.stdout)
            && let Some(message) = report["diagnostics"][0]["message"].as_str()
        {
            bail!("Umbriel: {message}");
        }
        let stderr = String::from_utf8_lossy(&result.stderr);
        let stdout = String::from_utf8_lossy(&result.stdout);
        let details = [stderr.trim(), stdout.trim()]
            .into_iter()
            .filter(|text| !text.is_empty())
            .collect::<Vec<_>>()
            .join("; ");
        bail!(
            "Umbriel {} failed ({}{}): {}",
            arguments.first().copied().unwrap_or("command"),
            result.status,
            if result.stdout_truncated || result.stderr_truncated {
                "; output truncated"
            } else {
                ""
            },
            if details.is_empty() {
                "no diagnostic output"
            } else {
                &details
            }
        );
    }
    Ok(result.stdout)
}

pub fn read_document(path: &Path) -> Result<DocumentMut> {
    fs::read_to_string(path)
        .with_context(|| format!("Read {}", path.display()))?
        .parse()
        .with_context(|| format!("Parse {}", path.display()))
}

pub fn set_value(item: &mut Item, new_value: Value) {
    let mut replacement = new_value;
    if let Some(previous) = item.as_value() {
        *replacement.decor_mut() = previous.decor().clone();
    }
    *item = Item::Value(replacement);
}

struct Candidate(PathBuf);
impl Drop for Candidate {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}

pub(crate) fn expanded_path(base: &Path, path: &str) -> Result<PathBuf> {
    static VARIABLES: std::sync::LazyLock<regex::Regex> = std::sync::LazyLock::new(|| {
        regex::Regex::new(r"\$\{([A-Za-z_][A-Za-z_0-9]*)\}|\$([A-Za-z_][A-Za-z_0-9]*)").unwrap()
    });
    let path = VARIABLES.replace_all(path, |captures: &regex::Captures| {
        let name = captures
            .get(1)
            .or_else(|| captures.get(2))
            .unwrap()
            .as_str();
        std::env::var(name).unwrap_or_else(|_| captures[0].to_owned())
    });
    if let Some(rest) = path.strip_prefix("~/") {
        return Ok(
            PathBuf::from(std::env::var_os("HOME").context("HOME is unavailable")?).join(rest),
        );
    }
    Ok(base.join(path.as_ref()))
}

fn stage_asset_paths(document: &mut DocumentMut, base: &Path) -> Result<()> {
    if let Some(presets) = document
        .get_mut("effects")
        .and_then(|effects| effects.get_mut("preset"))
        .and_then(Item::as_table_like_mut)
    {
        for (_, preset) in presets.iter_mut() {
            if let Some(shader) = preset.get_mut("shader") {
                if let Some(path) = shader.as_str().filter(|path| !path.is_empty()) {
                    let absolute = expanded_path(base, path)?;
                    set_value(shader, Value::from(absolute.to_string_lossy().as_ref()));
                }
            }
        }
    }
    if let Some(outputs) = document.get_mut("output").and_then(Item::as_table_like_mut) {
        for (_, output) in outputs.iter_mut() {
            if let Some(profile) = output.get_mut("color_profile") {
                if let Some(path) = profile
                    .as_str()
                    .filter(|path| !["", "none", "edid"].contains(path))
                {
                    let absolute = expanded_path(base, path)?;
                    set_value(profile, Value::from(absolute.to_string_lossy().as_ref()));
                }
            }
        }
    }
    Ok(())
}

fn stage_config(
    source: &Path,
    changes: &mut BTreeMap<PathBuf, &str>,
    directory: &Path,
    seen: &mut Vec<PathBuf>,
) -> Result<PathBuf> {
    let source = source
        .canonicalize()
        .with_context(|| format!("Read include {}", source.display()))?;
    if seen.len() > 32 || seen.contains(&source) {
        bail!("Umbriel configuration include cycle");
    }
    seen.push(source.clone());
    let mut document: DocumentMut = if let Some(content) = changes.remove(&source) {
        content.parse()?
    } else {
        read_document(&source)?
    };
    let base = source.parent().context("Invalid include path")?;
    stage_asset_paths(&mut document, base)?;
    for optional in [false, true] {
        let files = if optional {
            document
                .get_mut("include")
                .and_then(|item| item.get_mut("optional"))
                .and_then(|item| item.get_mut("files"))
        } else {
            document
                .get_mut("include")
                .and_then(|item| item.get_mut("files"))
        };
        if let Some(files) = files.filter(|item| !item.is_none()) {
            let array = files
                .as_array_mut()
                .context("include.files must be an array")?;
            let mut staged = toml_edit::Array::new();
            for entry in array.iter() {
                let include =
                    expanded_path(base, entry.as_str().context("Include must be a string")?)?;
                if optional && !include.exists() {
                    continue;
                }
                let copy = stage_config(&include, changes, directory, seen)?;
                staged.push(copy.to_string_lossy().as_ref());
            }
            *array = staged;
        }
    }
    seen.pop();
    let destination = directory.join(format!("{}.toml", uuid::Uuid::new_v4()));
    fs::write(&destination, document.to_string())?;
    Ok(destination)
}

pub async fn publish(path: &Path, content: &str, cancellation: CancellationToken) -> Result<()> {
    let root = config_dir()?.join("config.toml");
    let executable = command_path("umbriel").context("Umbriel is not installed")?;
    publish_with_root(&root, path, content, cancellation, &executable).await
}

async fn publish_with_root(
    root: &Path,
    path: &Path,
    content: &str,
    cancellation: CancellationToken,
    executable: &Path,
) -> Result<()> {
    publish_checked(
        root,
        &BTreeMap::from([(path.canonicalize()?, content.to_owned())]),
        cancellation,
        executable,
        None,
        || Ok(()),
    )
    .await
}

pub(crate) async fn publish_checked(
    root: &Path,
    changes: &BTreeMap<PathBuf, String>,
    cancellation: CancellationToken,
    executable: &Path,
    overrides: Option<&str>,
    check: impl FnOnce() -> Result<()>,
) -> Result<()> {
    let mut originals = BTreeMap::new();
    for (path, content) in changes {
        let original = fs::read_to_string(path)?;
        if content != &original {
            originals.insert(path, original);
        }
    }
    if originals.is_empty() {
        return Ok(());
    }
    let directory =
        std::env::temp_dir().join(format!("sownteeshell-config-{}", uuid::Uuid::new_v4()));
    use std::os::unix::fs::DirBuilderExt;
    fs::DirBuilder::new().mode(0o700).create(&directory)?;
    let candidate = Candidate(directory);
    let mut pending = changes
        .iter()
        .map(|(path, text)| (path.clone(), text.as_str()))
        .collect();
    let staged = stage_config(root, &mut pending, &candidate.0, &mut Vec::new())?;
    if let Some(path) = pending.keys().next() {
        bail!(
            "The active configuration does not include {}",
            path.display()
        );
    }
    let mut arguments = vec![
        "config",
        "validate",
        "-c",
        staged.to_str().context("Non UTF-8 path")?,
        "--json",
    ];
    if let Some(file) = overrides.filter(|file| !file.is_empty()) {
        arguments.extend(["--overrides", file]);
    }
    let validation = run_command(executable, &arguments, cancellation.clone()).await?;
    let validation: serde_json::Value =
        serde_json::from_slice(&validation).context("Invalid Umbriel validation response")?;
    if validation.get("valid").and_then(serde_json::Value::as_bool) != Some(true) {
        bail!(
            "Umbriel rejected the configuration: {}",
            validation
                .get("diagnostics")
                .unwrap_or(&serde_json::Value::Null)
        );
    }
    if cancellation.is_cancelled() {
        bail!("Configuration update cancelled");
    }
    check()?;
    let mut written = Vec::new();
    let result: Result<()> = async {
        for (&path, original) in &originals {
            ensure!(
                fs::read_to_string(path)? == *original,
                "Configuration changed during validation; retry"
            );
            written.push(path);
            atomic_write(path, &changes[path], None)?;
        }
        run_command(executable, &["msg", "config-reload"], cancellation).await?;
        Ok(())
    }
    .await;
    if let Err(error) = result {
        if written.is_empty() {
            return Err(error);
        }
        let mut failed = Vec::new();
        for path in written.into_iter().rev() {
            let original = &originals[path];
            match fs::read_to_string(path) {
                Ok(text) if text == *original => (),
                Ok(text) if text == changes[path] && atomic_write(path, original, None).is_ok() => {
                    ()
                }
                _ => failed.push(path.display().to_string()),
            }
        }
        let restored = run_command(
            executable,
            &["msg", "config-reload"],
            CancellationToken::new(),
        )
        .await;
        ensure!(
            failed.is_empty(),
            "{error}; could not roll back changed files: {}",
            failed.join(", ")
        );
        bail!(
            "{error}; configuration restored; reload: {:?}",
            restored.err()
        );
    }
    Ok(())
}

pub async fn update_cursor(theme: &str, size: i64, cancellation: CancellationToken) -> Result<()> {
    let _guard = CONFIG_LOCK.lock().await;
    let path = config_dir()?.join("include/cursor.toml");
    let mut document = read_document(&path)?;
    set_value(
        &mut document["input"]["cursor"]["theme"],
        Value::from(theme),
    );
    set_value(&mut document["input"]["cursor"]["size"], Value::from(size));
    publish(&path, &document.to_string(), cancellation).await
}

#[cfg(test)]
mod tests {
    use super::*;
    #[tokio::test]
    async fn command_failure_keeps_stdout_diagnostics_and_exit_status() {
        let error = run_command(
            Path::new("/bin/sh"),
            &["-c", "printf 'shader file missing'; exit 1"],
            CancellationToken::new(),
        )
        .await
        .unwrap_err()
        .to_string();
        assert!(error.contains("shader file missing"), "{error}");
        assert!(error.contains("exit status: 1"), "{error}");
        let error = run_command(
            Path::new("/bin/sh"),
            &["-c", "exit 2"],
            CancellationToken::new(),
        )
        .await
        .unwrap_err()
        .to_string();
        assert!(error.contains("exit status: 2"), "{error}");
    }

    #[test]
    fn staging_preserves_relative_asset_locations_and_profile_keywords() {
        let directory =
            std::env::temp_dir().join(format!("umbriel-assets-{}", uuid::Uuid::new_v4()));
        fs::create_dir_all(directory.join("include")).unwrap();
        fs::create_dir_all(directory.join("staged")).unwrap();
        let _cleanup = Candidate(directory.clone());
        let root = directory.join("config.toml");
        let target = directory.join("include/outputs.toml");
        let effects = directory.join("include/effects.toml");
        fs::write(
            &root,
            "[include]\nfiles = ['include/outputs.toml', 'include/effects.toml']\n",
        )
        .unwrap();
        let original = "[output.A]\nscale = 1.0\ncolor_profile = '../profiles/panel.icc'\n[output.B]\ncolor_profile = 'edid'\n[output.C]\ncolor_profile = 'none'\n";
        fs::write(&target, original).unwrap();
        let shaders = "[effects.preset.soft]\nshader = '../effects/soft/shader.glsl' # keep\n[effects.preset.absolute]\nshader = '/opt/effects/shader.glsl'\n[drm]\nignored_devices = ['/dev/dri/card9']\n";
        fs::write(&effects, shaders).unwrap();
        let staged = stage_config(
            &root,
            &mut BTreeMap::from([(target.clone(), original.replace("1.0", "1.5").as_str())]),
            &directory.join("staged"),
            &mut Vec::new(),
        )
        .unwrap();
        let document = read_document(&staged).unwrap();
        let files = document["include"]["files"].as_array().unwrap();
        let outputs = read_document(Path::new(files.get(0).unwrap().as_str().unwrap())).unwrap();
        let presets = read_document(Path::new(files.get(1).unwrap().as_str().unwrap())).unwrap();
        assert_eq!(
            outputs["output"]["A"]["color_profile"].as_str(),
            directory.join("include/../profiles/panel.icc").to_str()
        );
        assert_eq!(
            outputs["output"]["B"]["color_profile"].as_str(),
            Some("edid")
        );
        assert_eq!(
            outputs["output"]["C"]["color_profile"].as_str(),
            Some("none")
        );
        assert_eq!(
            presets["effects"]["preset"]["soft"]["shader"].as_str(),
            directory
                .join("include/../effects/soft/shader.glsl")
                .to_str()
        );
        assert_eq!(
            presets["effects"]["preset"]["absolute"]["shader"].as_str(),
            Some("/opt/effects/shader.glsl")
        );
        assert!(presets.to_string().contains("# keep"));
        assert_eq!(fs::read_to_string(&target).unwrap(), original);
        assert_eq!(fs::read_to_string(&effects).unwrap(), shaders);
    }

    #[tokio::test]
    #[ignore = "requires an explicit local config path and installed Umbriel; validates only"]
    async fn local_config_staging_validates_without_publishing() {
        let root = PathBuf::from(
            std::env::var_os("SOWNTEE_TEST_UMBRIEL_CONFIG").expect("explicit config path"),
        );
        let target = root
            .parent()
            .unwrap()
            .join("include/outputs.toml")
            .canonicalize()
            .unwrap();
        let original = fs::read_to_string(&target).unwrap();
        let directory =
            std::env::temp_dir().join(format!("umbriel-validation-{}", uuid::Uuid::new_v4()));
        fs::create_dir_all(&directory).unwrap();
        let _cleanup = Candidate(directory.clone());
        let mut pending = BTreeMap::from([(target.clone(), original.as_str())]);
        let staged = stage_config(&root, &mut pending, &directory, &mut Vec::new()).unwrap();
        assert!(pending.is_empty());
        let result = command(
            &[
                "config",
                "validate",
                "-c",
                staged.to_str().unwrap(),
                "--json",
            ],
            CancellationToken::new(),
        )
        .await
        .unwrap();
        let response: serde_json::Value = serde_json::from_slice(&result).unwrap();
        assert_eq!(response["valid"], true, "{response}");
        assert_eq!(fs::read_to_string(&target).unwrap(), original);
    }

    #[tokio::test]
    async fn batch_rolls_back_all_files_but_not_concurrent_edits() {
        use std::os::unix::fs::PermissionsExt;
        let directory =
            std::env::temp_dir().join(format!("umbriel-batch-{}", uuid::Uuid::new_v4()));
        fs::create_dir_all(&directory).unwrap();
        let _cleanup = Candidate(directory.clone());
        let root = directory.join("config.toml");
        let layout = directory.join("layout.toml");
        let overview = directory.join("overview.toml");
        let program = directory.join("mock-umbriel");
        fs::write(
            &root,
            "[include]\nfiles = ['layout.toml','overview.toml']\n",
        )
        .unwrap();
        let changes = BTreeMap::from([
            (layout.clone(), "[layout]\ngap = 12\n".to_owned()),
            (overview.clone(), "[overview]\nzoom = 0.6\n".to_owned()),
        ]);
        for concurrent in [false, true] {
            fs::write(&layout, "[layout]\ngap = 10\n").unwrap();
            fs::write(&overview, "[overview]\nzoom = 0.4\n").unwrap();
            let edit = if concurrent {
                "echo '# edited externally' > \"${0%/*}/layout.toml\""
            } else {
                ""
            };
            fs::write(&program, format!("#!/bin/sh\nif [ \"$1\" = config ]; then echo '{{\"valid\":true}}'; exit 0; fi\n{edit}\nexit 1\n")).unwrap();
            fs::set_permissions(&program, fs::Permissions::from_mode(0o700)).unwrap();
            let error = publish_checked(
                &root,
                &changes,
                CancellationToken::new(),
                &program,
                None,
                || Ok(()),
            )
            .await
            .unwrap_err();
            assert_eq!(
                error.to_string().contains("could not roll back"),
                concurrent
            );
            assert_eq!(
                fs::read_to_string(&layout).unwrap(),
                if concurrent {
                    "# edited externally\n"
                } else {
                    "[layout]\ngap = 10\n"
                }
            );
            assert_eq!(
                fs::read_to_string(&overview).unwrap(),
                "[overview]\nzoom = 0.4\n"
            );
        }
    }

    #[tokio::test]
    async fn validation_and_reload_failures_preserve_original_file() {
        use std::os::unix::fs::PermissionsExt;
        let directory =
            std::env::temp_dir().join(format!("umbriel-transaction-{}", uuid::Uuid::new_v4()));
        fs::create_dir_all(&directory).unwrap();
        let _cleanup = Candidate(directory.clone());
        let root = directory.join("config.toml");
        let target = directory.join("outputs.toml");
        let program = directory.join("mock-umbriel");
        fs::write(&root, "[include]\nfiles = [\"outputs.toml\"]\n").unwrap();
        let original = "# keep\n[output.A]\nscale = 1.0\n";
        let updated = "# keep\n[output.A]\nscale = 1.5\n";
        for script in [
            "#!/bin/sh\nexit 1\n",
            "#!/bin/sh\nprintf '{\"valid\":false}'\n",
            "#!/bin/sh\nprintf '{\"valid\":true}'\n[ \"$1\" = config ]\n",
        ] {
            fs::write(&target, original).unwrap();
            fs::write(&program, script).unwrap();
            fs::set_permissions(&program, fs::Permissions::from_mode(0o700)).unwrap();
            let result =
                publish_with_root(&root, &target, updated, CancellationToken::new(), &program)
                    .await;
            assert!(result.is_err());
            assert_eq!(fs::read_to_string(&target).unwrap(), original);
        }
        fs::write(&program, "#!/bin/sh\nprintf '{\"valid\":true}'\n").unwrap();
        let cancelled = CancellationToken::new();
        cancelled.cancel();
        assert!(
            publish_with_root(&root, &target, updated, cancelled, &program)
                .await
                .is_err()
        );
        assert_eq!(fs::read_to_string(&target).unwrap(), original);
        publish_with_root(&root, &target, updated, CancellationToken::new(), &program)
            .await
            .unwrap();
        assert_eq!(fs::read_to_string(&target).unwrap(), updated);
        assert_eq!(
            fs::read_to_string(&root).unwrap(),
            "[include]\nfiles = [\"outputs.toml\"]\n"
        );
    }
    #[test]
    fn edits_preserve_comments_and_unknown_fields() {
        let mut document: DocumentMut = "# cursor\n[input.cursor]\ntheme = \"old\" # keep\nsize = 24\nhide_when_typing = true\n".parse().unwrap();
        set_value(
            &mut document["input"]["cursor"]["theme"],
            Value::from("new"),
        );
        let text = document.to_string();
        assert!(text.contains("# cursor"));
        assert!(text.contains("# keep"));
        assert!(text.contains("hide_when_typing = true"));
    }
    #[tokio::test]
    async fn candidate_replaces_only_the_target_and_rejects_cycles() {
        let directory = std::env::temp_dir().join(format!("umbriel-test-{}", uuid::Uuid::new_v4()));
        fs::create_dir_all(&directory).unwrap();
        let cleanup = Candidate(directory.clone());
        let root = directory.join("config.toml");
        let target = directory.join("outputs.toml");
        fs::write(&root, "[include]\nfiles = [\"outputs.toml\"]\n").unwrap();
        fs::write(&target, "[output.A]\nenabled = true\n").unwrap();
        let mut pending = BTreeMap::from([(target.clone(), "[output.A]\nenabled = false\n")]);
        let staged = stage_config(&root, &mut pending, &directory, &mut Vec::new()).unwrap();
        assert!(pending.is_empty());
        assert_ne!(staged, root);
        assert!(fs::read_to_string(&target).unwrap().contains("true"));
        if let Some(executable) = command_path("umbriel") {
            let result = run_command(
                &executable,
                &[
                    "config",
                    "validate",
                    "-c",
                    staged.to_str().unwrap(),
                    "--json",
                ],
                CancellationToken::new(),
            )
            .await
            .unwrap();
            let result: serde_json::Value = serde_json::from_slice(&result).unwrap();
            assert_eq!(result["valid"], true);
        }
        fs::write(&target, "[include]\nfiles = [\"config.toml\"]\n").unwrap();
        assert!(stage_config(&root, &mut BTreeMap::new(), &directory, &mut Vec::new()).is_err());
        drop(cleanup);
    }
}
