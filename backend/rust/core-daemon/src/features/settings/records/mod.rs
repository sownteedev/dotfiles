mod document;
#[cfg(test)]
mod tests;

use super::source::{self, Source, as_json, load, lookup};
use crate::features::display;
use crate::integrations::umbriel::{client::Client, config};
use anyhow::{Context, Result, bail, ensure};
use serde::{Deserialize, Serialize};
use serde_json::{Map, Value, json};
use std::path::Path;
use tokio_util::sync::CancellationToken;

const DISPLAY_FIELDS: &[&str] = &[
    "enabled",
    "mode",
    "transform",
    "position",
    "scale",
    "focus_at_startup",
    "vrr",
];

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Change {
    group: String,
    version: Option<String>,
    index: Option<usize>,
    after: Option<String>,
    #[serde(rename = "newSection")]
    new_section: Option<String>,
    entry: Option<Entry>,
    #[serde(default)]
    remove: bool,
    destination: Option<usize>,
}

#[derive(Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
struct Entry {
    #[serde(default)]
    key: String,
    #[serde(default)]
    app: String,
    value: Value,
}

#[derive(Serialize)]
struct Row {
    #[serde(flatten)]
    entry: Entry,
    source: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    section: Option<String>,
    #[serde(skip)]
    file: usize,
    offset: usize,
    writable: bool,
}

fn preferred(group: &str) -> Result<&'static str> {
    Ok(match group {
        "keybinds" | "global_shortcuts" => "keybinds.toml",
        "window_rule" => "window-rules.toml",
        "layer_rule" => "layer-rules.toml",
        "workspace" => "workspaces.toml",
        "input.device" | "input" => "input.toml",
        "output" => "outputs.toml",
        "scratchpad" => "scratchpad.toml",
        "security_context_rule" => "security.toml",
        "effects.preset" | "effects.pool" => "effects.toml",
        "animation.beziers" | "animation.springs" => "animations.toml",
        "general.autostart" => "autostart.toml",
        "environment" => "environment.toml",
        "drm" => "drm.toml",
        "events" => "switch-events.toml",
        "include.files" | "include.optional.files" => "config.toml",
        _ => bail!("Unknown Umbriel collection"),
    })
}

fn is_strings(group: &str) -> bool {
    matches!(
        group,
        "general.autostart" | "include.files" | "include.optional.files"
    )
}

fn is_list(group: &str) -> bool {
    is_strings(group)
        || matches!(
            group,
            "window_rule"
                | "layer_rule"
                | "security_context_rule"
                | "scratchpad"
                | "input.device"
                | "workspace"
        )
}

fn keybind_heading<'key>(key: &'key toml_edit::Key, marker: &str) -> Option<&'key str> {
    let prefix = key.leaf_decor().prefix()?.as_str()?;
    prefix.lines().rev().find_map(|line| {
        let title = line.trim().strip_prefix(marker)?.trim_matches('#').trim();
        (!title.contains('=') && title.contains(char::is_alphanumeric)).then_some(title)
    })
}

fn keybind_marker(table: &dyn toml_edit::TableLike) -> &'static str {
    let mut marker = "##";
    for (name, _) in table.iter() {
        if let Some(key) = table.key(name) {
            if keybind_heading(key, "##").is_some() {
                return "##";
            }
            if keybind_heading(key, "#").is_some() {
                marker = "#";
            }
        }
    }
    marker
}

fn rows(files: &[Source], root: &Path, group: &str) -> Result<Vec<Row>> {
    let mut rows = Vec::new();
    for (file, source) in files.iter().enumerate() {
        let Some(item) = lookup(&source.doc, group) else {
            continue;
        };
        let relative = source.path.strip_prefix(root).ok();
        let mut push = |app: &str, key: &str, offset, value, section: Option<&str>| {
            rows.push(Row {
                entry: Entry {
                    app: app.into(),
                    key: key.into(),
                    value,
                },
                source: relative.unwrap_or(&source.path).display().to_string(),
                section: section.map(str::to_owned),
                file,
                offset,
                writable: relative.is_some(),
            })
        };
        if is_list(group) {
            for (offset, value) in as_json(item)?
                .as_array()
                .context("Invalid list")?
                .iter()
                .enumerate()
            {
                push("", "", offset, value.clone(), None);
            }
        } else {
            let table = item.as_table_like().context("Invalid collection")?;
            let marker = (group == "keybinds").then(|| keybind_marker(table));
            let mut section = None;
            for (key, value) in table.iter() {
                if let Some(marker) = marker {
                    section = table
                        .key(key)
                        .and_then(|key| keybind_heading(key, marker))
                        .or(section);
                }
                if group == "global_shortcuts" {
                    for (id, chord) in value.as_table_like().context("Invalid shortcut")?.iter() {
                        push(key, id, 0, as_json(chord)?, None);
                    }
                } else if group != "input" || key == "x11_input_allow" {
                    push("", key, 0, as_json(value)?, section);
                }
            }
        }
    }
    Ok(rows)
}

fn chord(key: &str, modifier: &str) -> String {
    let (map, keys) = key.split_once(',').unwrap_or(("", key));
    let mut parts: Vec<_> = keys
        .split('+')
        .map(|part| {
            let part = if part.trim().eq_ignore_ascii_case("mod") {
                modifier
            } else {
                part.trim()
            };
            match part.to_ascii_lowercase().as_str() {
                "win" | "logo" => "super".into(),
                "control" => "ctrl".into(),
                other => other.to_owned(),
            }
        })
        .collect();
    parts.sort();
    format!("{map},{}", parts.join("+"))
}

fn check_entry(
    change: &Change,
    rows: &[Row],
    modifier: &str,
    schema: &Map<String, Value>,
) -> Result<()> {
    let group = change.group.as_str();
    let old = change
        .index
        .map(|index| rows.get(index).context("Invalid entry index"))
        .transpose()?;
    ensure!(
        old.is_none_or(|row| row.writable),
        "External include is read-only"
    );
    ensure!(
        usize::from(change.remove)
            + usize::from(change.entry.is_some())
            + usize::from(change.destination.is_some())
            == 1,
        "Select one operation"
    );
    ensure!(
        (change.after.is_none() && change.new_section.is_none())
            || (group == "keybinds" && old.is_none() && change.entry.is_some()),
        "Only new keybinds can specify an insertion point"
    );
    if let Some(title) = &change.new_section {
        ensure!(change.after.is_none(), "Choose an existing or a new group");
        let name = title.trim();
        ensure!(
            name.chars().count() <= 64
                && name.contains(char::is_alphanumeric)
                && !name.contains(['#', '='])
                && !title.contains(char::is_control),
            "Invalid keybind group name"
        );
        let folded = name.to_lowercase();
        ensure!(
            !rows
                .iter()
                .any(|row| row.section.as_deref().unwrap_or("General").to_lowercase() == folded),
            "Keybind group already exists: {name}"
        );
    }
    if group == "output" {
        let before = &old.context("Use Display to add outputs")?.entry;
        let new = change
            .entry
            .as_ref()
            .context("Use Display to remove outputs")?;
        ensure!(
            new.key == before.key,
            "Use Display to change the output name"
        );
        for &field in DISPLAY_FIELDS {
            let left = before.value.get(field);
            let right = new.value.get(field);
            let unchanged = left == right
                || left.is_some_and(|value| {
                    value.is_number() && value.as_f64() == right.and_then(Value::as_f64)
                });
            ensure!(unchanged, "Use Display preview for {field}");
        }
    }
    if let Some(next) = change.destination {
        let row = old.context("Select a row to move")?;
        ensure!(
            is_list(group)
                && next.abs_diff(row.offset) == 1
                && rows
                    .iter()
                    .any(|other| other.file == row.file && other.offset == next),
            "Cannot move across files"
        );
    }
    let Some(entry) = &change.entry else {
        ensure!(old.is_some(), "Select an existing entry");
        return Ok(());
    };
    let value = &entry.value;
    ensure!(value.to_string().len() < 128 * 1024, "Entry too large");
    if is_strings(group) {
        let value = value
            .as_str()
            .filter(|text| !text.trim().is_empty())
            .context("Enter a command or file")?;
        if group.starts_with("include.") {
            ensure!(
                value.ends_with(".toml") && !value.contains(['\n', '\r']),
                "Expected a TOML file"
            );
        }
    } else if is_list(group) {
        ensure!(
            value.as_object().is_some_and(|fields| !fields.is_empty()),
            "Expected a non-empty rule"
        );
        if group == "security_context_rule" {
            ensure!(
                value["match"]
                    .as_object()
                    .is_some_and(|fields| !fields.is_empty())
                    && value["allow_globals"]
                        .as_array()
                        .is_some_and(|items| !items.is_empty()),
                "Choose an application or sandbox and at least one allowed global"
            );
        }
    } else {
        ensure!(
            !entry.key.trim().is_empty() && !entry.key.contains(['\n', '\r']),
            "Enter a name"
        );
        ensure!(
            group == "global_shortcuts" || entry.app.is_empty(),
            "Unexpected application ID"
        );
        for (index, row) in rows.iter().enumerate() {
            if Some(index) == change.index || row.entry.app != entry.app {
                continue;
            }
            let duplicate = if group == "keybinds" {
                chord(&entry.key, modifier) == chord(&row.entry.key, modifier)
            } else {
                entry.key == row.entry.key
            };
            ensure!(!duplicate, "Already configured: {}", row.entry.key);
        }
        match group {
            "input" => ensure!(
                entry.key == "x11_input_allow" && value.is_boolean(),
                "Invalid security option"
            ),
            "events" | "drm" => ensure!(
                schema.contains_key(&format!("{group}.{}", entry.key)) && !entry.key.contains('.'),
                "Unknown option"
            ),
            "global_shortcuts" => ensure!(
                !entry.app.trim().is_empty() && value.is_string(),
                "Enter the application ID and shortcut"
            ),
            "environment" => ensure!(value.is_string(), "Expected a string"),
            "keybinds" => ensure!(
                [value, &value["action"], &value["release"]]
                    .iter()
                    .any(|field| field.as_str().is_some_and(|text| !text.trim().is_empty())),
                "Enter a press or release action"
            ),
            "animation.beziers" => ensure!(
                value
                    .as_array()
                    .is_some_and(|points| points.len() == 4 && points.iter().all(Value::is_number)),
                "Expected four control points"
            ),
            _ => ensure!(value.is_object(), "Expected a table"),
        }
    }
    Ok(())
}

fn blocked(group: &str, dump: &Value) -> bool {
    let path = if group == "input" {
        "input.x11_input_allow"
    } else {
        group
    };
    ["runtime_overrides", "overrides"].iter().any(|layer| {
        let Some(settings) = path
            .split('.')
            .try_fold(&dump[*layer], |node, key| node.get(key))
        else {
            return false;
        };
        if group == "output"
            && let Some(outputs) = settings.as_object()
        {
            return outputs.values().any(|output| {
                output.as_object().is_none_or(|fields| {
                    fields
                        .keys()
                        .any(|key| !DISPLAY_FIELDS.contains(&key.as_str()))
                })
            });
        }
        !settings.is_null()
    })
}

pub(super) async fn request(
    method: &str,
    params: Value,
    schema: &Map<String, Value>,
    cancellation: CancellationToken,
) -> Result<Value> {
    let change: Change = serde_json::from_value(params)?;
    let group = change.group.as_str();
    let filename = preferred(group)?;
    let directory = config::config_dir()?
        .canonicalize()
        .context("Cannot open Umbriel configuration directory")?;
    let root = directory.join("config.toml");
    let client = Client::from_environment(cancellation.clone())?;
    let dump = client.request("config-dump", json!({})).await?;
    ensure!(dump["effective"].is_object(), "Invalid compositor response");
    let modifier = dump["effective"]["general"]["mod_key"]
        .as_str()
        .unwrap_or("Super");
    let readonly = blocked(group, &dump);
    let (mut files, version) = load(&root)?;
    let entries = rows(&files, &directory, group)?;
    let target = if group.starts_with("include.") {
        files.len() - 1
    } else {
        files
            .iter()
            .rposition(|file| {
                file.path.starts_with(&directory) && lookup(&file.doc, group).is_some()
            })
            .or_else(|| {
                files
                    .iter()
                    .position(|file| file.path == directory.join("include").join(filename))
            })
            .unwrap_or(files.len() - 1)
    };
    if method == "settings.umbriel.edit" {
        ensure!(!readonly, "An override is active for this collection");
        ensure!(
            !display::preview_active().await,
            "Finish the display preview first"
        );
        ensure!(
            change.version.as_ref() == Some(&version),
            "Configuration changed. Refresh before saving."
        );
        check_entry(&change, &entries, modifier, schema)?;
        let old = change.index.map(|index| &entries[index]);
        let file = &mut files[old.map_or(target, |row| row.file)];
        ensure!(
            file.path.starts_with(&directory),
            "External includes are read-only"
        );
        document::edit(&mut file.doc, group, old, &change)?;
        let result = source::publish(
            &root,
            [(file.path.clone(), file.doc.to_string())].into(),
            &version,
            &dump,
            cancellation,
        )
        .await;
        if group == "environment" && result.is_err() {
            bail!("Could not apply environment changes. Check variable names and refresh.");
        }
        result?;
        return Ok(json!({"saved":true}));
    }
    let mut result = json!({"version":version, "group":group, "rows":entries, "modifier":modifier, "readonly":readonly,
        "target":files[target].path.strip_prefix(&directory).unwrap_or(&files[target].path).display().to_string()});
    if group == "keybinds" {
        let help = config::command(&["msg", "--help"], cancellation)
            .await
            .unwrap_or_default();
        result["actions"] = String::from_utf8_lossy(&help)
            .lines()
            .filter_map(|line| {
                let text = line.strip_prefix("  ")?;
                let name = text.split_whitespace().next()?;
                if !name.starts_with(|ch: char| ch.is_ascii_lowercase()) || text.starts_with(' ') {
                    return None;
                }
                Some(json!({"name":name,"label":text.split("  ").next().unwrap_or(name).trim()}))
            })
            .collect();
    }
    Ok(result)
}
