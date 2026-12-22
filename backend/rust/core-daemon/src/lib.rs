//! Shared backend implementation used by the SownteeShell core daemon.

#![recursion_limit = "512"]

pub mod features;
#[cfg(feature = "daemon")]
pub mod infrastructure;
#[cfg(feature = "daemon")]
pub mod integrations;
