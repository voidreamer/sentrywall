use std::net::AddrParseError;

#[derive(Debug, thiserror::Error)]
pub enum SentrywallError {
    #[error("process enumeration failed: {0}")]
    ProcessEnum(String),

    #[error("socket info failed for pid {pid}: {reason}")]
    SocketInfo { pid: i32, reason: String },

    #[error("DNS lookup failed for {addr}: {reason}")]
    DnsLookup { addr: String, reason: String },

    #[error("address parse error: {0}")]
    AddrParse(#[from] AddrParseError),

    #[error("monitor channel closed")]
    ChannelClosed,

    #[error("io error: {0}")]
    Io(#[from] std::io::Error),
}

pub type Result<T> = std::result::Result<T, SentrywallError>;
