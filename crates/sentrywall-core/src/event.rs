use chrono::{DateTime, Local};
use serde::{Deserialize, Serialize};

use crate::connection::{Connection, ConnectionId, ConnectionState};
use crate::process::ProcessInfo;

#[derive(Debug, Clone, Serialize, Deserialize)]
pub enum ConnectionEvent {
    Opened {
        connection: Connection,
        timestamp: DateTime<Local>,
    },
    Closed {
        id: ConnectionId,
        process: ProcessInfo,
        timestamp: DateTime<Local>,
    },
    StateChanged {
        id: ConnectionId,
        process: ProcessInfo,
        old_state: ConnectionState,
        new_state: ConnectionState,
        timestamp: DateTime<Local>,
    },
}

impl ConnectionEvent {
    pub fn timestamp(&self) -> &DateTime<Local> {
        match self {
            ConnectionEvent::Opened { timestamp, .. } => timestamp,
            ConnectionEvent::Closed { timestamp, .. } => timestamp,
            ConnectionEvent::StateChanged { timestamp, .. } => timestamp,
        }
    }

    pub fn process(&self) -> &ProcessInfo {
        match self {
            ConnectionEvent::Opened { connection, .. } => &connection.process,
            ConnectionEvent::Closed { process, .. } => process,
            ConnectionEvent::StateChanged { process, .. } => process,
        }
    }
}
