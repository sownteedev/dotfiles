use super::decode;
use crate::integrations::umbriel::{
    client::Client,
    config::{self as umbriel, CONFIG_LOCK},
};
use anyhow::{Context, Result, bail};
use serde::Deserialize;
use serde_json::{Map, Value, json};
use std::path::PathBuf;
use std::time::{Duration, Instant};
use tokio::sync::Mutex;
use tokio_util::sync::CancellationToken;

type OutputSettings = Map<String, Value>;

fn nullable_default<'de, ValueType, Deserializer>(
    deserializer: Deserializer,
) -> std::result::Result<ValueType, Deserializer::Error>
where
    ValueType: Deserialize<'de> + Default,
    Deserializer: serde::Deserializer<'de>,
{
    Ok(Option::<ValueType>::deserialize(deserializer)?.unwrap_or_default())
}

#[derive(Clone, Copy, Debug, Default, Deserialize)]
#[serde(untagged)]
enum AdaptiveSync {
    Supported(bool),
    Unsupported,
    #[default]
    #[serde(skip)]
    Unknown,
}

#[derive(Clone, Debug, Deserialize)]
pub struct Output {
    name: String,
    #[serde(default, deserialize_with = "nullable_default")]
    config_name: String,
    #[serde(default)]
    enabled: bool,
    #[serde(default)]
    focused: bool,
    #[serde(default)]
    adaptive_sync: AdaptiveSync,
    #[serde(default)]
    vrr_supported: Option<bool>,
    #[serde(default, deserialize_with = "nullable_default")]
    make: String,
    #[serde(default, deserialize_with = "nullable_default")]
    model: String,
    #[serde(default, deserialize_with = "nullable_default")]
    serial: String,
    #[serde(default, deserialize_with = "nullable_default")]
    scale: f64,
    #[serde(default, deserialize_with = "nullable_default")]
    transform: String,
    #[serde(default, deserialize_with = "nullable_default")]
    position: Position,
    #[serde(default, deserialize_with = "nullable_default")]
    logical_size: Size,
    #[serde(default, deserialize_with = "nullable_default")]
    modes: Vec<Mode>,
}
#[derive(Clone, Debug, Default, Deserialize)]
struct Position {
    x: i64,
    y: i64,
}
#[derive(Clone, Debug, Default, Deserialize)]
struct Size {
    width: i64,
    height: i64,
}
#[derive(Clone, Debug, Deserialize)]
struct Mode {
    width: i64,
    height: i64,
    refresh_mhz: i64,
    #[serde(default)]
    current: bool,
    #[serde(default)]
    preferred: bool,
}
impl Output {
    fn identity(&self) -> &str {
        if self.config_name.is_empty() {
            &self.name
        } else {
            &self.config_name
        }
    }
    fn selector<'a>(&'a self, settings: &'a OutputSettings) -> &'a str {
        for candidate in [self.identity(), self.name.as_str()] {
            if let Some(name) = settings
                .keys()
                .find(|name| name.eq_ignore_ascii_case(candidate))
            {
                return name;
            }
        }
        self.identity()
    }
    fn mode(&self) -> Option<&Mode> {
        self.modes
            .iter()
            .find(|mode| mode.current)
            .or_else(|| self.modes.iter().find(|mode| mode.preferred))
            .or_else(|| self.modes.first())
    }
    fn internal(&self) -> bool {
        ["eDP-", "LVDS-", "DSI-"]
            .iter()
            .any(|prefix| self.name.starts_with(prefix))
    }
    fn normalized(&self) -> Value {
        let current = self.modes.iter().position(|mode| mode.current);
        let (supported, enabled) = match self.adaptive_sync {
            AdaptiveSync::Supported(enabled) => (Some(true), enabled),
            AdaptiveSync::Unsupported => (Some(false), false),
            AdaptiveSync::Unknown => (None, false),
        };
        json!({"name": self.name, "config_name": self.identity(), "make":self.make, "model":self.model, "serial":self.serial,
            "enabled":self.enabled, "focused":self.focused, "current_mode":current.map(|index| index as i64).unwrap_or(-1),
            "vrr_supported":self.vrr_supported.or(supported), "vrr_enabled":enabled,
            "modes": self.modes.iter().map(|mode| json!({"width":mode.width,"height":mode.height,"refresh_rate":mode.refresh_mhz,"is_preferred":mode.preferred})).collect::<Vec<_>>(),
            "logical": if self.enabled { json!({"x":self.position.x,"y":self.position.y,"width":self.logical_size.width,"height":self.logical_size.height,"scale":self.scale,"transform":self.transform}) } else { Value::Null }})
    }
}

#[derive(Default, Deserialize)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
struct Params {
    #[serde(default)]
    config_path: Option<PathBuf>,
    #[serde(default)]
    mode: String,
    #[serde(default)]
    preferred_external: String,
    #[serde(default)]
    output: String,
    #[serde(default)]
    direction: String,
    #[serde(default)]
    updates: Vec<Update>,
    #[serde(default)]
    token: String,
}
#[derive(Clone, Debug, Deserialize)]
#[serde(deny_unknown_fields)]
struct Update {
    output: String,
    #[serde(default)]
    enabled: Option<bool>,
    #[serde(default)]
    mode: Option<String>,
    #[serde(default)]
    scale: Option<f64>,
    #[serde(default)]
    transform: Option<String>,
    #[serde(default)]
    position: Option<[i64; 2]>,
    #[serde(default)]
    focus_at_startup: Option<bool>,
    #[serde(default)]
    vrr: Option<String>,
}
struct Pending {
    token: String,
    id: u64,
    expires: Instant,
    outputs: Vec<String>,
}

impl Pending {
    fn remaining(&self) -> u64 {
        self.expires
            .saturating_duration_since(Instant::now())
            .as_secs_f64()
            .ceil() as u64
    }
}

static PENDING: Mutex<Option<Pending>> = Mutex::const_new(None);

pub(crate) async fn preview_active() -> bool {
    PENDING
        .lock()
        .await
        .as_ref()
        .is_some_and(|pending| pending.remaining() > 0)
}

pub async fn outputs(cancellation: CancellationToken) -> Result<Vec<Output>> {
    let bytes = umbriel::command(&["outputs", "--json"], cancellation).await?;
    serde_json::from_slice(&bytes).context("Decode Umbriel outputs")
}

fn check_output_path(params: &Params) -> Result<()> {
    if let Some(path) = &params.config_path {
        let expected = umbriel::config_dir()?.join("include/outputs.toml");
        if path.canonicalize()? != expected.canonicalize()? {
            bail!("Only the Umbriel outputs include is supported");
        }
    }
    Ok(())
}

fn ensure_output(settings: &mut OutputSettings, output: &Output) -> bool {
    if settings.contains_key(output.selector(settings)) {
        return false;
    }
    let mut table = json!({
        "enabled": output.enabled,
        "scale": if output.scale > 0.0 { output.scale } else { 1.0 },
        "transform": if output.transform.is_empty() { "normal" } else { &output.transform },
        "position": [output.position.x, output.position.y],
    });
    if let Some(mode) = output.mode() {
        table["mode"] = json!(format!(
            "{}x{}@{:.3}",
            mode.width,
            mode.height,
            mode.refresh_mhz as f64 / 1000.0
        ));
    }
    settings.insert(output.identity().into(), table);
    true
}

fn all_disabled(settings: &OutputSettings, outputs: &[Output]) -> bool {
    !outputs.is_empty()
        && outputs.iter().all(|output| {
            settings
                .get(output.selector(settings))
                .and_then(|table| table.get("enabled"))
                == Some(&Value::Bool(false))
        })
}

fn apply_updates(
    settings: &mut OutputSettings,
    updates: &[Update],
    outputs: &[Output],
) -> Result<()> {
    for update in updates {
        let output = outputs
            .iter()
            .find(|output| output.name == update.output || output.identity() == update.output)
            .context("Output is no longer connected")?;
        if let Some(scale) = update.scale {
            if !scale.is_finite() || !(0.25..=4.0).contains(&scale) {
                bail!("Scale must be between 0.25 and 4");
            }
        }
        if let Some(position) = update.position {
            if position
                .iter()
                .any(|value| !(-100000..=100000).contains(value))
            {
                bail!("Invalid output position");
            }
        }
        if let Some(transform) = &update.transform {
            if ![
                "normal",
                "90",
                "180",
                "270",
                "flipped",
                "flipped-90",
                "flipped-180",
                "flipped-270",
            ]
            .contains(&transform.as_str())
            {
                bail!("Invalid output transform");
            }
        }
        if let Some(vrr) = &update.vrr {
            if !["disabled", "always", "fullscreen"].contains(&vrr.as_str()) {
                bail!("VRR must be disabled, always or fullscreen");
            }
        }
        if let Some(mode) = &update.mode {
            if !output.modes.iter().any(|entry| {
                format!(
                    "{}x{}@{:.3}",
                    entry.width,
                    entry.height,
                    entry.refresh_mhz as f64 / 1000.0
                ) == *mode
            }) {
                bail!("Unsupported output mode");
            }
        }
        if update.focus_at_startup == Some(true) {
            for table in settings.values_mut() {
                if table["focus_at_startup"] == true {
                    table["focus_at_startup"] = json!(false);
                }
            }
        }
        let key = output.selector(settings).to_owned();
        let table = settings.entry(key).or_insert_with(|| json!({}));
        for (field, value) in [
            ("enabled", json!(update.enabled)),
            ("scale", json!(update.scale)),
            ("focus_at_startup", json!(update.focus_at_startup)),
            ("mode", json!(update.mode)),
            ("transform", json!(update.transform)),
            ("vrr", json!(update.vrr)),
            ("position", json!(update.position)),
        ] {
            if !value.is_null() {
                table[field] = value;
            }
        }
    }
    if all_disabled(settings, outputs) {
        bail!("At least one connected display must remain enabled");
    }
    Ok(())
}

fn options(settings: &OutputSettings, outputs: &[Output]) -> Value {
    let mut result = json!({});
    for (identity, item) in settings {
        let vrr = item["vrr"].as_str().unwrap_or("disabled");
        result[identity] = json!({"focus":item["focus_at_startup"] == true, "vrr":vrr != "disabled", "vrrMode":vrr});
    }
    for output in outputs {
        let key = output.selector(settings);
        if key != output.identity() {
            result[output.identity()] = result[key].clone();
        }
    }
    result
}

fn rotation_update(
    settings: &OutputSettings,
    direction: &str,
    requested_output: &str,
    outputs: &[Output],
) -> Result<Update> {
    if !["left", "right", "normal"].contains(&direction) {
        bail!("Rotation must be left, right, or normal");
    }
    let output = outputs
        .iter()
        .find(|output| {
            output.enabled
                && if requested_output.is_empty() {
                    output.focused
                } else {
                    output.name == requested_output || output.identity() == requested_output
                }
        })
        .context("No matching enabled display; specify a connected output if none is focused")?;
    let current = settings
        .get(output.selector(settings))
        .and_then(|output| output.get("transform"))
        .and_then(Value::as_str)
        .unwrap_or(if output.transform.is_empty() {
            "normal"
        } else {
            &output.transform
        });
    let order = if current.starts_with("flipped") {
        ["flipped", "flipped-90", "flipped-180", "flipped-270"]
    } else {
        ["normal", "90", "180", "270"]
    };
    let transform = if direction == "normal" {
        "normal"
    } else {
        let index = order
            .iter()
            .position(|value| *value == current)
            .context("Unsupported current transform; use normal to reset it")?;
        order[(index + if direction == "left" { 1 } else { 3 }) % order.len()]
    };
    serde_json::from_value(json!({"output":output.name,"transform":transform}))
        .context("Build rotation update")
}

fn mode_updates(mode: &str, preferred: &str, outputs: &[Output]) -> Result<Vec<Update>> {
    let preferred = outputs
        .iter()
        .find(|output| output.name == preferred || output.identity() == preferred);
    let target = match mode {
        "extend" if outputs.len() >= 2 => None,
        "internal" => Some(
            outputs
                .iter()
                .find(|output| output.internal())
                .context("No internal display is connected")?,
        ),
        "external" => Some(
            preferred
                .filter(|output| !output.internal())
                .or_else(|| outputs.iter().find(|output| !output.internal()))
                .context("No external display is connected")?,
        ),
        "primary" => Some(
            preferred
                .or_else(|| outputs.iter().find(|output| output.internal()))
                .or_else(|| outputs.first())
                .context("No display is connected")?,
        ),
        "secondary" => Some(
            preferred
                .or_else(|| outputs.get(1))
                .context("No secondary display is connected")?,
        ),
        _ => bail!("Unavailable display mode"),
    };
    outputs.iter().map(|output| serde_json::from_value(json!({"output":output.name,"enabled":target.map(|target| target.name == output.name).unwrap_or(true)})).context("Build mode update")).collect()
}

fn persist_outputs(settings: &mut OutputSettings, connected: &[Output]) {
    for output in connected {
        ensure_output(settings, output);
    }
    if all_disabled(settings, connected) {
        if let Some(output) = connected
            .iter()
            .find(|output| output.internal())
            .or_else(|| connected.first())
        {
            let key = output.selector(settings).to_owned();
            settings[&key]["enabled"] = json!(true);
        }
    }
}

fn changes(dump: &Value, settings: &OutputSettings) -> Result<Option<Value>> {
    let mut set = Map::new();
    let mut unset = Vec::new();
    for (name, table) in settings {
        let fields = table
            .as_object()
            .context("Invalid Umbriel output settings")?;
        for (field, value) in fields {
            if dump["effective"]["output"][name][field] == *value {
                continue;
            }
            let key = format!("output.{}.{}", toml_edit::Key::new(name), field);
            if dump["base"]["output"][name][field] == *value {
                unset.push(key);
            } else {
                set.insert(key, value.clone());
            }
        }
    }
    if set.is_empty() && unset.is_empty() {
        return Ok(None);
    }
    if dump["overrides_path"].as_str().is_none_or(str::is_empty) {
        bail!("Display changes require Umbriel with --overrides. Log out and sign in again.");
    }
    if !dump["runtime_overrides"]["output"].is_null() {
        bail!("Clear temporary Umbriel output overrides before changing displays");
    }
    Ok(Some(json!({"set": set, "unset": unset})))
}

async fn finish(token: &str, confirm: bool) -> Result<()> {
    let _guard = CONFIG_LOCK.lock().await;
    let mut state = PENDING.lock().await;
    let Some(pending) = state.as_ref() else {
        if confirm {
            bail!("Display confirmation has expired");
        }
        return Ok(());
    };
    if pending.token != token {
        if confirm {
            bail!("Invalid display confirmation token");
        }
        return Ok(());
    }
    let pending = state.take().unwrap();
    if pending.remaining() == 0 {
        if confirm {
            bail!("Display confirmation has expired");
        }
        return Ok(());
    }
    let client = Client::from_environment(CancellationToken::new())?;
    let command = if confirm {
        "output-confirm"
    } else {
        "output-revert"
    };
    match client.request(command, json!({"id": pending.id})).await {
        Err(error) if !confirm && error.to_string().contains("unknown output preview") => Ok(()),
        result => result.map(|_| ()),
    }
}

pub async fn request(
    method: &str,
    params: Value,
    cancellation: CancellationToken,
) -> Result<Value> {
    let params: Params = decode(params, "Umbriel display")?;
    if method == "display.umbriel.outputs" {
        return Ok(json!(
            outputs(cancellation)
                .await?
                .iter()
                .map(Output::normalized)
                .collect::<Vec<_>>()
        ));
    }
    if method == "display.umbriel.confirm" || method == "display.umbriel.revert" {
        finish(&params.token, method.ends_with(".confirm")).await?;
        return Ok(json!({"ok":true}));
    }
    let _guard = CONFIG_LOCK.lock().await;
    let mut state = PENDING.lock().await;
    if state
        .as_ref()
        .is_some_and(|pending| pending.remaining() == 0)
    {
        *state = None;
    }
    if method == "display.umbriel.pending" {
        return Ok(match state.as_ref() {
            Some(pending) => {
                json!({"token":pending.token,"secondsRemaining":pending.remaining(),"outputs":pending.outputs})
            }
            None => json!({"token":"","secondsRemaining":0,"outputs":[]}),
        });
    }
    check_output_path(&params)?;
    if state.is_some() && method != "display.umbriel.options" {
        if method == "display.umbriel.persist" {
            return Ok(json!({"ok":true,"changed":false,"deferred":true}));
        }
        bail!("Confirm or revert the pending display change first");
    }
    let client = Client::from_environment(cancellation)?;
    let dump = client.request("config-dump", json!({})).await?;
    let mut settings = match dump["effective"].get("output") {
        Some(Value::Object(settings)) => settings.clone(),
        None if dump["effective"].is_object() => Map::new(),
        _ => bail!("Invalid Umbriel output configuration"),
    };
    let outputs: Vec<Output> = serde_json::from_value(client.request("outputs", json!({})).await?)?;
    let mut confirmation = false;
    let mut response = json!({"ok":true,"changed":false,"confirmationToken":""});
    match method {
        "display.umbriel.options" => return Ok(options(&settings, &outputs)),
        "display.umbriel.rotate" => {
            let update = rotation_update(&settings, &params.direction, &params.output, &outputs)?;
            response["output"] = json!(update.output);
            response["transform"] = json!(update.transform);
            apply_updates(&mut settings, &[update], &outputs)?;
        }
        "display.umbriel.persist" => persist_outputs(&mut settings, &outputs),
        "display.umbriel.mode" => {
            let updates = mode_updates(&params.mode, &params.preferred_external, &outputs)?;
            apply_updates(&mut settings, &updates, &outputs)?;
            confirmation = true;
        }
        "display.umbriel.apply" => {
            apply_updates(&mut settings, &params.updates, &outputs)?;
            confirmation = params.updates.iter().any(|update| {
                update.mode.is_some()
                    || update.position.is_some()
                    || update.scale.is_some()
                    || update.transform.is_some()
                    || update.enabled.is_some()
            });
        }
        "display.umbriel.setVrr" => {
            let update = serde_json::from_value(json!({"output":params.output,"vrr":params.mode}))?;
            apply_updates(&mut settings, &[update], &outputs)?;
        }
        _ => return Ok(Value::Null),
    }
    let Some(batch) = changes(&dump, &settings)? else {
        return Ok(response);
    };
    if confirmation {
        let reply = client.request("output-preview", batch).await?;
        let id = reply["id"].as_u64().context("Missing Umbriel preview ID")?;
        let timeout = reply["timeout_ms"]
            .as_u64()
            .filter(|value| *value > 0)
            .context("Invalid Umbriel preview timeout")?;
        let pending = Pending {
            token: uuid::Uuid::new_v4().to_string(),
            id,
            expires: Instant::now()
                .checked_add(Duration::from_millis(timeout))
                .context("Preview timeout out of range")?,
            outputs: outputs.iter().map(|output| output.name.clone()).collect(),
        };
        response["confirmationToken"] = json!(pending.token);
        response["secondsRemaining"] = json!(pending.remaining());
        *state = Some(pending);
    } else {
        client.request("config-overrides", batch).await?;
    }
    response["changed"] = json!(true);
    Ok(response)
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn rotation_cycles_persisted_transform_even_when_live_state_is_stale() {
        let mut output = output();
        output.focused = true;
        output.transform = "normal".into();
        let mut document = Map::new();
        ensure_output(&mut document, &output);
        document[output.identity()]["hdr"] = json!("auto");
        for expected in ["90", "180", "270", "normal"] {
            let change = rotation_update(&document, "left", "", &[output.clone()]).unwrap();
            assert_eq!(change.transform.as_deref(), Some(expected));
            apply_updates(&mut document, &[change], &[output.clone()]).unwrap();
        }
        for expected in ["270", "180", "90", "normal"] {
            let change = rotation_update(&document, "right", "", &[output.clone()]).unwrap();
            assert_eq!(change.transform.as_deref(), Some(expected));
            apply_updates(&mut document, &[change], &[output.clone()]).unwrap();
        }
        assert_eq!(document[output.identity()]["hdr"].as_str(), Some("auto"));
    }

    #[test]
    fn rotation_targets_focus_or_explicit_connected_output() {
        let internal = output();
        let mut external = output();
        external.name = "DP-2".into();
        external.config_name = "External \"panel\"".into();
        external.focused = true;
        external.transform = "270".into();
        let outputs = [internal.clone(), external.clone()];
        let document = Map::new();
        let change = rotation_update(&document, "left", "", &outputs).unwrap();
        assert_eq!(change.output, external.name);
        assert_eq!(change.transform.as_deref(), Some("normal"));
        let change = rotation_update(&document, "normal", internal.identity(), &outputs).unwrap();
        assert_eq!(change.output, internal.name);
        assert_eq!(change.transform.as_deref(), Some("normal"));
        assert!(rotation_update(&document, "left", "missing", &outputs).is_err());
        assert!(rotation_update(&document, "left", "", &[internal]).is_err());
        assert!(rotation_update(&document, "invalid", "", &outputs).is_err());
        external.enabled = false;
        assert!(rotation_update(&document, "left", "DP-2", &[external]).is_err());
    }

    #[test]
    fn rotation_preserves_mirroring_and_normal_resets_it() {
        let mut output = output();
        output.focused = true;
        output.transform = "flipped".into();
        let mut document = Map::new();
        for expected in ["flipped-90", "flipped-180", "flipped-270", "flipped"] {
            let change = rotation_update(&document, "left", "", &[output.clone()]).unwrap();
            assert_eq!(change.transform.as_deref(), Some(expected));
            apply_updates(&mut document, &[change], &[output.clone()]).unwrap();
        }
        let change = rotation_update(&document, "normal", "", &[output]).unwrap();
        assert_eq!(change.transform.as_deref(), Some("normal"));
    }

    #[tokio::test]
    async fn pending_state_and_expired_revert_do_not_require_config_files() {
        let result = request(
            "display.umbriel.pending",
            json!({}),
            CancellationToken::new(),
        )
        .await
        .unwrap();
        assert_eq!(result["token"], "");
        assert!(finish("expired-token", false).await.is_ok());
        assert!(finish("expired-token", true).await.is_err());

        *PENDING.lock().await = Some(Pending {
            token: "test".into(),
            id: 42,
            expires: Instant::now(),
            outputs: Vec::new(),
        });
        assert!(finish("wrong", true).await.is_err());
        assert!(PENDING.lock().await.is_some());
        assert!(finish("test", true).await.is_err());
        assert!(PENDING.lock().await.is_none());
    }
    fn output() -> Output {
        serde_json::from_value(json!({"name":"eDP-1","config_name":"Monitor \"quoted\" \\ id","enabled":true,"scale":1.0,"modes":[{"width":1920,"height":1080,"refresh_mhz":60000,"current":true}]})).unwrap()
    }
    fn update(value: Value) -> Update {
        serde_json::from_value(value).unwrap()
    }
    #[test]
    fn disabled_outputs_with_null_metadata_are_safe_for_the_ui() {
        let output: Output = serde_json::from_value(json!({"name":"DP-2","enabled":false,"logical_size":null,"position":null,"serial":null,"scale":null,"modes":null})).unwrap();
        let normalized = output.normalized();
        assert_eq!(normalized["current_mode"], -1);
        assert!(normalized["logical"].is_null());
        assert!(normalized["vrr_supported"].is_null());
    }
    #[test]
    fn preview_only_sends_changed_fields_and_quotes_descriptors() {
        let mut panel = output();
        panel.config_name.push_str(".display");
        let name = panel.identity();
        let dump = json!({
            "overrides_path":"state.toml",
            "base":{"output":{name:{"hdr":"auto", "scale":1.0}}},
            "effective":{"output":{name:{"hdr":"auto", "scale":1.25}}}
        });
        let mut settings = dump["effective"]["output"].as_object().unwrap().clone();
        assert!(changes(&dump, &settings).unwrap().is_none());
        apply_updates(
            &mut settings,
            &[update(
                json!({"output":"eDP-1","scale":1.0,"position":[-1280,40]}),
            )],
            std::slice::from_ref(&panel),
        )
        .unwrap();
        let batch = changes(&dump, &settings).unwrap().unwrap();
        assert_eq!(batch["set"].as_object().unwrap().len(), 1);
        let path = batch["set"].as_object().unwrap().keys().next().unwrap();
        let parsed: toml_edit::DocumentMut = format!("{path} = [-1280, 40]").parse().unwrap();
        assert!(parsed["output"][name]["position"].is_array());
        assert_eq!(batch["set"][path], json!([-1280, 40]));
        assert_eq!(batch["unset"], json!([path.replace(".position", ".scale")]));
    }
    #[test]
    fn connector_rules_keep_their_key_and_reject_unsafe_writes() {
        let panel = output();
        let mut dump = json!({"effective":{"output":{"eDP-1":{"vrr":"fullscreen"}}}});
        let mut settings = dump["effective"]["output"].as_object().unwrap().clone();
        assert_eq!(
            options(&settings, std::slice::from_ref(&panel))[panel.identity()]["vrrMode"],
            "fullscreen"
        );
        apply_updates(
            &mut settings,
            &[update(json!({"output":panel.identity(),"scale":1.5}))],
            &[panel],
        )
        .unwrap();
        assert_eq!(settings.len(), 1);
        assert!(changes(&dump, &settings).is_err());
        dump["overrides_path"] = json!("state.toml");
        assert_eq!(
            changes(&dump, &settings).unwrap().unwrap()["set"],
            json!({"output.eDP-1.scale":1.5})
        );
        dump["runtime_overrides"] = json!({"output":{"eDP-1":{"scale":2.0}}});
        assert!(changes(&dump, &settings).is_err());
    }
    #[test]
    fn validates_output_updates_and_vrr() {
        for bad in [
            json!({"output":"missing","scale":1}),
            json!({"output":"eDP-1","scale":0}),
            json!({"output":"eDP-1","vrr":"on-demand"}),
            json!({"output":"eDP-1","enabled":false}),
            json!({"output":"eDP-1","mode":"9999x9999@60"}),
        ] {
            assert!(apply_updates(&mut Map::new(), &[update(bad)], &[output()]).is_err());
        }
        for mode in ["disabled", "always", "fullscreen"] {
            assert!(
                apply_updates(
                    &mut Map::new(),
                    &[update(json!({"output":"eDP-1","vrr":mode}))],
                    &[output()]
                )
                .is_ok()
            );
        }
    }
    #[test]
    fn hotplug_does_not_overwrite_existing_config() {
        let output: Output = serde_json::from_value(json!({
            "name": "HDMI-A-1", "enabled": true, "adaptive_sync": null,
            "modes": [{"width": 1920, "height": 1080, "refresh_mhz": 60000, "current": true}]
        }))
        .unwrap();
        assert_eq!(output.normalized()["vrr_supported"], false);
        assert_eq!(output.normalized()["vrr_enabled"], false);
        let mut document = Map::new();
        assert!(ensure_output(&mut document, &output));
        document[output.identity()]["hdr"] = json!("auto");
        document[output.identity()]["scale"] = json!(2.0);
        let before = document.clone();
        assert!(!ensure_output(&mut document, &output));
        assert_eq!(before, document);
        assert_eq!(output.normalized()["current_mode"], 0);
        assert_eq!(output.normalized()["modes"][0]["refresh_rate"], 60000);
    }
    #[test]
    fn persist_recovers_external_only_after_disconnect() {
        let mut laptop = output();
        laptop.enabled = false;
        let mut external = output();
        external.name = "HDMI-A-1".into();
        external.config_name = "Projector".into();
        let mut document = Map::new();
        persist_outputs(&mut document, &[laptop.clone(), external]);
        assert_eq!(
            document[laptop.identity()]["enabled"].as_bool(),
            Some(false)
        );
        persist_outputs(&mut document, std::slice::from_ref(&laptop));
        assert_eq!(document[laptop.identity()]["enabled"].as_bool(), Some(true));
        assert_eq!(document["Projector"]["enabled"].as_bool(), Some(true));
        let restored = document.clone();
        persist_outputs(&mut document, &[laptop]);
        assert_eq!(document, restored);
    }
    #[test]
    fn single_and_extend_select_connected_outputs() {
        let mut external = output();
        external.name = "DP-1".into();
        external.config_name = "External".into();
        let outputs = vec![output(), external];
        let single = mode_updates("external", "DP-1", &outputs).unwrap();
        assert_eq!(single[0].enabled, Some(false));
        assert_eq!(single[1].enabled, Some(true));
        assert!(
            mode_updates("extend", "", &outputs)
                .unwrap()
                .iter()
                .all(|update| update.enabled == Some(true))
        );
        assert!(mode_updates("extend", "", &outputs[..1]).is_err());
    }
}
