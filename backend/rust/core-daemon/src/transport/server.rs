use super::protocol::*;
use crate::runtime::config::Config;
use anyhow::{Context, Result};
use serde::Deserialize;
use serde::de::DeserializeOwned;
use serde_json::{Value, json};
use sownteeshell_core::features::application::ApplicationBackend;
use sownteeshell_core::features::capture::CaptureBackend;
use sownteeshell_core::features::clipboard::ClipboardBackend;
use sownteeshell_core::features::diagnostics::DiagnosticsBackend;
use sownteeshell_core::features::display::DisplayBackend;
use sownteeshell_core::features::greeter::GreeterBackend;
use sownteeshell_core::features::launcher::LauncherBackend;
use sownteeshell_core::features::settings::SettingsBackend;
use sownteeshell_core::features::system::{self, BatteryReader, ProcessMode, Sampler};
use sownteeshell_core::features::updates::UpdatesBackend;
use sownteeshell_core::features::wallpaper::WallpaperBackend;
use sownteeshell_core::features::weather::WeatherBackend;
use sownteeshell_core::features::wifi::WifiBackend;
use sownteeshell_core::features::{
    camera::CameraBackend, lyrics::LyricsBackend, workspace::WorkspaceBackend,
};
use sownteeshell_core::infrastructure::job::JobRegistry;
use sownteeshell_core::infrastructure::network::NetworkClient;
use std::time::{Duration, Instant};
use tokio::io::{BufReader, BufWriter};
use tokio::net::{UnixListener, UnixStream};
use tokio::sync::watch;
use tokio::task;
use tokio::time::{Interval, MissedTickBehavior, interval};
use tokio_util::sync::CancellationToken;

const STATS_INTERVAL: Duration = Duration::from_secs(1);
const BATTERY_INTERVAL: Duration = Duration::from_secs(5);
const UPDATES_INTERVAL: Duration = Duration::from_secs(2 * 60 * 60);

#[derive(Clone)]
pub struct IpcServer {
    camera: CameraBackend,
    lyrics: LyricsBackend,
    workspace: WorkspaceBackend,
    applications: ApplicationBackend,
    capture: CaptureBackend,
    clipboard: ClipboardBackend,
    config: Config,
    diagnostics: DiagnosticsBackend,
    display: DisplayBackend,
    greeter: GreeterBackend,
    jobs: JobRegistry,
    launcher: LauncherBackend,
    settings: SettingsBackend,
    started_at: Instant,
    updates: UpdatesBackend,
    wallpaper: WallpaperBackend,
    weather: WeatherBackend,
    wifi: WifiBackend,
}

impl IpcServer {
    pub fn new(config: Config) -> Result<Self> {
        let jobs = JobRegistry::default();
        let network = NetworkClient::default();
        Ok(Self {
            camera: CameraBackend::new(jobs.clone()),
            lyrics: LyricsBackend::new(jobs.clone(), network.clone()),
            workspace: WorkspaceBackend::new(jobs.clone()),
            applications: ApplicationBackend::new(jobs.clone()),
            capture: CaptureBackend::new(jobs.clone()),
            clipboard: ClipboardBackend::new(jobs.clone(), config.data_dir.clone()),
            diagnostics: DiagnosticsBackend::new(jobs.clone()),
            display: DisplayBackend::new(jobs.clone()),
            greeter: GreeterBackend::new(jobs.clone()),
            launcher: LauncherBackend::new(
                network.clone(),
                jobs.clone(),
                config.runtime_dir.clone(),
            ),
            settings: SettingsBackend::new(jobs.clone()),
            wallpaper: WallpaperBackend::new(network.clone(), jobs.clone()),
            weather: WeatherBackend::new(network, jobs.clone()),
            wifi: WifiBackend::new(jobs.clone()),
            config,
            jobs,
            started_at: Instant::now(),
            updates: UpdatesBackend::default(),
        })
    }

    pub async fn serve(
        self,
        listener: UnixListener,
        mut shutdown: watch::Receiver<bool>,
    ) -> Result<()> {
        loop {
            if *shutdown.borrow() {
                return Ok(());
            }

            tokio::select! {
                changed = shutdown.changed() => {
                    if changed.is_err() || *shutdown.borrow() {
                        return Ok(());
                    }
                }
                accepted = listener.accept() => {
                    let (stream, _) = accepted.context("accept core IPC client")?;
                    let server = self.clone();
                    tokio::spawn(async move {
                        if let Err(error) = server.handle_client(stream).await {
                            eprintln!("core IPC client failed: {error:#}");
                        }
                    });
                }
            }
        }
    }

    async fn handle_client(&self, stream: UnixStream) -> Result<()> {
        let (reader, writer) = stream.into_split();
        let mut reader = BufReader::new(reader);
        let mut writer = BufWriter::new(writer);
        let mut subscription = None;

        loop {
            let event = match subscription.as_mut() {
                None => ConnectionEvent::Input(read_bounded_line(&mut reader).await?),
                Some(Subscription::Stats { interval, .. }) => {
                    tokio::select! {
                        line = read_bounded_line(&mut reader) => ConnectionEvent::Input(line?),
                        _ = interval.tick() => ConnectionEvent::StatsTick,
                    }
                }
                Some(Subscription::Battery { interval, .. }) => {
                    tokio::select! {
                        line = read_bounded_line(&mut reader) => ConnectionEvent::Input(line?),
                        _ = interval.tick() => ConnectionEvent::BatteryTick,
                    }
                }
                Some(Subscription::Updates { interval }) => {
                    tokio::select! {
                        line = read_bounded_line(&mut reader) => ConnectionEvent::Input(line?),
                        _ = interval.tick() => ConnectionEvent::UpdatesTick,
                    }
                }
            };

            match event {
                ConnectionEvent::Input(BoundedLine::Line(line)) => {
                    if matches!(
                        self.handle_line(&line, &mut reader, &mut subscription, &mut writer)
                            .await?,
                        LineOutcome::Closed
                    ) {
                        return Ok(());
                    }
                }
                ConnectionEvent::Input(BoundedLine::TooLarge) => {
                    write_rpc_response(
                        &mut writer,
                        &RpcResponse::error(
                            Value::Null,
                            "request_too_large",
                            "request exceeds 1 MiB",
                        ),
                    )
                    .await?;
                }
                ConnectionEvent::Input(BoundedLine::InvalidUtf8) => {
                    write_rpc_response(
                        &mut writer,
                        &RpcResponse::error(
                            Value::Null,
                            "invalid_request",
                            "request must be valid UTF-8",
                        ),
                    )
                    .await?;
                }
                ConnectionEvent::Input(BoundedLine::Eof) => return Ok(()),
                ConnectionEvent::StatsTick => {
                    let Some(Subscription::Stats { sampler, .. }) = subscription.as_mut() else {
                        continue;
                    };
                    let data =
                        task::block_in_place(|| stats_value(sampler.sample(Instant::now())))?;
                    write_json(
                        &mut writer,
                        &EventEnvelope {
                            event: "stats.updated",
                            data,
                        },
                    )
                    .await?;
                }
                ConnectionEvent::BatteryTick => {
                    let Some(Subscription::Battery { reader, .. }) = subscription.as_ref() else {
                        continue;
                    };
                    let data = task::block_in_place(|| battery_value(reader))?;
                    write_json(
                        &mut writer,
                        &EventEnvelope {
                            event: "battery.updated",
                            data,
                        },
                    )
                    .await?;
                }
                ConnectionEvent::UpdatesTick => {
                    let data = self
                        .updates
                        .check(json!({}), CancellationToken::new())
                        .await;
                    write_json(
                        &mut writer,
                        &EventEnvelope {
                            event: "updates.updated",
                            data,
                        },
                    )
                    .await?;
                }
            }
        }
    }

    async fn handle_line(
        &self,
        line: &str,
        reader: &mut BufReader<tokio::net::unix::OwnedReadHalf>,
        subscription: &mut Option<Subscription>,
        writer: &mut BufWriter<tokio::net::unix::OwnedWriteHalf>,
    ) -> Result<LineOutcome> {
        let request = match serde_json::from_str::<RpcRequest>(line) {
            Ok(request) if !request.method.trim().is_empty() => request,
            Ok(request) => {
                write_rpc_response(
                    writer,
                    &RpcResponse::error(request.id, "invalid_request", "method is required"),
                )
                .await?;
                return Ok(LineOutcome::Continue);
            }
            Err(error) => {
                write_rpc_response(
                    writer,
                    &RpcResponse::error(
                        Value::Null,
                        "invalid_request",
                        format!("invalid JSON request: {error}"),
                    ),
                )
                .await?;
                return Ok(LineOutcome::Continue);
            }
        };

        let response = if request.cancel_on_disconnect {
            let job_id = request
                .params
                .get("_job_id")
                .and_then(Value::as_str)
                .map(str::to_string);
            let dispatch = self.dispatch(request, subscription);
            tokio::pin!(dispatch);
            tokio::select! {
                response = &mut dispatch => response,
                input = read_bounded_line(reader) => {
                    let _ = input?;
                    if let Some(job_id) = job_id {
                        self.jobs.cancel(&job_id);
                    }
                    return Ok(LineOutcome::Closed);
                }
            }
        } else {
            self.dispatch(request, subscription).await
        };
        write_rpc_response(writer, &response).await?;
        Ok(LineOutcome::Continue)
    }

    async fn dispatch(
        &self,
        request: RpcRequest,
        subscription: &mut Option<Subscription>,
    ) -> RpcResponse {
        let RpcRequest {
            id, method, params, ..
        } = request;
        let result = match method.as_str() {
            "ping" => Ok(json!({
                "pong": true,
                "version": env!("CARGO_PKG_VERSION"),
            })),
            "system.info" => Ok(json!({
                "pid": std::process::id(),
                "version": env!("CARGO_PKG_VERSION"),
                "socketPath": self.config.socket_path,
                "uptimeSeconds": self.started_at.elapsed().as_secs(),
                "capabilities": [
                    "stats",
                    "application-packages",
                    "battery",
                    "camera-controls",
                    "screenshot-qr",
                    "clipboard",
                    "diagnostics",
                    "display",
                    "greeter",
                    "launcher",
                    "lyrics",
                    "process-memory",
                    "process-terminate",
                    "settings",
                    "updates",
                    "wallpaper",
                    "weather",
                    "wifi-qr",
                    "workspace-actions",
                ],
            })),
            "job.cancel" | "wallpaper.cancel" => cancel_job(params, &self.jobs),
            "stats.snapshot" => stats_snapshot(params),
            "battery.snapshot" => task::block_in_place(|| battery_value(&BatteryReader::new())),
            "battery.control" => task::block_in_place(battery_control_value),
            "process.memory" => process_memory(params),
            "process.terminate" => process_terminate(params),
            "stats.subscribe" => subscribe_stats(params, subscription),
            "stats.setMode" => set_stats_mode(params, subscription),
            "stats.unsubscribe" => unsubscribe_stats(subscription),
            "battery.subscribe" => subscribe_battery(subscription),
            "battery.unsubscribe" => unsubscribe_battery(subscription),
            "updates.check" => {
                let mut params = params;
                let job_id = JobRegistry::take_job_id(&mut params);
                let job = self.jobs.begin(job_id.as_deref());
                Ok(self.updates.check(params, job.cancellation()).await)
            }
            "updates.subscribe" => subscribe_updates(subscription),
            "updates.unsubscribe" => unsubscribe_updates(subscription),
            _ if method.starts_with("application.") => {
                match self.applications.request(&method, params).await {
                    Ok(Some(result)) => Ok(result),
                    Ok(None) => Err(RpcError::method_not_found(format!(
                        "unknown method '{method}'"
                    ))),
                    Err(error) => Err(RpcError::backend(error)),
                }
            }
            _ if method.starts_with("clipboard.") => {
                match self.clipboard.request(&method, params).await {
                    Ok(Some(result)) => Ok(result),
                    Ok(None) => Err(RpcError::method_not_found(format!(
                        "unknown method '{method}'"
                    ))),
                    Err(error) => Err(RpcError::backend(error)),
                }
            }
            _ if method.starts_with("diagnostics.") => {
                match self.diagnostics.request(&method, params).await {
                    Ok(Some(result)) => Ok(result),
                    Ok(None) => Err(RpcError::method_not_found(format!(
                        "unknown method '{method}'"
                    ))),
                    Err(error) => Err(RpcError::backend(error)),
                }
            }
            _ if method.starts_with("display.") => {
                match self.display.request(&method, params).await {
                    Ok(Some(result)) => Ok(result),
                    Ok(None) => Err(RpcError::method_not_found(format!(
                        "unknown method '{method}'"
                    ))),
                    Err(error) => Err(RpcError::backend(error)),
                }
            }
            _ if method.starts_with("greeter.") => {
                match self.greeter.request(&method, params).await {
                    Ok(Some(result)) => Ok(result),
                    Ok(None) => Err(RpcError::method_not_found(format!(
                        "unknown method '{method}'"
                    ))),
                    Err(error) => Err(RpcError::backend(error)),
                }
            }
            _ if method.starts_with("launcher.") => {
                match self.launcher.request(&method, params).await {
                    Ok(Some(result)) => Ok(result),
                    Ok(None) => Err(RpcError::method_not_found(format!(
                        "unknown method '{method}'"
                    ))),
                    Err(error) => Err(RpcError::backend(error)),
                }
            }
            "camera.controls" => self.camera.request(params).await.map_err(RpcError::backend),
            "workspace.action" => self
                .workspace
                .request(params)
                .await
                .map_err(RpcError::backend),
            "lyrics.lookup" => self.lyrics.request(params).await.map_err(RpcError::backend),
            _ if method.starts_with("settings.") => {
                match self.settings.request(&method, params).await {
                    Ok(Some(result)) => Ok(result),
                    Ok(None) => Err(RpcError::method_not_found(format!(
                        "unknown method '{method}'"
                    ))),
                    Err(error) => Err(RpcError::backend(error)),
                }
            }
            _ if method.starts_with("weather.") => {
                match self.weather.request(&method, params).await {
                    Ok(Some(result)) => Ok(result),
                    Ok(None) => Err(RpcError::method_not_found(format!(
                        "unknown method '{method}'"
                    ))),
                    Err(error) => Err(RpcError::backend(error)),
                }
            }
            _ if method.starts_with("capture.") => {
                match self.capture.request(&method, params).await {
                    Ok(Some(result)) => Ok(result),
                    Ok(None) => Err(RpcError::method_not_found(format!(
                        "unknown method '{method}'"
                    ))),
                    Err(error) => Err(RpcError::backend(error)),
                }
            }
            _ if method.starts_with("wifi.") => match self.wifi.request(&method, params).await {
                Ok(Some(result)) => Ok(result),
                Ok(None) => Err(RpcError::method_not_found(format!(
                    "unknown method '{method}'"
                ))),
                Err(error) => Err(RpcError::backend(error)),
            },
            _ => match self.wallpaper.request(&method, params).await {
                Ok(Some(result)) => Ok(result),
                Ok(None) => Err(RpcError::method_not_found(format!(
                    "unknown method '{method}'"
                ))),
                Err(error) => Err(RpcError::backend(error)),
            },
        };

        match result {
            Ok(result) => RpcResponse::success(id, result),
            Err(error) => RpcResponse::error(id, error.code, error.message),
        }
    }
}

enum ConnectionEvent {
    Input(BoundedLine),
    StatsTick,
    BatteryTick,
    UpdatesTick,
}

enum LineOutcome {
    Continue,
    Closed,
}

enum Subscription {
    Stats {
        sampler: Box<Sampler>,
        interval: Interval,
    },
    Battery {
        reader: Box<BatteryReader>,
        interval: Interval,
    },
    Updates {
        interval: Interval,
    },
}

fn cancel_job(params: Value, jobs: &JobRegistry) -> RpcResult<Value> {
    let params: CancelJobParams = decode_params(params)?;
    Ok(json!({
        "ok": true,
        "cancelled": jobs.cancel(&params.job_id),
        "jobId": params.job_id,
    }))
}

fn stats_snapshot(params: Value) -> RpcResult<Value> {
    let mode = stats_mode(params)?;
    task::block_in_place(|| {
        let mut sampler = Sampler::new();
        sampler.set_mode(mode);
        stats_value(sampler.sample(Instant::now()))
    })
}

fn subscribe_stats(params: Value, subscription: &mut Option<Subscription>) -> RpcResult<Value> {
    ensure_no_subscription(subscription)?;
    let mode = stats_mode(params)?;
    let mut sampler = task::block_in_place(Sampler::new);
    sampler.set_mode(mode);
    let mut sample_interval = interval(STATS_INTERVAL);
    sample_interval.set_missed_tick_behavior(MissedTickBehavior::Skip);
    *subscription = Some(Subscription::Stats {
        sampler: Box::new(sampler),
        interval: sample_interval,
    });
    Ok(json!({
        "subscription": "stats",
        "active": true,
        "mode": mode.as_str(),
        "intervalMs": STATS_INTERVAL.as_millis(),
    }))
}

fn set_stats_mode(params: Value, subscription: &mut Option<Subscription>) -> RpcResult<Value> {
    let mode = stats_mode(params)?;
    let Some(Subscription::Stats { sampler, .. }) = subscription.as_mut() else {
        return Err(RpcError::invalid_state(
            "stats.setMode requires an active stats subscription",
        ));
    };
    sampler.set_mode(mode);
    Ok(json!({"mode": mode.as_str()}))
}

fn unsubscribe_stats(subscription: &mut Option<Subscription>) -> RpcResult<Value> {
    if !matches!(subscription, Some(Subscription::Stats { .. })) {
        return Err(RpcError::invalid_state(
            "no active stats subscription on this connection",
        ));
    }
    *subscription = None;
    Ok(json!({"subscription": "stats", "active": false}))
}

fn subscribe_battery(subscription: &mut Option<Subscription>) -> RpcResult<Value> {
    ensure_no_subscription(subscription)?;
    let mut sample_interval = interval(BATTERY_INTERVAL);
    sample_interval.set_missed_tick_behavior(MissedTickBehavior::Skip);
    *subscription = Some(Subscription::Battery {
        reader: Box::new(task::block_in_place(BatteryReader::new)),
        interval: sample_interval,
    });
    Ok(json!({
        "subscription": "battery",
        "active": true,
        "intervalMs": BATTERY_INTERVAL.as_millis(),
    }))
}

fn unsubscribe_battery(subscription: &mut Option<Subscription>) -> RpcResult<Value> {
    if !matches!(subscription, Some(Subscription::Battery { .. })) {
        return Err(RpcError::invalid_state(
            "no active battery subscription on this connection",
        ));
    }
    *subscription = None;
    Ok(json!({"subscription": "battery", "active": false}))
}

fn subscribe_updates(subscription: &mut Option<Subscription>) -> RpcResult<Value> {
    ensure_no_subscription(subscription)?;
    let mut update_interval = interval(UPDATES_INTERVAL);
    update_interval.set_missed_tick_behavior(MissedTickBehavior::Skip);
    *subscription = Some(Subscription::Updates {
        interval: update_interval,
    });
    Ok(json!({
        "subscription": "updates",
        "active": true,
        "intervalMs": UPDATES_INTERVAL.as_millis(),
    }))
}

fn unsubscribe_updates(subscription: &mut Option<Subscription>) -> RpcResult<Value> {
    if !matches!(subscription, Some(Subscription::Updates { .. })) {
        return Err(RpcError::invalid_state(
            "no active updates subscription on this connection",
        ));
    }
    *subscription = None;
    Ok(json!({"subscription": "updates", "active": false}))
}

fn ensure_no_subscription(subscription: &Option<Subscription>) -> RpcResult<()> {
    if subscription.is_some() {
        return Err(RpcError::invalid_state(
            "this connection already has an active subscription",
        ));
    }
    Ok(())
}

fn stats_mode(params: Value) -> RpcResult<ProcessMode> {
    let params: StatsParams = decode_params(params)?;
    match params.mode {
        Some(mode) => ProcessMode::parse(&mode)
            .ok_or_else(|| RpcError::invalid_params("mode must be one of: none, cpu, ram, gpu")),
        None => Ok(ProcessMode::None),
    }
}

fn stats_value(payload: sownteeshell_core::features::system::StatsPayload) -> RpcResult<Value> {
    serde_json::from_str(&system::encode_stats(&payload)).map_err(RpcError::backend)
}

fn battery_value(reader: &BatteryReader) -> RpcResult<Value> {
    serde_json::from_str(&reader.encode()).map_err(RpcError::backend)
}

fn battery_control_value() -> RpcResult<Value> {
    serde_json::from_str(&system::battery_control_json()).map_err(RpcError::backend)
}

fn process_memory(params: Value) -> RpcResult<Value> {
    let params: ProcessParams = decode_params(params)?;
    task::block_in_place(|| {
        let details = system::process_memory_details(params.pid).map_err(RpcError::backend)?;
        serde_json::from_str(&system::process_memory_details_json(&details))
            .map_err(RpcError::backend)
    })
}

fn process_terminate(params: Value) -> RpcResult<Value> {
    let params: ProcessParams = decode_params(params)?;
    task::block_in_place(|| {
        system::terminate_process_tree(params.pid).map_err(RpcError::backend)?;
        Ok(json!({"pid": params.pid, "terminated": true}))
    })
}

fn decode_params<T: DeserializeOwned>(params: Value) -> RpcResult<T> {
    serde_json::from_value(params)
        .map_err(|error| RpcError::invalid_params(format!("invalid method parameters: {error}")))
}

#[derive(Default, Deserialize)]
#[serde(rename_all = "camelCase")]
struct StatsParams {
    mode: Option<String>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct ProcessParams {
    pid: u32,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct CancelJobParams {
    job_id: String,
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::transport::{bind_socket, send_request};
    use std::fs;
    use uuid::Uuid;

    #[test]
    fn parses_default_and_explicit_stats_modes() {
        assert_eq!(
            stats_mode(json!({})).expect("default mode"),
            ProcessMode::None
        );
        assert_eq!(
            stats_mode(json!({"mode": "ram"})).expect("RAM mode"),
            ProcessMode::Ram
        );
        assert!(stats_mode(json!({"mode": "disk"})).is_err());
    }

    #[tokio::test]
    async fn serves_ping_over_a_private_unix_socket() {
        let root = std::env::temp_dir().join(format!("core-ipc-test-{}", Uuid::new_v4()));
        fs::create_dir_all(&root).expect("create test directory");
        let socket_path = root.join("core.sock");
        let config = Config {
            data_dir: root.join("data"),
            runtime_dir: root.clone(),
            socket_path: socket_path.clone(),
        };
        let (listener, _guard) = bind_socket(&socket_path).await.expect("bind test socket");
        let (shutdown_tx, shutdown_rx) = watch::channel(false);
        let server = IpcServer::new(config).expect("create IPC server");
        let server_task = tokio::spawn(server.serve(listener, shutdown_rx));

        let response = send_request(&socket_path, "ping".to_string(), json!({}))
            .await
            .expect("ping daemon");
        assert_eq!(response["pong"], true);

        shutdown_tx.send(true).expect("request shutdown");
        server_task
            .await
            .expect("server task")
            .expect("clean server shutdown");
        fs::remove_dir_all(root).ok();
    }

    #[tokio::test]
    async fn cancels_wallpaper_job_when_client_disconnects() {
        let root = std::env::temp_dir().join(format!("core-cancel-test-{}", Uuid::new_v4()));
        fs::create_dir_all(&root).expect("create test directory");
        let socket_path = root.join("core.sock");
        let config = Config {
            data_dir: root.join("data"),
            runtime_dir: root.clone(),
            socket_path: socket_path.clone(),
        };
        let (listener, _guard) = bind_socket(&socket_path).await.expect("bind test socket");
        let (shutdown_tx, shutdown_rx) = watch::channel(false);
        let server = IpcServer::new(config).expect("create IPC server");
        let server_task = tokio::spawn(server.serve(listener, shutdown_rx));

        let job_id = Uuid::new_v4().to_string();
        let mut stream = UnixStream::connect(&socket_path)
            .await
            .expect("connect cancellable client");
        write_json(
            &mut stream,
            &RpcRequest {
                cancel_on_disconnect: true,
                id: json!("wallpaper-probe"),
                method: "wallpaper.engine.frameProbe".to_string(),
                params: json!({
                    "_job_id": job_id,
                    "path": root.join("missing-frame.png"),
                    "timeout": 5.0,
                }),
            },
        )
        .await
        .expect("send cancellable request");
        drop(stream);
        tokio::time::sleep(Duration::from_millis(100)).await;

        let response = send_request(
            &socket_path,
            "wallpaper.cancel".to_string(),
            json!({"jobId": job_id}),
        )
        .await
        .expect("query cancelled job");
        assert_eq!(response["cancelled"], false);

        shutdown_tx.send(true).expect("request shutdown");
        server_task
            .await
            .expect("server task")
            .expect("clean server shutdown");
        fs::remove_dir_all(root).ok();
    }
}
