use std::collections::HashMap;
use std::path::PathBuf;
use std::time::Duration;

use chrono::Local;
use sysinfo::System;
use tokio::sync::mpsc;
use tracing::{debug, error};

use crate::connection::{Connection, ConnectionId};
use crate::diff::ConnectionDiffer;
use crate::event::ConnectionEvent;
use crate::geoip::GeoIpResolver;
use crate::platform::{ConnectionScanner, RawConnection};
use crate::process::ProcessInfo;
use crate::resolver::DnsResolver;

/// Monitors network connections by polling at a fixed interval and sending events.
pub struct ConnectionMonitor {
    scanner: Box<dyn ConnectionScanner>,
    interval: Duration,
}

impl ConnectionMonitor {
    pub fn new(scanner: Box<dyn ConnectionScanner>, interval: Duration) -> Self {
        Self { scanner, interval }
    }

    /// Run the monitor loop. Sends events on the provided channel.
    /// Also sends a `Snapshot` message as a Vec<Connection> on the snapshot channel each tick.
    pub async fn run(
        self,
        event_tx: mpsc::Sender<ConnectionEvent>,
        snapshot_tx: mpsc::Sender<Vec<Connection>>,
    ) {
        let mut differ = ConnectionDiffer::new();
        let resolver = DnsResolver::new();
        let geoip = GeoIpResolver::new();
        if geoip.is_none() {
            debug!("GeoIP database not found — geo enrichment disabled");
        }
        let mut sys = System::new();
        let mut interval = tokio::time::interval(self.interval);

        loop {
            interval.tick().await;

            // Refresh process info
            sys.refresh_processes(sysinfo::ProcessesToUpdate::All, true);

            // Scan connections
            let raw_connections = match self.scanner.scan() {
                Ok(conns) => conns,
                Err(e) => {
                    error!("scan failed: {}", e);
                    continue;
                }
            };

            // Enrich with process names
            let connections = enrich_connections(raw_connections, &sys, &resolver).await;

            // Diff and emit events
            let events = differ.diff(connections.clone());
            for event in events {
                // Trigger DNS + GeoIP lookups for new connections
                if let ConnectionEvent::Opened { connection, .. } = &event {
                    let remote_ip = connection.id.remote_addr.ip();
                    resolver.lookup(remote_ip).await;
                    if let Some(geoip) = &geoip {
                        geoip.lookup(remote_ip).await;
                    }
                }

                if event_tx.send(event).await.is_err() {
                    debug!("event channel closed, stopping monitor");
                    return;
                }
            }

            // Enrich connections with cached DNS hostnames and GeoIP data
            let mut enriched = connections;
            for conn in &mut enriched {
                let remote_ip = conn.id.remote_addr.ip();
                if conn.hostname.is_none() {
                    conn.hostname = resolver.get_cached(&remote_ip).await;
                }
                if conn.geo.is_none() {
                    if let Some(geoip) = &geoip {
                        conn.geo = geoip.get_cached(&remote_ip).await;
                    }
                }
            }

            // Send snapshot
            if snapshot_tx.send(enriched).await.is_err() {
                debug!("snapshot channel closed, stopping monitor");
                return;
            }
        }
    }
}

async fn enrich_connections(
    raw: Vec<RawConnection>,
    sys: &System,
    _resolver: &DnsResolver,
) -> Vec<Connection> {
    // Build a PID -> ProcessInfo lookup from sysinfo
    let mut process_cache: HashMap<i32, ProcessInfo> = HashMap::new();

    raw.into_iter()
        .map(|raw_conn| {
            let process = process_cache
                .entry(raw_conn.pid)
                .or_insert_with(|| {
                    let pid = sysinfo::Pid::from_u32(raw_conn.pid as u32);
                    sys.process(pid)
                        .map(|p| ProcessInfo {
                            pid: raw_conn.pid,
                            name: p.name().to_string_lossy().to_string(),
                            exe_path: p.exe().map(PathBuf::from),
                        })
                        .unwrap_or_else(|| ProcessInfo::unknown(raw_conn.pid))
                })
                .clone();

            Connection {
                id: ConnectionId {
                    protocol: raw_conn.protocol,
                    local_addr: raw_conn.local_addr,
                    remote_addr: raw_conn.remote_addr,
                },
                state: raw_conn.state,
                process,
                first_seen: Local::now(),
                hostname: None,
                geo: None,
            }
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::connection::*;

    struct MockScanner {
        snapshots: std::sync::Mutex<Vec<Vec<RawConnection>>>,
    }

    impl ConnectionScanner for MockScanner {
        fn scan(&self) -> crate::error::Result<Vec<RawConnection>> {
            let mut snapshots = self.snapshots.lock().unwrap();
            if snapshots.is_empty() {
                Ok(vec![])
            } else {
                Ok(snapshots.remove(0))
            }
        }
    }

    fn raw_conn(pid: i32, local: &str, remote: &str, state: ConnectionState) -> RawConnection {
        RawConnection {
            pid,
            protocol: Protocol::Tcp,
            local_addr: local.parse().unwrap(),
            remote_addr: remote.parse().unwrap(),
            state,
        }
    }

    #[tokio::test]
    async fn monitor_emits_events() {
        let scanner = MockScanner {
            snapshots: std::sync::Mutex::new(vec![
                // Tick 1: one connection
                vec![raw_conn(
                    100,
                    "10.0.0.1:5000",
                    "10.0.0.2:80",
                    ConnectionState::Established,
                )],
                // Tick 2: connection closes
                vec![],
                // Tick 3: empty (stops naturally)
                vec![],
            ]),
        };

        let (event_tx, mut event_rx) = mpsc::channel(100);
        let (snapshot_tx, mut _snapshot_rx) = mpsc::channel(100);

        let monitor = ConnectionMonitor::new(Box::new(scanner), Duration::from_millis(50));

        let handle = tokio::spawn(async move {
            monitor.run(event_tx, snapshot_tx).await;
        });

        // Collect events for a short time
        let mut events = Vec::new();
        let timeout = tokio::time::sleep(Duration::from_millis(250));
        tokio::pin!(timeout);

        loop {
            tokio::select! {
                Some(event) = event_rx.recv() => events.push(event),
                _ = &mut timeout => break,
            }
        }

        handle.abort();

        // Should have at least an Opened event
        assert!(
            events
                .iter()
                .any(|e| matches!(e, ConnectionEvent::Opened { .. })),
            "expected Opened event, got {:?}",
            events
        );
    }
}
