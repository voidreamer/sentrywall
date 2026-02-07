use std::collections::HashMap;

use chrono::Local;

use crate::connection::{Connection, ConnectionId};
use crate::event::ConnectionEvent;

/// Compares successive connection snapshots and emits events for changes.
pub struct ConnectionDiffer {
    previous: HashMap<ConnectionId, Connection>,
}

impl Default for ConnectionDiffer {
    fn default() -> Self {
        Self::new()
    }
}

impl ConnectionDiffer {
    pub fn new() -> Self {
        Self {
            previous: HashMap::new(),
        }
    }

    /// Diff the new snapshot against the previous one. Returns events for all changes.
    pub fn diff(&mut self, current: Vec<Connection>) -> Vec<ConnectionEvent> {
        let mut events = Vec::new();
        let now = Local::now();

        let mut current_map: HashMap<ConnectionId, Connection> = HashMap::new();
        for conn in current {
            current_map.insert(conn.id.clone(), conn);
        }

        // Check for new or changed connections
        for (id, conn) in &current_map {
            match self.previous.get(id) {
                None => {
                    // New connection
                    events.push(ConnectionEvent::Opened {
                        connection: conn.clone(),
                        timestamp: now,
                    });
                }
                Some(prev) => {
                    // Check for state change
                    if prev.state != conn.state {
                        events.push(ConnectionEvent::StateChanged {
                            id: id.clone(),
                            process: conn.process.clone(),
                            old_state: prev.state,
                            new_state: conn.state,
                            timestamp: now,
                        });
                    }
                }
            }
        }

        // Check for closed connections
        for (id, conn) in &self.previous {
            if !current_map.contains_key(id) {
                events.push(ConnectionEvent::Closed {
                    id: id.clone(),
                    process: conn.process.clone(),
                    timestamp: now,
                });
            }
        }

        self.previous = current_map;
        events
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::connection::*;
    use crate::process::ProcessInfo;
    use std::net::SocketAddr;

    fn make_connection(
        pid: i32,
        name: &str,
        local: &str,
        remote: &str,
        state: ConnectionState,
    ) -> Connection {
        let local_addr: SocketAddr = local.parse().unwrap();
        let remote_addr: SocketAddr = remote.parse().unwrap();
        Connection {
            id: ConnectionId {
                protocol: Protocol::Tcp,
                local_addr,
                remote_addr,
            },
            state,
            process: ProcessInfo {
                pid,
                name: name.to_string(),
                exe_path: None,
            },
            first_seen: Local::now(),
            hostname: None,
            geo: None,
        }
    }

    #[test]
    fn detects_new_connection() {
        let mut differ = ConnectionDiffer::new();
        let conn = make_connection(
            100,
            "firefox",
            "192.168.1.5:54321",
            "142.250.80.4:443",
            ConnectionState::Established,
        );

        let events = differ.diff(vec![conn.clone()]);
        assert_eq!(events.len(), 1);
        assert!(matches!(&events[0], ConnectionEvent::Opened { .. }));
    }

    #[test]
    fn detects_closed_connection() {
        let mut differ = ConnectionDiffer::new();
        let conn = make_connection(
            100,
            "firefox",
            "192.168.1.5:54321",
            "142.250.80.4:443",
            ConnectionState::Established,
        );

        // First scan: connection appears
        let _ = differ.diff(vec![conn]);

        // Second scan: connection gone
        let events = differ.diff(vec![]);
        assert_eq!(events.len(), 1);
        assert!(matches!(&events[0], ConnectionEvent::Closed { .. }));
    }

    #[test]
    fn detects_state_change() {
        let mut differ = ConnectionDiffer::new();
        let conn1 = make_connection(
            100,
            "firefox",
            "192.168.1.5:54321",
            "142.250.80.4:443",
            ConnectionState::Established,
        );
        let conn2 = make_connection(
            100,
            "firefox",
            "192.168.1.5:54321",
            "142.250.80.4:443",
            ConnectionState::CloseWait,
        );

        let _ = differ.diff(vec![conn1]);
        let events = differ.diff(vec![conn2]);
        assert_eq!(events.len(), 1);
        match &events[0] {
            ConnectionEvent::StateChanged {
                old_state,
                new_state,
                ..
            } => {
                assert_eq!(*old_state, ConnectionState::Established);
                assert_eq!(*new_state, ConnectionState::CloseWait);
            }
            _ => panic!("expected StateChanged event"),
        }
    }

    #[test]
    fn stable_connection_no_events() {
        let mut differ = ConnectionDiffer::new();
        let conn = make_connection(
            100,
            "firefox",
            "192.168.1.5:54321",
            "142.250.80.4:443",
            ConnectionState::Established,
        );

        let _ = differ.diff(vec![conn.clone()]);
        let events = differ.diff(vec![conn]);
        assert!(events.is_empty());
    }

    #[test]
    fn multiple_independent_connections() {
        let mut differ = ConnectionDiffer::new();
        let conn_a = make_connection(
            100,
            "firefox",
            "192.168.1.5:54321",
            "142.250.80.4:443",
            ConnectionState::Established,
        );
        let conn_b = make_connection(
            200,
            "curl",
            "192.168.1.5:54322",
            "93.184.216.34:80",
            ConnectionState::Established,
        );

        // Both appear
        let events = differ.diff(vec![conn_a.clone(), conn_b.clone()]);
        assert_eq!(events.len(), 2);

        // conn_a closes, conn_b stays
        let events = differ.diff(vec![conn_b]);
        assert_eq!(events.len(), 1);
        assert!(matches!(&events[0], ConnectionEvent::Closed { .. }));
    }
}
