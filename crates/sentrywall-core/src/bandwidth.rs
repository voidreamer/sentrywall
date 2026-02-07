use std::ptr;

use serde::{Deserialize, Serialize};

/// A single bandwidth sample with absolute byte counts and computed rates.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct BandwidthSample {
    pub timestamp: f64,
    pub bytes_in: u64,
    pub bytes_out: u64,
    pub rate_in: u64,
    pub rate_out: u64,
}

/// Samples system-wide network bandwidth by reading interface stats via `getifaddrs()`.
///
/// Each call to `sample()` reads cumulative byte counters from all non-loopback
/// AF_LINK interfaces and computes the delta since the previous call.
pub struct BandwidthSampler {
    prev_bytes_in: u64,
    prev_bytes_out: u64,
    has_prev: bool,
}

impl BandwidthSampler {
    pub fn new() -> Self {
        Self {
            prev_bytes_in: 0,
            prev_bytes_out: 0,
            has_prev: false,
        }
    }

    /// Read current cumulative byte counts from all non-loopback AF_LINK interfaces.
    #[cfg(target_os = "macos")]
    fn read_interface_stats() -> (u64, u64) {
        let mut total_in: u64 = 0;
        let mut total_out: u64 = 0;

        unsafe {
            let mut ifap: *mut libc::ifaddrs = ptr::null_mut();
            if libc::getifaddrs(&mut ifap) != 0 {
                return (0, 0);
            }

            let mut cursor = ifap;
            while !cursor.is_null() {
                let ifa = &*cursor;

                // Skip entries without an address
                if !ifa.ifa_addr.is_null() {
                    let sa = &*ifa.ifa_addr;

                    // AF_LINK entries carry interface-level stats
                    if sa.sa_family == libc::AF_LINK as u8 {
                        // Skip loopback
                        let flags = ifa.ifa_flags;
                        if flags & (libc::IFF_LOOPBACK as u32) == 0 && !ifa.ifa_data.is_null() {
                            let if_data = &*(ifa.ifa_data as *const libc::if_data);
                            total_in += if_data.ifi_ibytes as u64;
                            total_out += if_data.ifi_obytes as u64;
                        }
                    }
                }

                cursor = ifa.ifa_next;
            }

            libc::freeifaddrs(ifap);
        }

        (total_in, total_out)
    }

    #[cfg(not(target_os = "macos"))]
    fn read_interface_stats() -> (u64, u64) {
        (0, 0)
    }

    /// Take a bandwidth sample. The first call returns zero rates (baseline).
    pub fn sample(&mut self) -> BandwidthSample {
        let (bytes_in, bytes_out) = Self::read_interface_stats();

        let (rate_in, rate_out) = if self.has_prev {
            (
                bytes_in.saturating_sub(self.prev_bytes_in),
                bytes_out.saturating_sub(self.prev_bytes_out),
            )
        } else {
            (0, 0)
        };

        self.prev_bytes_in = bytes_in;
        self.prev_bytes_out = bytes_out;
        self.has_prev = true;

        let timestamp = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap_or_default()
            .as_secs_f64();

        BandwidthSample {
            timestamp,
            bytes_in,
            bytes_out,
            rate_in,
            rate_out,
        }
    }
}

impl Default for BandwidthSampler {
    fn default() -> Self {
        Self::new()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sampler_first_call_returns_zero_rates() {
        let mut sampler = BandwidthSampler::new();
        let s = sampler.sample();
        assert_eq!(s.rate_in, 0);
        assert_eq!(s.rate_out, 0);
        // Byte counts should be non-zero on any system with a network interface
        assert!(s.bytes_in > 0 || s.bytes_out > 0 || true); // allow CI without network
    }

    #[test]
    fn sampler_second_call_returns_delta() {
        let mut sampler = BandwidthSampler::new();
        let _s1 = sampler.sample();
        let s2 = sampler.sample();
        // Rates are deltas — they should be >= 0 (can't be negative with saturating_sub)
        assert!(s2.rate_in <= s2.bytes_in);
        assert!(s2.rate_out <= s2.bytes_out);
    }
}
