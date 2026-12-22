use super::super::source::{as_json, to_toml};
use crate::integrations::umbriel::config::set_value;
use anyhow::{Context, Result};
use serde_json::Value;
use std::collections::HashSet;
use toml_edit::{Array, ArrayOfTables, DocumentMut, Item, Key, Table, TableLike, Value as Toml};

fn position_keybind(
    table: &mut Table,
    previous: Option<&super::Row>,
    change: &super::Change,
) -> Result<()> {
    if let Some(title) = &change.new_section {
        let marker = super::keybind_marker(table);
        let mut key = Key::new(&change.entry.as_ref().context("Missing keybind")?.key);
        key.leaf_decor_mut()
            .set_prefix(format!("\n{marker} {}\n", title.trim()));
        table.insert_formatted(&key, Item::None);
        return Ok(());
    }
    let Some(anchor) = previous
        .map(|row| row.entry.key.as_str())
        .or(change.after.as_deref())
    else {
        return Ok(());
    };
    if previous.is_some()
        && change
            .entry
            .as_ref()
            .is_some_and(|entry| entry.key == anchor)
    {
        return Ok(());
    }
    let mut keys = table.iter().map(|(key, _)| key);
    keys.find(|key| *key == anchor)
        .context("Missing keybind insertion point")?;
    let following: Vec<_> = keys.map(str::to_owned).collect();
    let original = previous.and_then(|_| table.remove_entry(anchor));
    let Some(entry) = &change.entry else {
        if let Some((key, _)) = original
            && let Some(prefix) = key.leaf_decor().prefix().and_then(|raw| raw.as_str())
            && prefix.contains('#')
            && let Some(mut next) = following.first().and_then(|name| table.key_mut(name))
        {
            let rest = next
                .leaf_decor()
                .prefix()
                .and_then(|raw| raw.as_str())
                .unwrap_or_default();
            let combined = format!("{prefix}{rest}");
            next.leaf_decor_mut().set_prefix(combined);
        }
        return Ok(());
    };
    let mut key = Key::new(&entry.key);
    let item = if let Some((old, value)) = original {
        *key.leaf_decor_mut() = old.leaf_decor().clone();
        value
    } else {
        Item::None
    };
    table.insert_formatted(&key, item);
    // TOML inserts at the end. A stable partition restores the original neighbors.
    let tail: HashSet<_> = following.into_iter().collect();
    table.sort_values_by(|left, _, right, _| {
        tail.contains(left.get()).cmp(&tail.contains(right.get()))
    });
    Ok(())
}

fn patch(table: &mut dyn TableLike, fields: &Value) -> Result<()> {
    let fields = fields.as_object().context("Expected a table")?;
    let deleted: Vec<_> = table
        .iter()
        .filter(|(key, _)| !fields.contains_key(*key))
        .map(|(key, _)| key.to_owned())
        .collect();
    for key in deleted {
        table.remove(&key);
    }
    for (key, value) in fields {
        if let Some(existing) = table.get_mut(key) {
            if as_json(existing)? == *value {
                continue;
            }
            if let Some(nested) = existing.as_table_like_mut().filter(|_| value.is_object()) {
                patch(nested, value)?;
            } else {
                set_value(existing, to_toml(value)?);
            }
        } else {
            table.insert(key, Item::Value(to_toml(value)?));
        }
    }
    Ok(())
}

pub(super) fn edit(
    doc: &mut DocumentMut,
    group: &str,
    previous: Option<&super::Row>,
    change: &super::Change,
) -> Result<()> {
    let mut target = doc.as_item_mut();
    for part in group.split('.') {
        target = &mut target[part];
    }
    let entry = change.entry.as_ref();
    let index = previous.map(|row| row.offset);
    if super::is_list(group) {
        if target.is_none() {
            *target = if super::is_strings(group) {
                Item::Value(Toml::Array(Array::new()))
            } else {
                Item::ArrayOfTables(ArrayOfTables::new())
            };
        }
        if let Some(list) = target.as_array_of_tables_mut() {
            if let Some(index) = index {
                if let Some(next) = change.destination {
                    let here = list.get(index).unwrap().position();
                    let there = list.get(next).unwrap().position();
                    let mut first = list.remove(index);
                    first.set_position(there);
                    list.insert(next, first);
                    list.get_mut(index).unwrap().set_position(here);
                } else if let Some(entry) = entry {
                    patch(list.get_mut(index).context("Missing rule")?, &entry.value)?;
                } else {
                    list.remove(index);
                }
            } else {
                let mut table = Table::new();
                patch(&mut table, &entry.context("Missing entry")?.value)?;
                list.push(table);
            }
        } else {
            let list = target.as_array_mut().context("Expected a list")?;
            if let Some(index) = index {
                if let Some(next) = change.destination {
                    let value = list.remove(index);
                    list.insert_formatted(next, value);
                } else if let Some(entry) = entry {
                    list.replace(index, to_toml(&entry.value)?);
                } else {
                    list.remove(index);
                }
            } else {
                let mut value = to_toml(&entry.context("Missing entry")?.value)?;
                if let Some(last) = list.iter().last()
                    && let Some(prefix) = last.decor().prefix().and_then(|raw| raw.as_str())
                {
                    if prefix.trim().is_empty() {
                        value.decor_mut().set_prefix(prefix);
                    }
                }
                list.push_formatted(value);
            }
        }
        return Ok(());
    }
    if target.is_none() {
        *target = Item::Table(Table::new());
    }
    if group == "keybinds"
        && (target.is_table() || change.after.is_some() || change.new_section.is_some())
    {
        position_keybind(
            target.as_table_mut().context("Expected a keybind table")?,
            previous,
            change,
        )?;
    } else if let Some(old) = previous
        && entry.is_none_or(|new| old.entry.key != new.key || old.entry.app != new.app)
    {
        let table = if group == "global_shortcuts" {
            &mut target[&old.entry.app]
        } else {
            &mut *target
        };
        table
            .as_table_like_mut()
            .context("Missing table")?
            .remove(&old.entry.key);
        if group == "global_shortcuts" && table.as_table_like().is_some_and(|app| app.is_empty()) {
            target
                .as_table_like_mut()
                .context("Missing shortcuts table")?
                .remove(&old.entry.app);
        }
    }
    if let Some(entry) = entry {
        if group == "global_shortcuts" {
            target = &mut target[&entry.app];
            if target.is_none() {
                *target = Item::Table(Table::new());
            }
        }
        let slot = &mut target[&entry.key];
        if group == "keybinds"
            && previous.is_some_and(|row| row.entry.value == entry.value)
            && !slot.is_none()
        {
            return Ok(());
        }
        if entry.value.is_object() && group != "keybinds" && slot.is_none() {
            *slot = Item::Table(Table::new());
        }
        if let Some(table) = slot.as_table_like_mut().filter(|_| entry.value.is_object()) {
            patch(table, &entry.value)?;
        } else {
            set_value(slot, to_toml(&entry.value)?);
        }
    }
    Ok(())
}
