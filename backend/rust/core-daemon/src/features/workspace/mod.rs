use crate::infrastructure::job::JobRegistry;
use crate::integrations::umbriel::client::Client;
use anyhow::{Context, Result, bail};
use serde_json::{Value, json};
use tokio::sync::Mutex;
use tokio_util::sync::CancellationToken;

#[derive(Clone)]
pub struct WorkspaceBackend {
    jobs: JobRegistry,
}

impl WorkspaceBackend {
    pub fn new(jobs: JobRegistry) -> Self {
        Self { jobs }
    }

    pub async fn request(&self, mut params: Value) -> Result<Value> {
        let job_id = JobRegistry::take_job_id(&mut params);
        let job = self.jobs.begin(job_id.as_deref());
        Box::pin(request(params, job.cancellation())).await
    }
}

static ACTION_LOCK: Mutex<()> = Mutex::const_new(());

async fn resolve(client: &Client, requested: &Value) -> Result<Value> {
    let output = requested["output"].as_str().unwrap_or("");
    if requested["id"].is_null() && output.is_empty() {
        bail!("Destination output is required when selecting a workspace by name or index");
    }
    client
        .list("workspaces")
        .await?
        .into_iter()
        .find(|workspace| {
            if !requested["id"].is_null() {
                return workspace["id"] == requested["id"];
            }
            workspace["output"] == output
                && if requested["name"]
                    .as_str()
                    .is_some_and(|name| !name.is_empty())
                {
                    workspace["named"] == true && workspace["name"] == requested["name"]
                } else {
                    workspace["index"] == requested["idx"]
                }
        })
        .context("Destination workspace is no longer available")
}

async fn ensure_focused(client: &Client, window: &str) -> Result<()> {
    if client.request("focused-window", json!({})).await?["id"] != window {
        bail!("Window focus changed; move cancelled");
    }
    Ok(())
}

fn fields(workspace: &Value) -> Value {
    if workspace["named"] == true {
        json!({"workspace": workspace["name"]})
    } else {
        json!({"workspace": workspace["index"], "output": workspace["output"]})
    }
}

fn column(window: &Value) -> i64 {
    window["column"].as_i64().unwrap_or(-1)
}

async fn reorder(client: &Client, window_id: &str, target: i64) -> Result<()> {
    let windows = client.list("windows").await?;
    let Some(window) = windows.iter().find(|window| window["id"] == window_id) else {
        return Ok(());
    };
    if window["floating"] == true || window["fullscreen"] == true || column(window) < 0 {
        return Ok(());
    }
    let workspace = window["workspace"].clone();
    let maximum = windows
        .iter()
        .filter(|window| window["workspace"] == workspace && window["floating"] != true)
        .map(column)
        .max()
        .unwrap_or(0);
    let destination = target.clamp(0, maximum.max(0));
    for _ in 0..windows.len() * 2 + 1 {
        let current = client.list("windows").await?;
        let Some(window) = current.iter().find(|window| window["id"] == window_id) else {
            return Ok(());
        };
        if window["workspace"] != workspace
            || window["floating"] == true
            || window["fullscreen"] == true
            || column(window) < 0
            || column(window) == destination
        {
            return Ok(());
        }
        let direction = if column(window) > destination { -1 } else { 1 };
        if current.iter().any(|entry| {
            entry["fullscreen"] == true
                && entry["workspace"] == workspace
                && column(entry) == column(window) + direction
        }) {
            return Ok(());
        }
        ensure_focused(client, window_id).await?;
        let peers = current
            .iter()
            .filter(|entry| {
                entry["workspace"] == workspace
                    && column(entry) == column(window)
                    && entry["floating"] != true
            })
            .count();
        let prefix = if peers == 1 {
            "column-move-"
        } else {
            "window-move-"
        };
        client
            .action(
                &format!("{prefix}{}", if direction < 0 { "left" } else { "right" }),
                json!({}),
            )
            .await?;
    }
    bail!("Window position did not settle")
}

async fn restore(
    client: &Client,
    window_id: &str,
    previous: &Value,
    previous_workspace: &Value,
) -> Result<()> {
    if client.request("focused-window", json!({})).await?["id"] != window_id {
        return Ok(());
    }
    if !previous.is_null() {
        if previous["id"] != window_id
            && client
                .list("windows")
                .await?
                .iter()
                .any(|window| window["id"] == previous["id"])
        {
            client
                .action("window-focus", json!({"window":previous["id"]}))
                .await?;
        }
    } else if !previous_workspace.is_null() {
        let workspace = resolve(client, &json!({"id":previous_workspace["id"]})).await?;
        client
            .action("workspace-switch", fields(&workspace))
            .await?;
    }
    Ok(())
}

async fn move_window(client: &Client, requested: &Value) -> Result<()> {
    let window_id = requested["window_id"]
        .as_str()
        .context("window_id is required")?;
    let windows = client.list("windows").await?;
    let Some(window) = windows.iter().find(|window| window["id"] == window_id) else {
        return Ok(());
    };
    let destination = if requested["workspace"].is_object() {
        resolve(client, &requested["workspace"]).await?["id"].clone()
    } else {
        window["workspace"].clone()
    };
    let moving = window["workspace"] != destination;
    let target = windows
        .iter()
        .find(|entry| {
            entry["id"] == requested["target_window_id"]
                && entry["id"] != window_id
                && entry["workspace"] == destination
                && entry["floating"] != true
                && column(entry) >= 0
        })
        .map(column);
    if !moving
        && (target.is_none()
            || window["floating"] == true
            || window["fullscreen"] == true
            || column(window) < 0
            || Some(column(window)) == target)
    {
        return Ok(());
    }
    let previous = client.request("focused-window", json!({})).await?;
    let follow = previous["id"] == window_id;
    let previous_workspace = if previous.is_null() {
        client
            .list("workspaces")
            .await?
            .into_iter()
            .find(|entry| entry["focused"] == true)
            .unwrap_or(Value::Null)
    } else {
        Value::Null
    };
    let mut moved = false;
    let result = async {
        if !follow {
            client
                .action("window-focus", json!({"window":window_id}))
                .await?;
        }
        ensure_focused(client, window_id).await?;
        if moving {
            let workspace = resolve(client, &json!({"id":destination})).await?;
            ensure_focused(client, window_id).await?;
            client
                .action("window-move-to-workspace", fields(&workspace))
                .await?;
            moved = client
                .list("windows")
                .await?
                .iter()
                .any(|entry| entry["id"] == window_id && entry["workspace"] == destination);
            if !moved {
                bail!("Window did not reach the destination workspace");
            }
        }
        if let Some(target) = target {
            reorder(client, window_id, target).await?;
        }
        Ok(())
    }
    .await;
    if !moved || !follow {
        let cleanup = client.with_cancellation(CancellationToken::new());
        let restored = restore(&cleanup, window_id, &previous, &previous_workspace).await;
        if result.is_ok() {
            restored?;
        }
    }
    result
}

pub async fn request(params: Value, cancellation: CancellationToken) -> Result<Value> {
    let _guard = tokio::select! {
        guard = ACTION_LOCK.lock() => guard,
        _ = cancellation.cancelled() => bail!("Workspace operation cancelled"),
    };
    let client = Client::from_environment(cancellation)?;
    let requested = &params["request"];
    match params["action"].as_str() {
        Some("move-window") => move_window(&client, requested).await?,
        Some("focus-workspace") => {
            let workspace = resolve(&client, requested).await?;
            client
                .action("workspace-switch", fields(&workspace))
                .await?;
        }
        Some("toggle-layout") => {
            let output = requested["output"].as_str().unwrap_or("");
            let workspace = client
                .list("workspaces")
                .await?
                .into_iter()
                .find(|entry| {
                    if output.is_empty() {
                        entry["focused"] == true
                    } else {
                        entry["output"] == output && entry["active"] == true
                    }
                })
                .context("No active workspace on the requested output")?;
            if workspace["focused"] != true {
                client
                    .action("workspace-switch", fields(&workspace))
                    .await?;
            }
            let current = client
                .list("workspaces")
                .await?
                .into_iter()
                .find(|entry| entry["focused"] == true);
            if current.as_ref().map(|entry| &entry["id"]) != Some(&workspace["id"]) {
                bail!("Workspace focus changed; layout toggle cancelled");
            }
            client.action("workspace-set-layout", json!({"layout":"toggle", "cycle":["scrolling", "dwindle", "master", "stacking"]})).await?;
        }
        _ => bail!("Unknown workspace action"),
    }
    Ok(json!({"ok":true}))
}

#[cfg(test)]
mod tests {
    use super::fields;
    use serde_json::json;

    #[test]
    fn positional_workspace_selector_keeps_numeric_index_and_output() {
        assert_eq!(
            fields(&json!({"id":"ws-7", "named":false, "name":"3", "index":3, "output":"DP-1"})),
            json!({"workspace":3, "output":"DP-1"})
        );
    }

    #[test]
    fn named_workspace_selector_omits_output() {
        assert_eq!(
            fields(&json!({"id":"ws-7", "named":true, "name":"chat", "index":3, "output":"DP-1"})),
            json!({"workspace":"chat"})
        );
    }

    #[test]
    fn numeric_workspace_name_remains_a_name() {
        assert_eq!(
            fields(&json!({"id":"ws-7", "named":true, "name":"3", "index":1, "output":"DP-1"})),
            json!({"workspace":"3"})
        );
    }
}
