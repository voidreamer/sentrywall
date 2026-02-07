use std::fmt;
use std::net::SocketAddr;

use chrono::{DateTime, Local};
use serde::{Deserialize, Serialize};

use crate::geoip::GeoLocation;
use crate::process::ProcessInfo;

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
pub enum Protocol {
    Tcp,
    Udp,
}

impl fmt::Display for Protocol {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Protocol::Tcp => write!(f, "TCP"),
            Protocol::Udp => write!(f, "UDP"),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
pub enum ConnectionState {
    Listen,
    SynSent,
    SynReceived,
    Established,
    FinWait1,
    FinWait2,
    CloseWait,
    Closing,
    LastAck,
    TimeWait,
    Closed,
    Unknown,
}

impl ConnectionState {
    pub fn is_closing(&self) -> bool {
        matches!(
            self,
            ConnectionState::FinWait1
                | ConnectionState::FinWait2
                | ConnectionState::CloseWait
                | ConnectionState::Closing
                | ConnectionState::LastAck
                | ConnectionState::TimeWait
                | ConnectionState::Closed
        )
    }
}

impl fmt::Display for ConnectionState {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            ConnectionState::Listen => write!(f, "LISTEN"),
            ConnectionState::SynSent => write!(f, "SYN_SENT"),
            ConnectionState::SynReceived => write!(f, "SYN_RCVD"),
            ConnectionState::Established => write!(f, "ESTABLISHED"),
            ConnectionState::FinWait1 => write!(f, "FIN_WAIT1"),
            ConnectionState::FinWait2 => write!(f, "FIN_WAIT2"),
            ConnectionState::CloseWait => write!(f, "CLOSE_WAIT"),
            ConnectionState::Closing => write!(f, "CLOSING"),
            ConnectionState::LastAck => write!(f, "LAST_ACK"),
            ConnectionState::TimeWait => write!(f, "TIME_WAIT"),
            ConnectionState::Closed => write!(f, "CLOSED"),
            ConnectionState::Unknown => write!(f, "UNKNOWN"),
        }
    }
}

/// Unique identifier for a connection (5-tuple).
#[derive(Debug, Clone, PartialEq, Eq, Hash, Serialize, Deserialize)]
pub struct ConnectionId {
    pub protocol: Protocol,
    pub local_addr: SocketAddr,
    pub remote_addr: SocketAddr,
}

impl fmt::Display for ConnectionId {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(
            f,
            "{} {} -> {}",
            self.protocol, self.local_addr, self.remote_addr
        )
    }
}

/// A single network connection with associated process and metadata.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Connection {
    pub id: ConnectionId,
    pub state: ConnectionState,
    pub process: ProcessInfo,
    pub first_seen: DateTime<Local>,
    pub hostname: Option<String>,
    pub geo: Option<GeoLocation>,
}

impl Connection {
    pub fn is_localhost(&self) -> bool {
        self.id.local_addr.ip().is_loopback() && self.id.remote_addr.ip().is_loopback()
    }
}
