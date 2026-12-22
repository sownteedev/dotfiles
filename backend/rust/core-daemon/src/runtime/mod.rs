pub(crate) mod config;

use crate::transport::{self, IpcServer};
use anyhow::{Context, Result};
use config::Config;
use tokio::sync::watch;

pub(crate) async fn serve() -> Result<()> {
    let config = Config::load()?;
    let (listener, _socket_guard) = transport::bind_socket(&config.socket_path).await?;
    let (shutdown_tx, shutdown_rx) = watch::channel(false);
    let server = IpcServer::new(config.clone())?;
    let server_future = server.serve(listener, shutdown_rx);
    tokio::pin!(server_future);

    eprintln!(
        "SownteeShell Core daemon listening at {}",
        config.socket_path.display()
    );
    let result = tokio::select! {
        result = &mut server_future => result,
        result = shutdown_signal() => {
            result?;
            let _ = shutdown_tx.send(true);
            server_future.await
        }
    };
    let _ = shutdown_tx.send(true);
    result
}

pub(crate) async fn shutdown_signal() -> Result<()> {
    let mut terminate = tokio::signal::unix::signal(tokio::signal::unix::SignalKind::terminate())
        .context("install SIGTERM handler")?;
    tokio::select! {
        result = tokio::signal::ctrl_c() => result.context("install Ctrl-C handler"),
        _ = terminate.recv() => Ok(()),
    }
}
