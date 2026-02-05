use std::net::SocketAddr;

use crate::connection::{ConnectionState, Protocol};
use crate::error::Result;

#[cfg(target_os = "macos")]
pub mod macos;

/// A raw connection as reported by the OS, before enrichment with process names.
#[derive(Debug, Clone)]
pub struct RawConnection {
    pub pid: i32,
    pub protocol: Protocol,
    pub local_addr: SocketAddr,
    pub remote_addr: SocketAddr,
    pub state: ConnectionState,
}

/// Trait for platform-specific connection scanning.
pub trait ConnectionScanner: Send + Sync {
    fn scan(&self) -> Result<Vec<RawConnection>>;
}

/// Create the default scanner for the current platform.
pub fn default_scanner() -> Box<dyn ConnectionScanner> {
    #[cfg(target_os = "macos")]
    {
        Box::new(macos::MacOSConnectionScanner::new())
    }
    #[cfg(not(target_os = "macos"))]
    {
        panic!("sentrywall only supports macOS")
    }
}
