use super::super::source::{Source, as_json, lookup, to_toml};
use crate::integrations::umbriel::config::set_value;
use anyhow::{Context, Result, ensure};
use serde_json::Value;
use std::collections::BTreeMap;
use std::path::{Path, PathBuf};
use toml_edit::{DocumentMut, InlineTable, Item, Table, Value as Toml};

pub(super) fn preferred(path: &str) -> Option<&'static str> {
    Some(match path.split_once('.')?.0 {
        "general" | "screencast" | "screenshot" => "general.toml",
        "appearance" => "appearance.toml",
        "colors" => "colors.toml",
        "layout" => "layout.toml",
        "workspaces" => "workspaces.toml",
        "input" if path.starts_with("input.cursor.") => "cursor.toml",
        "input" => "input.toml",
        "animation" => "animations.toml",
        "effects" => "effects.toml",
        "overview" | "hot_corners" => "overview.toml",
        _ => return None,
    })
}

fn declaration<'a>(doc: &'a DocumentMut, path: &str) -> Option<&'a Item> {
    lookup(doc, path).or_else(|| {
        let (parent, _) = path.rsplit_once('.')?;
        if !parent.ends_with(".scroll_factor") {
            return None;
        }
        lookup(doc, parent).filter(|item| item.is_integer() || item.is_float())
    })
}

pub(super) struct Target {
    index: usize,
    pub source: PathBuf,
    pub writable: bool,
    pub saved: Option<Value>,
}

pub(super) fn resolve(files: &[Source], directory: &Path, path: &str) -> Result<Target> {
    let preferred = directory
        .join("include")
        .join(preferred(path).context("Invalid group")?);
    let index = files
        .iter()
        .rposition(|file| file.path == preferred || declaration(&file.doc, path).is_some())
        .unwrap_or(files.len() - 1);
    let file = &files[index];
    let local = file.path.strip_prefix(directory).ok();
    Ok(Target {
        index,
        source: local.unwrap_or(&file.path).into(),
        writable: local.is_some(),
        saved: declaration(&file.doc, path).map(as_json).transpose()?,
    })
}

fn edit(doc: &mut DocumentMut, path: &str, value: &Value) -> Result<()> {
    let (parent, key) = path.rsplit_once('.').context("Invalid option path")?;
    let mut slot = doc.as_item_mut();
    for part in parent.split('.') {
        let inline = slot.is_inline_table();
        let table = slot
            .as_table_like_mut()
            .context("Expected a settings table")?;
        if !table.contains_key(part) {
            let item = if inline {
                Item::Value(Toml::InlineTable(InlineTable::new()))
            } else {
                Item::Table(Table::new())
            };
            table.insert(part, item);
        }
        slot = table.get_mut(part).context("Missing settings group")?;
        if part == "scroll_factor" && (slot.is_float() || slot.is_integer()) {
            let factor = to_toml(&as_json(slot)?)?;
            let mut axes = InlineTable::new();
            axes.insert("horizontal", factor.clone());
            axes.insert("vertical", factor);
            set_value(slot, Toml::InlineTable(axes));
        }
    }
    let table = slot
        .as_table_like_mut()
        .context("Expected a settings table")?;
    if let Some(item) = table.get_mut(key) {
        set_value(item, to_toml(value)?);
    } else {
        table.insert(key, Item::Value(to_toml(value)?));
    }
    Ok(())
}

pub(super) fn prepare(
    files: &mut [Source],
    directory: &Path,
    path: &str,
    value: &Value,
) -> Result<BTreeMap<PathBuf, String>> {
    let target = resolve(files, directory, path)?;
    ensure!(
        target.writable,
        "{path} belongs to a read-only external include"
    );
    let file = &mut files[target.index];
    edit(&mut file.doc, path, value)?;
    Ok(BTreeMap::from([(file.path.clone(), file.doc.to_string())]))
}
