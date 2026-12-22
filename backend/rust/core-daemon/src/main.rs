mod cli;
mod runtime;
mod transport;

use std::process::ExitCode;

#[tokio::main(flavor = "multi_thread", worker_threads = 4)]
async fn main() -> ExitCode {
    match cli::run().await {
        Ok(()) => ExitCode::SUCCESS,
        Err(error) => {
            eprintln!("SownteeShell Core: {error:#}");
            ExitCode::FAILURE
        }
    }
}
