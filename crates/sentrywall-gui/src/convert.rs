use sentrywall_core::connection::{Connection, Protocol};
use sentrywall_rules::{ConnectionInfo, ConnectionProtocol};

pub fn to_connection_info(conn: &Connection) -> ConnectionInfo {
    ConnectionInfo {
        process_name: conn.process.name.clone(),
        exe_path: conn
            .process
            .exe_path
            .as_ref()
            .map(|p| p.to_string_lossy().into_owned()),
        remote_ip: conn.id.remote_addr.ip(),
        remote_port: conn.id.remote_addr.port(),
        remote_hostname: conn.hostname.clone(),
        protocol: match conn.id.protocol {
            Protocol::Tcp => ConnectionProtocol::Tcp,
            Protocol::Udp => ConnectionProtocol::Udp,
        },
        country_code: conn.geo.as_ref().map(|g| g.country_code.clone()),
    }
}
