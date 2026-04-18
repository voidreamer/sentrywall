use std::net::IpAddr;
use std::sync::Arc;

use tokio::sync::RwLock;
use tracing::trace;

use crate::cache::BoundedCache;

/// Maximum number of cached reverse-DNS entries. Long-running sessions with
/// many unique remote IPs would otherwise grow this cache without bound.
const CACHE_MAX_ENTRIES: usize = 10_000;

/// Async reverse DNS resolver with a bounded in-memory cache (FIFO eviction).
pub struct DnsResolver {
    cache: Arc<RwLock<BoundedCache<IpAddr, Option<String>>>>,
}

impl Default for DnsResolver {
    fn default() -> Self {
        Self::new()
    }
}

impl DnsResolver {
    pub fn new() -> Self {
        Self {
            cache: Arc::new(RwLock::new(BoundedCache::new(CACHE_MAX_ENTRIES))),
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
                return result;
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
        cache.get(addr).flatten()
    }
}
