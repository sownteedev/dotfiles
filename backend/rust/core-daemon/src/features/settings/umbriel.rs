mod files;

use super::source::{self, Source};
use crate::features::display;
use crate::infrastructure::{
    command::{command_path, run_bounded},
    storage::atomic_write,
};
use crate::integrations::umbriel::{client::Client, config};
use anyhow::{Context, Result, ensure};
use serde::Deserialize;
use serde_json::{Map, Value, json};
use std::{
    env, fs,
    path::{Path, PathBuf},
    time::Duration,
};
use tokio_util::sync::CancellationToken;

#[derive(Default)]
pub(super) struct Catalog {
    revision: String,
    options: Map<String, Value>,
    changes: Value,
}

#[derive(Default, Deserialize)]
#[serde(default, deny_unknown_fields)]
struct Patch {
    version: Option<String>,
    set: Map<String, Value>,
    unset: Vec<String>,
    expected: Map<String, Value>,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Promotion {
    version: String,
    path: String,
    expected: Value,
}

fn layer<'a>(dump: &'a Value, name: &str, path: &str) -> &'a Value {
    if let Some((parent, _)) = path.rsplit_once('.')
        && parent.ends_with(".scroll_factor")
    {
        let factor = layer(dump, name, parent);
        if factor.is_number() {
            return factor;
        }
    }
    path.split('.').fold(&dump[name], |node, part| &node[part])
}

fn effective<'a>(dump: &'a Value, path: &str) -> Option<&'a Value> {
    path.split('.')
        .try_fold(&dump["effective"], |node, part| node.get(part))
        .filter(|value| !value.is_object())
}

fn same_value(left: &Value, right: &Value) -> bool {
    if let (Some(left), Some(right)) = (left.as_array(), right.as_array()) {
        return left.len() == right.len()
            && left
                .iter()
                .zip(right)
                .all(|(left, right)| same_value(left, right));
    }
    left == right || (left.is_number() && left.as_f64() == right.as_f64())
}

fn override_batch(dump: &Value, patch: Patch) -> Value {
    let Patch {
        mut set, mut unset, ..
    } = patch;
    set.retain(|path, value| {
        if same_value(layer(dump, "base", path), value) {
            unset.push(path.clone());
            return false;
        }
        true
    });
    for parent in ["input.mouse.scroll_factor", "input.touchpad.scroll_factor"] {
        let saved = layer(dump, "overrides", parent);
        if !saved.is_number() {
            continue;
        }
        let axes = [format!("{parent}.horizontal"), format!("{parent}.vertical")];
        if !axes
            .iter()
            .any(|axis| set.contains_key(axis) || unset.contains(axis))
        {
            continue;
        }
        for axis in &axes {
            if !set.contains_key(axis) && !unset.contains(axis) {
                set.insert(axis.clone(), saved.clone());
            }
        }
        unset.retain(|path| !axes.contains(path));
        unset.push(parent.into());
    }
    json!({"set":set, "unset":unset})
}

const CORNER_ACTIONS: &[&str] = &[
    "overview-toggle",
    "overview-toggle spread",
    "overview-open",
    "overview-open spread",
    "workspace-next",
    "workspace-previous",
    "workspace-toggle-show-desktop",
    "scratchpad-toggle",
];

fn supported(path: &str, spec: &Value) -> bool {
    let Some((section, _)) = path.split_once('.') else {
        return false;
    };
    if files::preferred(path).is_none()
        || path.contains(['[', '<', '*'])
        || matches!(path, "input.cursor.theme" | "input.cursor.size")
    {
        return false;
    }
    match spec["type"].as_str() {
        Some("bool" | "color") => true,
        Some("int" | "float") => spec["min"].is_number() && spec["max"].is_number(),
        Some("float_array") => matches!(
            path,
            "layout.extent_presets" | "input.tablet.calibration_matrix"
        ),
        Some("string_array") if path != "appearance.title_bar.buttons" => false,
        Some("enum_or_array") if path != "layout.new_exits_fullscreen" => false,
        Some("enum" | "enum_or_array" | "string_array") => spec["values"]
            .as_array()
            .is_some_and(|values| !values.is_empty() && values.iter().all(Value::is_string)),
        Some("string") => {
            matches!(section, "appearance" | "animation" | "effects" | "overview")
                || matches!(
                    path,
                    "input.mouse.accel_profile"
                        | "input.touchpad.accel_profile"
                        | "general.xwayland_primary_output"
                        | "input.keyboard.layout"
                        | "input.keyboard.model"
                        | "input.keyboard.variant"
                        | "input.keyboard.options"
                        | "input.tablet.map_to_output"
                        | "input.touch.map_to_output"
                        | "screenshot.path"
                )
                || (section == "hot_corners" && spec["format"] == "action")
        }
        _ => false,
    }
}

fn valid(path: &str, spec: &Value, value: &Value) -> bool {
    match spec["type"].as_str() {
        Some("float_array") => value.as_array().is_some_and(|numbers| {
            if path == "input.tablet.calibration_matrix" {
                return numbers.len() == 6
                    && numbers.iter().all(|entry| {
                        entry
                            .as_f64()
                            .is_some_and(|number| (number as f32).is_finite())
                    });
            }
            !numbers.is_empty()
                && numbers.iter().all(|entry| {
                    entry.as_f64().is_some_and(|number| {
                        spec["min"].as_f64().is_some_and(|min| number >= min)
                            && spec["max"].as_f64().is_some_and(|max| number <= max)
                    })
                })
        }),
        Some("enum_or_array" | "string_array") => value.as_array().is_some_and(|items| {
            spec["values"].as_array().is_some_and(|choices| {
                items.len() <= choices.len()
                    && items.iter().enumerate().all(|(index, item)| {
                        choices.contains(item) && item != "all" && !items[..index].contains(item)
                    })
            })
        }),
        Some("string") if spec["format"] == "action" => value
            .as_str()
            .is_some_and(|action| CORNER_ACTIONS.contains(&action)),
        Some("bool") => value.is_boolean(),
        Some("int" | "float") => value.as_f64().is_some_and(|number| {
            (spec["type"] != "int" || value.is_i64())
                && spec["min"].as_f64().is_some_and(|min| number >= min)
                && spec["max"].as_f64().is_some_and(|max| number <= max)
        }),
        Some("enum") => spec["values"]
            .as_array()
            .is_some_and(|values| values.contains(value)),
        Some("color") => value
            .as_str()
            .and_then(|text| text.strip_prefix('#'))
            .is_some_and(|hex| {
                matches!(hex.len(), 6 | 8) && hex.bytes().all(|byte| byte.is_ascii_hexdigit())
            }),
        Some("string") => value
            .as_str()
            .is_some_and(|text| text.len() <= 1024 && !text.contains(char::is_control)),
        _ => false,
    }
}

fn compare(options: &Map<String, Value>, previous: &Map<String, Value>) -> Value {
    let mut added = Vec::new();
    let mut changed = Vec::new();
    for (path, spec) in options {
        match previous.get(path) {
            Some(old) if old != spec => changed.push(path),
            None => added.push(path),
            _ => (),
        }
    }
    let removed: Vec<_> = previous
        .keys()
        .filter(|path| !options.contains_key(*path))
        .collect();
    json!({"added":added, "changed":changed, "removed":removed})
}

fn schema_history(revision: &str, options: &Map<String, Value>) -> Result<Value> {
    let path = env::var_os("XDG_CACHE_HOME")
        .filter(|path| !path.is_empty())
        .map(PathBuf::from)
        .or_else(|| env::var_os("HOME").map(|home| PathBuf::from(home).join(".cache")))
        .context("No cache directory")?
        .join("sownteeshell/umbriel-schema.json");
    let cached: Value = fs::read(&path)
        .ok()
        .and_then(|bytes| serde_json::from_slice(&bytes).ok())
        .unwrap_or_default();
    if cached["revision"] == revision && cached["options"].as_object() == Some(options) {
        return Ok(cached["changes"].clone());
    }
    let mut changes = Value::Null;
    if let Some(previous) = cached["options"].as_object() {
        changes = compare(options, previous);
        changes["from"] = cached["revision"].clone();
    }
    let snapshot = json!({"revision":revision, "options":options, "changes":changes});
    atomic_write(&path, &snapshot.to_string(), Some(0o600))?;
    Ok(changes)
}

impl Catalog {
    async fn load(&mut self, cancellation: CancellationToken) -> Result<()> {
        let binary = command_path("umbriel").context("Umbriel is not installed")?;
        let output = run_bounded(
            &binary,
            &["config", "schema", "--json"],
            Duration::from_secs(4),
            cancellation,
            4 * 1024 * 1024,
        )
        .await?;
        ensure!(
            output.status.success() && !output.stdout_truncated,
            "Cannot read the Umbriel configuration schema"
        );
        let schema: Value =
            serde_json::from_slice(&output.stdout).context("Invalid Umbriel schema")?;
        let revision = schema["revision"]
            .as_str()
            .context("Missing Umbriel schema revision")?;
        let mut options = Map::new();
        for spec in schema["options"]
            .as_array()
            .context("Missing Umbriel options")?
        {
            let path = spec["path"].as_str().context("Missing option path")?;
            options.insert(path.into(), spec.clone());
        }
        ensure!(!options.is_empty(), "Empty Umbriel schema");
        self.changes = schema_history(revision, &options)
            .unwrap_or_else(|error| json!({"error":error.to_string()}));
        self.revision = revision.into();
        self.options = options;
        Ok(())
    }

    fn validate(&self, dump: &Value, patch: &Patch, version: &str) -> Result<()> {
        ensure!(
            dump["overrides_path"]
                .as_str()
                .is_some_and(|path| !path.is_empty()),
            "Read only: start Umbriel with --overrides to save settings"
        );
        ensure!(
            patch
                .version
                .as_deref()
                .is_none_or(|expected| expected == version),
            "Configuration changed. Refresh before saving."
        );
        ensure!(
            !patch.set.is_empty() || !patch.unset.is_empty(),
            "No Umbriel settings to change"
        );
        for path in patch.set.keys().chain(&patch.unset) {
            let spec = self
                .options
                .get(path)
                .with_context(|| format!("Unknown option: {path}"))?;
            let current = effective(dump, path)
                .with_context(|| format!("Missing Umbriel setting: {path}"))?;
            ensure!(supported(path, spec), "Unsupported Umbriel setting: {path}");
            ensure!(
                layer(dump, "runtime_overrides", path).is_null(),
                "{path} has a temporary override"
            );
            if let Some(expected) = patch.expected.get(path) {
                ensure!(
                    same_value(current, expected),
                    "{path} changed externally. Refresh and retry."
                );
            }
            if let Some(value) = patch.set.get(path) {
                ensure!(
                    !patch.unset.contains(path) && valid(path, spec, value),
                    "Invalid value for {path}"
                );
            }
        }
        Ok(())
    }

    fn promotion(&self, dump: &Value, request: &Promotion, version: &str) -> Result<Patch> {
        let path = &request.path;
        let reset = Patch {
            version: Some(request.version.clone()),
            unset: vec![path.clone()],
            expected: Map::from_iter([(path.clone(), request.expected.clone())]),
            ..Default::default()
        };
        self.validate(dump, &reset, version)?;
        ensure!(
            valid(path, &self.options[path], layer(dump, "overrides", path)),
            "No supported saved override for {path}. Refresh and retry."
        );
        Ok(reset)
    }

    fn values(&self, dump: &Value, sources: &[Source], directory: &Path) -> Result<Value> {
        let mut values = Map::new();
        for (path, spec) in &self.options {
            if !supported(path, spec) {
                continue;
            }
            let Some(effective) = effective(dump, path) else {
                continue;
            };
            let target = files::resolve(sources, directory, path)?;
            let mut state = json!({
                "base":layer(dump, "base", path), "effective":effective,
                "source":target.source, "writable":target.writable, "saved":target.saved,
                "override":layer(dump, "overrides", path), "runtime":layer(dump, "runtime_overrides", path)
            });
            if spec["format"] == "action" {
                state["choices"] = json!(CORNER_ACTIONS);
            }
            values.insert(path.clone(), state);
        }
        Ok(Value::Object(values))
    }

    pub(super) async fn request(
        &mut self,
        method: &str,
        params: Value,
        cancellation: CancellationToken,
    ) -> Result<Value> {
        let editing = matches!(
            method,
            "settings.umbriel.apply" | "settings.umbriel.promote"
        );
        if self.options.is_empty() || (!editing && params["refresh"] == true) {
            self.load(cancellation.clone()).await?;
        }
        let _guard = config::CONFIG_LOCK.lock().await;
        if matches!(method, "settings.umbriel.records" | "settings.umbriel.edit") {
            return Box::pin(super::records::request(
                method,
                params,
                &self.options,
                cancellation,
            ))
            .await;
        }
        if editing {
            ensure!(
                !display::preview_active().await,
                "Confirm or revert the pending display change first"
            );
        }
        let directory = config::config_dir()?
            .canonicalize()
            .context("Cannot open Umbriel configuration directory")?;
        let root = directory.join("config.toml");
        let (mut sources, mut version) = source::load(&root)?;
        let client = Client::from_environment(cancellation.clone())?;
        let mut dump = client.request("config-dump", json!({})).await?;
        if editing {
            let (patch, promotion) = if method == "settings.umbriel.promote" {
                let request: Promotion = serde_json::from_value(params)?;
                let reset = self.promotion(&dump, &request, &version)?;
                let path = &request.path;
                let saved = layer(&dump, "overrides", path);
                let changes = files::prepare(&mut sources, &directory, path, saved)?;
                source::publish(&root, changes, &version, &dump, cancellation).await?;
                (sources, version) = source::load(&root).context(
                    "Dotfiles updated; could not re-read the configuration. Override not cleared",
                )?;
                let reloaded = client
                    .request("config-dump", json!({}))
                    .await
                    .context("Dotfiles updated; could not verify reload. Override not cleared")?;
                ensure!(
                    reloaded["overrides_path"] == dump["overrides_path"]
                        && same_value(layer(&reloaded, "base", path), &request.expected)
                        && same_value(layer(&reloaded, "overrides", path), saved)
                        && layer(&reloaded, "runtime_overrides", path).is_null(),
                    "Dotfiles updated but {path} changed during reload. Override not cleared; refresh."
                );
                dump = reloaded;
                (reset, Some(request))
            } else {
                let patch = serde_json::from_value(params)?;
                self.validate(&dump, &patch, &version)?;
                (patch, None)
            };
            let result = client
                .request("config-overrides", override_batch(&dump, patch))
                .await;
            if promotion.is_some() {
                result.context(
                    "Dotfiles updated; could not confirm override removal. Refresh and retry",
                )?;
            } else {
                result?;
            }
            dump = client
                .request("config-dump", json!({}))
                .await
                .context("Saved; refresh to read current settings")?;
            if let Some(request) = promotion {
                ensure!(
                    layer(&dump, "overrides", &request.path).is_null()
                        && same_value(layer(&dump, "effective", &request.path), &request.expected),
                    "Dotfiles updated but {} did not inherit the saved value. Refresh and retry.",
                    request.path
                );
            }
        }
        ensure!(dump["effective"].is_object(), "Invalid Umbriel config dump");
        let mut result = json!({"revision":self.revision,"version":version,"configPath":root,"writeMode":"overrides",
            "values":self.values(&dump, &sources, &directory)?,"overridesPath":dump["overrides_path"]});
        if !editing {
            result["schema"] = Value::Object(self.options.clone());
            result["changes"] = self.changes.clone();
        }
        Ok(result)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn file(name: &str, text: &str) -> Source {
        Source {
            path: Path::new("local").join(name),
            doc: text.parse().unwrap(),
        }
    }

    fn sample() -> (Catalog, Value) {
        let mut catalog = Catalog::default();
        catalog.options.insert(
            "input.mouse.sensitivity".into(),
            json!({"type":"float","min":-1.0,"max":1.0}),
        );
        catalog
            .options
            .insert("input.mouse.left_handed".into(), json!({"type":"bool"}));
        let dump = json!({
            "overrides_path":"/private/overrides.toml",
            "effective":{"input":{"mouse":{"sensitivity":0.0, "left_handed":null}}},
            "overrides":{}
        });
        (catalog, dump)
    }

    #[test]
    fn individual_edits_preserve_comments_and_json_numeric_round_trips() {
        let (catalog, dump) = sample();
        let patch = serde_json::from_value(json!({
            "expected":{"input.mouse.sensitivity":0, "input.mouse.left_handed":null},
            "set":{"input.mouse.sensitivity":1, "input.mouse.left_handed":false}
        }))
        .unwrap();
        let dir = Path::new("local");
        let mut files = [file(
            "include/input.toml",
            "[input.mouse]\nsensitivity = 0.0 # keep\n",
        )];
        catalog.validate(&dump, &patch, "version").unwrap();
        for (path, value) in &patch.set {
            files::prepare(&mut files, dir, path, value).unwrap();
        }
        assert_eq!(
            files[0].doc.to_string(),
            "[input.mouse]\nsensitivity = 1 # keep\nleft_handed = false\n"
        );
        assert_eq!(
            catalog.values(&dump, &files, dir).unwrap()["input.mouse.left_handed"]["saved"],
            false
        );
    }

    #[test]
    fn reset_inherits_dotfiles_and_restore_uses_the_schema_default() {
        let key = "overview.zoom";
        let mut catalog = Catalog::default();
        let spec = json!({"type":"float","min":0.1,"max":0.75,"default":0.5});
        catalog.options.insert(key.into(), spec.clone());
        let dump = json!({
            "overrides_path":"overrides.toml",
            "base":{"overview":{"zoom":0.45}},
            "overrides":{"overview":{"zoom":0.26}},
            "effective":{"overview":{"zoom":0.26}}
        });
        let dir = Path::new("local");
        let files = [file(
            "include/overview.toml",
            "[overview]\nzoom = 0.45 # keep\n",
        )];
        let values = catalog.values(&dump, &files, dir).unwrap();
        assert_eq!(values[key]["base"], 0.45);
        assert_eq!(values[key]["override"], 0.26);
        let batch = |request| {
            let patch = serde_json::from_value(request).unwrap();
            catalog.validate(&dump, &patch, "current").unwrap();
            override_batch(&dump, patch)
        };
        let reset = json!({"set":{},"unset":[key]});
        assert_eq!(batch(json!({"unset":[key]})), reset);
        assert_eq!(batch(json!({"set":{key:0.45}})), reset);
        assert_eq!(
            batch(json!({"set":{key:spec["default"]}})),
            json!({"set":{key:0.5},"unset":[]})
        );
    }

    #[test]
    fn promotion_requires_a_current_saved_override_and_no_custom_payload() {
        let (catalog, mut dump) = sample();
        let key = "input.mouse.left_handed";
        let params = json!({"version":"current","path":key,"expected":false});
        let request: Promotion = serde_json::from_value(params.clone()).unwrap();
        dump["effective"]["input"]["mouse"]["left_handed"] = json!(false);
        assert!(catalog.promotion(&dump, &request, "current").is_err());
        dump["overrides"] = json!({"input":{"mouse":{"left_handed":false}}});
        assert!(catalog.promotion(&dump, &request, "changed").is_err());
        let reset = catalog.promotion(&dump, &request, "current").unwrap();
        assert_eq!(
            override_batch(&dump, reset),
            json!({"unset":[key],"set":{}})
        );
        dump["runtime_overrides"] = dump["overrides"].clone();
        assert!(catalog.promotion(&dump, &request, "current").is_err());
        let mut injected = params;
        injected["value"] = json!(true);
        assert!(serde_json::from_value::<Promotion>(injected).is_err());
    }

    #[test]
    fn rejects_stale_invalid_and_runtime_overridden_values() {
        let (catalog, mut dump) = sample();
        let key = "input.mouse.sensitivity";
        for patch in [
            json!({"set":{key:2}}),
            json!({"set":{key:"0"}}),
            json!({"set":{key:0},"unset":[key]}),
            json!({"expected":{key:1},"unset":[key]}),
            json!({"version":"stale","unset":[key]}),
            json!({"unset":["output.DP-1.enabled"]}),
            json!({"unset":["general.autostart"]}),
        ] {
            assert!(
                catalog
                    .validate(&dump, &serde_json::from_value(patch).unwrap(), "current")
                    .is_err()
            );
        }
        dump["runtime_overrides"] = json!({"input":{"mouse":{"sensitivity":0.0}}});
        let reset = || serde_json::from_value(json!({"unset":[key]})).unwrap();
        assert!(catalog.validate(&dump, &reset(), "current").is_err());
        dump["runtime_overrides"] = json!({});
        dump["overrides_path"] = Value::Null;
        assert!(catalog.validate(&dump, &reset(), "current").is_err());
        dump["overrides_path"] = json!("overrides.toml");
        dump["overrides"] = json!({"input":{"mouse":{"sensitivity":0.0}}});
        assert!(catalog.validate(&dump, &reset(), "current").is_ok());
    }

    #[test]
    fn validates_structured_options_and_normalized_arrays() {
        let cases = [
            (
                "layout.extent_presets",
                json!({"type":"float_array","min":0.1,"max":4}),
                json!([0.5, 1]),
                json!([0.5, 4.1]),
            ),
            (
                "input.tablet.calibration_matrix",
                json!({"type":"float_array"}),
                json!([1, 0, 0, 0, 1, 0]),
                json!([1, 0]),
            ),
            (
                "layout.new_exits_fullscreen",
                json!({"type":"enum_or_array","values":["pinned","tiled","all"]}),
                json!(["tiled"]),
                json!(["all", "pinned"]),
            ),
            (
                "appearance.title_bar.buttons",
                json!({"type":"string_array","values":["close","maximize"]}),
                json!([]),
                json!(["close", "close"]),
            ),
            (
                "hot_corners.top_left.action",
                json!({"type":"string","format":"action"}),
                json!("overview-toggle spread"),
                json!("spawn arbitrary"),
            ),
        ];
        for (path, spec, good, bad) in cases {
            assert!(supported(path, &spec));
            assert!(valid(path, &spec, &good));
            assert!(!valid(path, &spec, &bad));
        }
        assert!(same_value(&json!([0.5, 1.0]), &json!([0.5, 1])));
        assert!(!same_value(&json!([1, 0]), &json!([0, 1])));
    }

    #[test]
    fn gates_options_on_the_running_dump_and_respects_scalar_overrides() {
        let mut catalog = Catalog::default();
        let axis = "input.mouse.scroll_factor.vertical";
        catalog
            .options
            .insert(axis.into(), json!({"type":"float","min":0.1,"max":10}));
        catalog
            .options
            .insert("screenshot.path".into(), json!({"type":"string"}));
        let mut dump = json!({
            "overrides_path":"/private/overrides.toml",
            "effective":{"input":{"mouse":{"scroll_factor":{"vertical":1.0}}}},
            "runtime_overrides":{"input":{"mouse":{"scroll_factor":1.0}}}
        });
        let files = [file("config.toml", "")];
        let dir = Path::new("local");
        assert_eq!(
            catalog.values(&dump, &files, dir).unwrap()[axis]["runtime"],
            json!(1.0)
        );
        assert!(
            catalog
                .validate(
                    &dump,
                    &serde_json::from_value(json!({"set":{axis:2}})).unwrap(),
                    "current"
                )
                .is_err()
        );
        assert!(
            catalog
                .values(&dump, &files, dir)
                .unwrap()
                .get("screenshot.path")
                .is_none()
        );
        dump["effective"]["screenshot"] = json!({"path":"test.png"});
        assert_eq!(
            catalog.values(&dump, &files, dir).unwrap()["screenshot.path"]["effective"],
            "test.png"
        );
    }

    #[test]
    fn changing_one_scroll_axis_retains_the_other() {
        let axis = "input.touchpad.scroll_factor.vertical";
        let other = "input.touchpad.scroll_factor.horizontal";
        let dump = json!({"overrides":{"input":{"touchpad":{"scroll_factor":1.5}}}});
        for patch in [json!({"set":{axis:2}}), json!({"unset":[axis]})] {
            let batch = override_batch(&dump, serde_json::from_value(patch.clone()).unwrap());
            assert_eq!(batch["unset"], json!(["input.touchpad.scroll_factor"]));
            assert_eq!(batch["set"][other], 1.5);
            assert_eq!(batch["set"].get(axis), patch["set"].get(axis));
        }
        let mut files = [file(
            "include/input.toml",
            "[input.touchpad]\nscroll_factor = 1.5 # both\n",
        )];
        let dir = Path::new("local");
        let changes = files::prepare(&mut files, dir, axis, &json!(2)).unwrap();
        assert!(changes[&files[0].path].contains("# both"));
        assert_eq!(
            files::resolve(&files, dir, other).unwrap().saved,
            Some(json!(1.5))
        );
        assert_eq!(
            files::resolve(&files, dir, axis).unwrap().saved,
            Some(json!(2))
        );
    }

    #[test]
    fn tab_files_and_palette_inheritance_are_independent() {
        let dir = Path::new("local");
        let mut sources = [
            file("include/general.toml", "[general]\nmod_key = 'Super'\n"),
            file("include/overview.toml", "[overview]\nzoom = 0.45\n"),
            file(
                "include/autostart.toml",
                "[general]\nautostart = ['true']\n",
            ),
            file(
                "include/colors-defaults.toml",
                "[colors]\nbackground = '#000000'\n",
            ),
            file(
                "/external/matugen.toml",
                "[colors]\nbackground = '#111111'\n",
            ),
            file("include/colors.toml", "[colors]\n"),
            file("include/input.toml", "[input]\n"),
            file("include/cursor.toml", "[input.cursor]\nsize = 24\n"),
            file("config.toml", ""),
        ];
        let key = "colors.background";
        for (path, value, index) in [
            (key, json!("#222222"), 5),
            ("general.mod_key", json!("Alt"), 0),
            ("screencast.disable_dynamic_confirmation", json!(false), 0),
            ("screenshot.path", json!("~/Pictures/%Y-%m-%d.png"), 0),
            ("screenshot.confirm_region", json!(false), 0),
            ("overview.switcher.style", json!("grid"), 1),
            ("overview.switcher.mru", json!(true), 1),
            ("hot_corners.top_left.enabled", json!(true), 1),
            ("input.cursor.hide_when_typing", json!(true), 7),
        ] {
            let changes = files::prepare(&mut sources, dir, path, &value).unwrap();
            assert_eq!(changes.len(), 1);
            assert!(changes.contains_key(&sources[index].path));
        }
        assert!(sources[7].doc.to_string().contains("size = 24"));
        let target = files::resolve(&sources, dir, key).unwrap();
        assert_eq!(target.saved, Some(json!("#222222")));
        assert!(files::prepare(&mut sources[..5], dir, key, &json!("#333333")).is_err());
        assert_eq!(
            sources[4].doc.to_string(),
            "[colors]\nbackground = '#111111'\n"
        );
    }

    #[test]
    fn x11_input_uses_effective_value_even_without_an_explicit_setting() {
        let (mut catalog, mut dump) = sample();
        let key = "input.x11_input_allow";
        catalog
            .options
            .insert(key.into(), json!({"type":"bool","default":false}));
        dump["base"] = json!({"input":{"x11_input_allow":false}});
        dump["effective"]["input"]["x11_input_allow"] = json!(false);
        for config in [
            "[input]\n# x11_input_allow = false\n",
            "[input]\nx11_input_allow = false\n",
        ] {
            let sources = [file("include/input.toml", config)];
            let values = catalog.values(&dump, &sources, Path::new("local")).unwrap();
            assert_eq!(values[key]["effective"], false);
            assert_eq!(values[key]["base"], false);
        }
        let patch =
            serde_json::from_value(json!({"expected":{key:false},"set":{key:true}})).unwrap();
        catalog.validate(&dump, &patch, "version").unwrap();
        assert_eq!(override_batch(&dump, patch)["set"][key], true);
        dump["runtime_overrides"] = json!({"input":{"x11_input_allow":false}});
        let patch = serde_json::from_value(json!({"set":{key:true}})).unwrap();
        assert!(catalog.validate(&dump, &patch, "version").is_err());
    }

    #[test]
    fn limits_writes_and_reports_schema_changes() {
        let spec = json!({"type":"bool"});
        for path in [
            "output.enabled",
            "input.device[].tap",
            "keybinds.<name>.repeat",
            "input.cursor.size",
        ] {
            assert!(!supported(path, &spec));
        }
        let previous = json!({"old":{},"shared":{"type":"int"}});
        let current = json!({"new":{},"shared":{"type":"enum"}});
        assert_eq!(
            compare(current.as_object().unwrap(), previous.as_object().unwrap()),
            json!({"added":["new"],"removed":["old"],"changed":["shared"]})
        );
    }
}
