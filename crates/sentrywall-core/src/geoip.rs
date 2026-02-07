use std::collections::HashMap;
use std::net::IpAddr;
use std::path::PathBuf;
use std::sync::Arc;

use serde::{Deserialize, Serialize};
use tokio::sync::RwLock;
use tracing::{debug, trace};

/// Geographic location associated with an IP address.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct GeoLocation {
    pub country: String,
    pub country_code: String,
    pub city: Option<String>,
    pub latitude: f64,
    pub longitude: f64,
}

/// Maximum number of entries in the GeoIP cache before eviction.
const CACHE_MAX_ENTRIES: usize = 10_000;

/// GeoIP resolver backed by a MaxMind GeoLite2-City database.
///
/// Lookups are local (no network), so they're done synchronously.
/// Results are cached to avoid re-reading the mmdb on every tick.
/// The cache is bounded to prevent unbounded memory growth.
pub struct GeoIpResolver {
    reader: Arc<maxminddb::Reader<Vec<u8>>>,
    cache: Arc<RwLock<HashMap<IpAddr, Option<GeoLocation>>>>,
}

impl GeoIpResolver {
    /// Try to open a GeoLite2-City database from known paths.
    /// Returns `None` if no database file is found.
    pub fn new() -> Option<Self> {
        let mut paths = vec![
            // Dev: project root data directory
            PathBuf::from("data/GeoLite2-City.mmdb"),
        ];

        // Next to the running binary
        if let Ok(exe) = std::env::current_exe() {
            if let Some(dir) = exe.parent() {
                paths.push(dir.join("GeoLite2-City.mmdb"));
                // macOS .app bundle: Contents/MacOS/../Resources/
                paths.push(dir.join("../Resources/GeoLite2-City.mmdb"));
            }
        }

        // System data directory
        #[cfg(target_os = "macos")]
        {
            if let Some(home) = std::env::var_os("HOME") {
                let mut p = PathBuf::from(home);
                p.push("Library/Application Support/Sentrywall/GeoLite2-City.mmdb");
                paths.push(p);
            }
        }

        let path = paths.iter().find(|p| p.exists())?;
        debug!("opening GeoIP database: {}", path.display());

        let reader = maxminddb::Reader::open_readfile(path).ok()?;
        Some(Self {
            reader: Arc::new(reader),
            cache: Arc::new(RwLock::new(HashMap::new())),
        })
    }

    /// Look up geo data for an IP. Returns cached result if available,
    /// otherwise performs a synchronous lookup and caches it.
    pub async fn lookup(&self, addr: IpAddr) -> Option<GeoLocation> {
        // Skip non-routable addresses
        if Self::is_private(&addr) {
            return None;
        }

        // Check cache
        {
            let cache = self.cache.read().await;
            if let Some(result) = cache.get(&addr) {
                return result.clone();
            }
        }

        // Synchronous lookup (local file, fast)
        let result = self.do_lookup(addr);
        trace!(
            "geoip {} -> {:?}",
            addr,
            result.as_ref().map(|g| &g.country)
        );

        let mut cache = self.cache.write().await;
        // Evict entire cache when it exceeds the bound to prevent unbounded growth.
        // This is simpler than LRU and acceptable because lookups are cheap (local file).
        if cache.len() >= CACHE_MAX_ENTRIES {
            cache.clear();
        }
        cache.insert(addr, result.clone());
        result
    }

    /// Get cached geo data without triggering a lookup.
    pub async fn get_cached(&self, addr: &IpAddr) -> Option<GeoLocation> {
        let cache = self.cache.read().await;
        cache.get(addr).and_then(|v| v.clone())
    }

    fn do_lookup(&self, addr: IpAddr) -> Option<GeoLocation> {
        let city: maxminddb::geoip2::City = self.reader.lookup(addr).ok()?;

        let country_rec = city.country.as_ref()?;
        let country_code = country_rec.iso_code.as_ref()?.to_string();
        let country = country_rec
            .names
            .as_ref()
            .and_then(|n| n.get("en"))
            .map(|s| s.to_string())
            .unwrap_or_else(|| country_code.clone());

        let city_name = city
            .city
            .as_ref()
            .and_then(|c| c.names.as_ref())
            .and_then(|n| n.get("en"))
            .map(|s| s.to_string());

        let location = city.location.as_ref()?;
        let latitude = location.latitude?;
        let longitude = location.longitude?;

        Some(GeoLocation {
            country,
            country_code,
            city: city_name,
            latitude,
            longitude,
        })
    }

    /// Returns true for loopback, private (RFC1918), link-local, and multicast IPs.
    fn is_private(addr: &IpAddr) -> bool {
        match addr {
            IpAddr::V4(ip) => {
                ip.is_loopback()
                    || ip.is_private()
                    || ip.is_link_local()
                    || ip.is_multicast()
                    || ip.is_broadcast()
                    || ip.is_unspecified()
            }
            IpAddr::V6(ip) => ip.is_loopback() || ip.is_multicast() || ip.is_unspecified(),
        }
    }
}
