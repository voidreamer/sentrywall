use thiserror::Error;
use uuid::Uuid;

#[derive(Debug, Error)]
pub enum RulesError {
    #[error("rule not found: {0}")]
    NotFound(Uuid),

    #[error("I/O error: {0}")]
    Io(#[from] std::io::Error),

    #[error("JSON error: {0}")]
    Json(#[from] serde_json::Error),

    #[error("invalid CIDR notation: {0}")]
    InvalidCidr(String),

    #[error("invalid port range: {start}–{end}")]
    InvalidPortRange { start: u16, end: u16 },
}

pub type Result<T> = std::result::Result<T, RulesError>;
