use std::net::IpAddr;

use serde::{Deserialize, Serialize};

use crate::rule::{HostMatcher, PortMatcher, ProcessMatcher, ProtocolFilter, Rule};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum ConnectionProtocol {
    Tcp,
    Udp,
}

#[derive(Debug, Clone)]
pub struct ConnectionInfo {
    pub process_name: String,
    pub exe_path: Option<String>,
    pub remote_ip: IpAddr,
    pub remote_port: u16,
    pub remote_hostname: Option<String>,
    pub protocol: ConnectionProtocol,
    /// ISO 3166-1 alpha-2 country code resolved via GeoIP (e.g. "US", "CN")
    pub country_code: Option<String>,
}

impl Rule {
    pub fn matches(&self, conn: &ConnectionInfo) -> bool {
        if !self.enabled {
            return false;
        }

        // Skip expired temporary rules
        if self.is_expired() {
            return false;
        }

        if !match_protocol(&self.protocol, conn.protocol) {
            return false;
        }

        if !match_process(&self.process, &conn.process_name, conn.exe_path.as_deref()) {
            return false;
        }

        if !match_host(
            &self.remote_host,
            conn.remote_ip,
            conn.remote_hostname.as_deref(),
            conn.country_code.as_deref(),
        ) {
            return false;
        }

        if !match_port(&self.remote_port, conn.remote_port) {
            return false;
        }

        true
    }
}

fn match_protocol(filter: &ProtocolFilter, proto: ConnectionProtocol) -> bool {
    match filter {
        ProtocolFilter::Any => true,
        ProtocolFilter::Tcp => proto == ConnectionProtocol::Tcp,
        ProtocolFilter::Udp => proto == ConnectionProtocol::Udp,
    }
}

fn match_process(matcher: &ProcessMatcher, name: &str, exe_path: Option<&str>) -> bool {
    match matcher {
        ProcessMatcher::Any => true,
        ProcessMatcher::Name(pattern) => glob_match::glob_match(pattern, name),
        ProcessMatcher::Path(pattern) => {
            exe_path.is_some_and(|p| glob_match::glob_match(pattern, p))
        }
    }
}

fn match_host(
    matcher: &HostMatcher,
    ip: IpAddr,
    hostname: Option<&str>,
    country_code: Option<&str>,
) -> bool {
    match matcher {
        HostMatcher::Any => true,
        HostMatcher::Hostname(pattern) => {
            hostname.is_some_and(|h| glob_match::glob_match(pattern, h))
        }
        HostMatcher::Ip(addr) => ip == *addr,
        HostMatcher::Cidr(net) => net.contains(&ip),
        HostMatcher::Country(code) => {
            country_code.is_some_and(|cc| cc.eq_ignore_ascii_case(code))
        }
    }
}

fn match_port(matcher: &PortMatcher, port: u16) -> bool {
    match matcher {
        PortMatcher::Any => true,
        PortMatcher::Exact(p) => port == *p,
        PortMatcher::Range(start, end) => port >= *start && port <= *end,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::rule::{Rule, RuleAction};
    use std::net::{IpAddr, Ipv4Addr};

    fn test_conn() -> ConnectionInfo {
        ConnectionInfo {
            process_name: "mDNSResponder".into(),
            exe_path: Some("/usr/sbin/mDNSResponder".into()),
            remote_ip: IpAddr::V4(Ipv4Addr::new(192, 168, 1, 100)),
            remote_port: 443,
            remote_hostname: Some("example.com".into()),
            protocol: ConnectionProtocol::Tcp,
            country_code: Some("US".into()),
        }
    }

    #[test]
    fn any_rule_matches_everything() {
        let rule = Rule::new("allow all".into(), RuleAction::Allow);
        assert!(rule.matches(&test_conn()));
    }

    #[test]
    fn disabled_rule_never_matches() {
        let mut rule = Rule::new("disabled".into(), RuleAction::Deny);
        rule.enabled = false;
        assert!(!rule.matches(&test_conn()));
    }

    #[test]
    fn process_name_glob() {
        let mut rule = Rule::new("match mdns".into(), RuleAction::Deny);
        rule.process = ProcessMatcher::Name("mDNS*".into());
        assert!(rule.matches(&test_conn()));

        rule.process = ProcessMatcher::Name("Safari*".into());
        assert!(!rule.matches(&test_conn()));
    }

    #[test]
    fn process_path_glob() {
        let mut rule = Rule::new("match path".into(), RuleAction::Deny);
        rule.process = ProcessMatcher::Path("/usr/sbin/*".into());
        assert!(rule.matches(&test_conn()));

        rule.process = ProcessMatcher::Path("/Applications/*".into());
        assert!(!rule.matches(&test_conn()));
    }

    #[test]
    fn hostname_glob() {
        let mut rule = Rule::new("match hostname".into(), RuleAction::Deny);
        rule.remote_host = HostMatcher::Hostname("*.com".into());
        assert!(rule.matches(&test_conn()));

        rule.remote_host = HostMatcher::Hostname("*.org".into());
        assert!(!rule.matches(&test_conn()));
    }

    #[test]
    fn ip_exact_match() {
        let mut rule = Rule::new("match ip".into(), RuleAction::Deny);
        rule.remote_host = HostMatcher::Ip(IpAddr::V4(Ipv4Addr::new(192, 168, 1, 100)));
        assert!(rule.matches(&test_conn()));

        rule.remote_host = HostMatcher::Ip(IpAddr::V4(Ipv4Addr::new(10, 0, 0, 1)));
        assert!(!rule.matches(&test_conn()));
    }

    #[test]
    fn cidr_match() {
        let mut rule = Rule::new("match cidr".into(), RuleAction::Deny);
        rule.remote_host = HostMatcher::Cidr("192.168.1.0/24".parse().unwrap());
        assert!(rule.matches(&test_conn()));

        rule.remote_host = HostMatcher::Cidr("10.0.0.0/8".parse().unwrap());
        assert!(!rule.matches(&test_conn()));
    }

    #[test]
    fn port_exact() {
        let mut rule = Rule::new("match port".into(), RuleAction::Deny);
        rule.remote_port = PortMatcher::Exact(443);
        assert!(rule.matches(&test_conn()));

        rule.remote_port = PortMatcher::Exact(80);
        assert!(!rule.matches(&test_conn()));
    }

    #[test]
    fn port_range() {
        let mut rule = Rule::new("match port range".into(), RuleAction::Deny);
        rule.remote_port = PortMatcher::Range(400, 500);
        assert!(rule.matches(&test_conn()));

        rule.remote_port = PortMatcher::Range(80, 100);
        assert!(!rule.matches(&test_conn()));
    }

    #[test]
    fn protocol_filter() {
        let mut rule = Rule::new("tcp only".into(), RuleAction::Deny);
        rule.protocol = ProtocolFilter::Tcp;
        assert!(rule.matches(&test_conn()));

        rule.protocol = ProtocolFilter::Udp;
        assert!(!rule.matches(&test_conn()));
    }

    #[test]
    fn multi_field_rule() {
        let mut rule = Rule::new("specific rule".into(), RuleAction::Deny);
        rule.process = ProcessMatcher::Name("mDNS*".into());
        rule.remote_host = HostMatcher::Cidr("192.168.0.0/16".parse().unwrap());
        rule.remote_port = PortMatcher::Range(1, 1024);
        rule.protocol = ProtocolFilter::Tcp;
        assert!(rule.matches(&test_conn()));

        // Change protocol to UDP — should no longer match
        rule.protocol = ProtocolFilter::Udp;
        assert!(!rule.matches(&test_conn()));
    }

    #[test]
    fn country_match() {
        let mut rule = Rule::new("block country".into(), RuleAction::Deny);
        rule.remote_host = HostMatcher::Country("US".into());
        assert!(rule.matches(&test_conn()));

        rule.remote_host = HostMatcher::Country("CN".into());
        assert!(!rule.matches(&test_conn()));
    }

    #[test]
    fn country_match_case_insensitive() {
        let mut rule = Rule::new("block country lowercase".into(), RuleAction::Deny);
        rule.remote_host = HostMatcher::Country("us".into());
        assert!(rule.matches(&test_conn()));
    }

    #[test]
    fn country_match_without_country_code() {
        let mut conn = test_conn();
        conn.country_code = None;

        let mut rule = Rule::new("country rule".into(), RuleAction::Deny);
        rule.remote_host = HostMatcher::Country("US".into());
        assert!(!rule.matches(&conn));
    }

    #[test]
    fn hostname_match_without_hostname() {
        let mut conn = test_conn();
        conn.remote_hostname = None;

        let mut rule = Rule::new("hostname rule".into(), RuleAction::Deny);
        rule.remote_host = HostMatcher::Hostname("*.com".into());
        // No hostname on connection → no match
        assert!(!rule.matches(&conn));
    }

    #[test]
    fn path_match_without_exe_path() {
        let mut conn = test_conn();
        conn.exe_path = None;

        let mut rule = Rule::new("path rule".into(), RuleAction::Deny);
        rule.process = ProcessMatcher::Path("/usr/*".into());
        // No exe_path on connection → no match
        assert!(!rule.matches(&conn));
    }
}
