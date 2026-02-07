use std::collections::HashMap;
use std::net::IpAddr;
use std::sync::Arc;

use tokio::sync::RwLock;
use tracing::trace;

/// Async reverse DNS resolver with an in-memory cache.
pub struct DnsResolver {
    cache: Arc<RwLock<HashMap<IpAddr, Option<String>>>>,
}

impl Default for DnsResolver {
    fn default() -> Self {
        Self::new()
    }
}

impl DnsResolver {
    pub fn new() -> Self {
        Self {
            cache: Arc::new(RwLock::new(HashMap::new())),
        }
    }

    /// Look up the hostname for an IP address. Returns immediately from cache if available,
    /// otherwise spawns a background task and returns None.
    pub async fn lookup(&self, addr: IpAddr) -> Option<String> {
        // Skip localhost — no point resolving it
        if addr.is_loopback() {
            return Some("localhost".to_string());
        }

        // Check cache first
        {
            let cache = self.cache.read().await;
            if let Some(result) = cache.get(&addr) {
                return result.clone();
            }
        }

        // Spawn background lookup
        let cache = self.cache.clone();
        tokio::spawn(async move {
            let result = tokio::task::spawn_blocking(move || dns_lookup::lookup_addr(&addr).ok())
                .await
                .ok()
                .flatten();

            trace!("resolved {} -> {:?}", addr, result);
            let mut cache = cache.write().await;
            cache.insert(addr, result);
        });

        None
    }

    /// Get a cached hostname, if available. Does not trigger a lookup.
    pub async fn get_cached(&self, addr: &IpAddr) -> Option<String> {
        let cache = self.cache.read().await;
        cache.get(addr).and_then(|v| v.clone())
    }
}
