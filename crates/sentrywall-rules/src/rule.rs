use std::net::IpAddr;

use chrono::{DateTime, Utc};
use ipnet::IpNet;
use serde::{Deserialize, Serialize};
use uuid::Uuid;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum RuleAction {
    Allow,
    Deny,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum ProtocolFilter {
    Any,
    Tcp,
    Udp,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub enum ProcessMatcher {
    Any,
    Name(String),
    Path(String),
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub enum HostMatcher {
    Any,
    Hostname(String),
    Ip(IpAddr),
    Cidr(IpNet),
    /// Match by ISO 3166-1 alpha-2 country code (e.g. "CN", "RU", "US")
    Country(String),
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub enum PortMatcher {
    Any,
    Exact(u16),
    Range(u16, u16),
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Rule {
    pub id: Uuid,
    pub name: String,
    pub enabled: bool,
    pub action: RuleAction,
    pub process: ProcessMatcher,
    pub remote_host: HostMatcher,
    pub remote_port: PortMatcher,
    pub protocol: ProtocolFilter,
    pub created_at: DateTime<Utc>,
    pub notes: Option<String>,
    /// Optional expiry time — rule auto-disables after this timestamp
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub expires_at: Option<DateTime<Utc>>,
}

impl Rule {
    pub fn new(name: String, action: RuleAction) -> Self {
        Self {
            id: Uuid::new_v4(),
            name,
            enabled: true,
            action,
            process: ProcessMatcher::Any,
            remote_host: HostMatcher::Any,
            remote_port: PortMatcher::Any,
            protocol: ProtocolFilter::Any,
            created_at: Utc::now(),
            notes: None,
            expires_at: None,
        }
    }

    /// Check if this rule has expired
    pub fn is_expired(&self) -> bool {
        self.expires_at
            .map(|exp| Utc::now() > exp)
            .unwrap_or(false)
    }
}
