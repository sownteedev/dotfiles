use crate::infrastructure::command::command_path;
use crate::integrations::umbriel::config::{self, expanded_path};
use anyhow::{Context, Result, bail, ensure};
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use std::collections::BTreeMap;
use std::{
    fs,
    path::{Path, PathBuf},
};
use tokio_util::sync::CancellationToken;
use toml_edit::{Array, DocumentMut, InlineTable, Item, Value as Toml};

pub(super) struct Source {
    pub path: PathBuf,
    pub doc: DocumentMut,
}

pub(super) fn load(root: &Path) -> Result<(Vec<Source>, String)> {
    let mut files = Vec::new();
    let mut digest = Sha256::new();
    visit(root, &mut files, &mut Vec::new(), &mut digest)?;
    Ok((files, format!("{:x}", digest.finalize())))
}

pub(super) async fn publish(
    root: &Path,
    changes: BTreeMap<PathBuf, String>,
    version: &str,
    dump: &Value,
    cancellation: CancellationToken,
) -> Result<()> {
    let executable = command_path("umbriel").context("Umbriel is not installed")?;
    config::publish_checked(
        root,
        &changes,
        cancellation,
        &executable,
        dump["overrides_path"].as_str(),
        || {
            ensure!(
                load(root)?.1 == version,
                "Configuration changed during validation. Refresh before saving."
            );
            Ok(())
        },
    )
    .await
}

fn visit(
    path: &Path,
    files: &mut Vec<Source>,
    stack: &mut Vec<PathBuf>,
    digest: &mut Sha256,
) -> Result<()> {
    let path = path
        .canonicalize()
        .context("Cannot resolve Umbriel configuration")?;
    ensure!(
        stack.len() < 32 && files.len() < 256 && !stack.contains(&path),
        "Invalid Umbriel include chain"
    );
    stack.push(path.clone());
    let text = fs::read_to_string(&path).with_context(|| format!("Read {}", path.display()))?;
    digest.update(path.as_os_str().as_encoded_bytes());
    digest.update([0]);
    digest.update(text.as_bytes());
    digest.update([0]);
    let doc: DocumentMut = text
        .parse()
        .with_context(|| format!("Invalid TOML in {}", path.display()))?;
    for name in ["include.files", "include.optional.files"] {
        if let Some(list) = lookup(&doc, name) {
            for item in list.as_array().context("Invalid include list")? {
                let child = expanded_path(
                    path.parent().context("Missing parent")?,
                    item.as_str().context("Invalid include")?,
                )?;
                if name == "include.files" || child.exists() {
                    visit(&child, files, stack, digest)?;
                }
            }
        }
    }
    stack.pop();
    files.push(Source { path, doc });
    Ok(())
}

pub(super) fn lookup<'a>(doc: &'a DocumentMut, path: &str) -> Option<&'a Item> {
    path.split('.')
        .try_fold(doc.as_item(), |item, part| item.get(part))
}

pub(super) fn as_json(item: &Item) -> Result<Value> {
    if let Some(table) = item.as_table_like() {
        let mut object = json!({});
        for (key, child) in table.iter() {
            object[key] = as_json(child)?;
        }
        return Ok(object);
    }
    if let Some(array) = item.as_array_of_tables() {
        return (0..array.len())
            .map(|index| as_json(&item[index]))
            .collect();
    }
    let value = item.as_value().context("Unsupported Umbriel setting")?;
    Ok(match value {
        Toml::String(text) => json!(text.value()),
        Toml::Boolean(flag) => json!(flag.value()),
        Toml::Integer(number) => json!(number.value()),
        Toml::Float(number) => json!(number.value()),
        Toml::Array(list) => (0..list.len())
            .map(|index| as_json(&item[index]))
            .collect::<Result<Value>>()?,
        _ => bail!("Unsupported Umbriel value"),
    })
}

pub(super) fn to_toml(value: &Value) -> Result<Toml> {
    Ok(match value {
        Value::String(text) => Toml::from(text),
        Value::Bool(flag) => Toml::from(*flag),
        Value::Number(number) if number.is_i64() => Toml::from(number.as_i64().unwrap()),
        Value::Number(number) => Toml::from(number.as_f64().context("Invalid number")?),
        Value::Array(items) => {
            let mut array = Array::new();
            for item in items {
                array.push(to_toml(item)?);
            }
            Toml::Array(array)
        }
        Value::Object(fields) => {
            let mut table = InlineTable::new();
            for (key, child) in fields {
                table.insert(key, to_toml(child)?);
            }
            Toml::InlineTable(table)
        }
        Value::Null => bail!("Empty field"),
    })
}
