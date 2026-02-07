use std::net::{IpAddr, Ipv4Addr, Ipv6Addr, SocketAddr};

use libproc::libproc::bsd_info::BSDInfo;
use libproc::libproc::file_info::{pidfdinfo, ListFDs, ProcFDType};
use libproc::libproc::net_info::{InSockInfo, SocketFDInfo, SocketInfoKind};
use libproc::libproc::proc_pid::{listpidinfo, pidinfo};
use libproc::processes::{pids_by_type, ProcFilter};
use tracing::trace;

use crate::connection::{ConnectionState, Protocol};
use crate::error::Result;
use crate::platform::{ConnectionScanner, RawConnection};

pub struct MacOSConnectionScanner;

impl Default for MacOSConnectionScanner {
    fn default() -> Self {
        Self::new()
    }
}

impl MacOSConnectionScanner {
    pub fn new() -> Self {
        Self
    }
}

impl ConnectionScanner for MacOSConnectionScanner {
    fn scan(&self) -> Result<Vec<RawConnection>> {
        let pids = pids_by_type(ProcFilter::All)
            .map_err(|e| crate::error::SentrywallError::ProcessEnum(e.to_string()))?;

        let mut connections = Vec::new();

        for pid in pids {
            let pid = pid as i32;

            // Skip kernel (pid 0) and launchd (pid 1)
            if pid <= 1 {
                continue;
            }

            let num_fds = match pidinfo::<BSDInfo>(pid, 0) {
                Ok(info) => info.pbi_nfiles as usize,
                Err(_) => continue,
            };

            let fds = match listpidinfo::<ListFDs>(pid, num_fds) {
                Ok(fds) => fds,
                Err(_) => continue, // process may have exited
            };

            for fd in fds {
                // Only interested in socket FDs
                if !matches!(fd.proc_fdtype.into(), ProcFDType::Socket) {
                    continue;
                }

                let socket_info = match pidfdinfo::<SocketFDInfo>(pid, fd.proc_fd) {
                    Ok(info) => info,
                    Err(_) => continue,
                };

                match socket_info.psi.soi_kind.into() {
                    SocketInfoKind::Tcp => {
                        if let Some(conn) = parse_tcp_connection(pid, &socket_info) {
                            connections.push(conn);
                        }
                    }
                    SocketInfoKind::In => {
                        // UDP socket — In kind with IPPROTO_UDP
                        if socket_info.psi.soi_protocol == libc::IPPROTO_UDP {
                            if let Some(conn) = parse_udp_connection(pid, &socket_info) {
                                connections.push(conn);
                            }
                        }
                    }
                    _ => {}
                }
            }
        }

        trace!("scanned {} connections", connections.len());
        Ok(connections)
    }
}

fn parse_tcp_connection(pid: i32, info: &SocketFDInfo) -> Option<RawConnection> {
    let tcp_info = unsafe { info.psi.soi_proto.pri_tcp };
    let in_info = tcp_info.tcpsi_ini;

    let local_addr = socket_addr_from_in_info(&in_info, true)?;
    let remote_addr = socket_addr_from_in_info(&in_info, false)?;

    let state = tcp_state_from_raw(tcp_info.tcpsi_state as u32);

    Some(RawConnection {
        pid,
        protocol: Protocol::Tcp,
        local_addr,
        remote_addr,
        state,
    })
}

fn parse_udp_connection(pid: i32, info: &SocketFDInfo) -> Option<RawConnection> {
    let in_info = unsafe { info.psi.soi_proto.pri_in };

    let local_addr = socket_addr_from_in_info(&in_info, true)?;
    let remote_addr = socket_addr_from_in_info(&in_info, false)?;

    Some(RawConnection {
        pid,
        protocol: Protocol::Udp,
        local_addr,
        remote_addr,
        state: ConnectionState::Established, // UDP is stateless
    })
}

fn socket_addr_from_in_info(in_info: &InSockInfo, local: bool) -> Option<SocketAddr> {
    let (addr, port) = if local {
        (&in_info.insi_laddr, in_info.insi_lport)
    } else {
        (&in_info.insi_faddr, in_info.insi_fport)
    };

    // insi_vflag: 1 = IPv4, 2 = IPv6
    let vflag = in_info.insi_vflag;

    let ip = if vflag & 0x2 != 0 {
        // IPv6 — use ina_6 union variant
        let v6 = unsafe { addr.ina_6 };
        let octets = v6.s6_addr;
        let v6_addr = Ipv6Addr::from(octets);

        // Check for IPv4-mapped IPv6 (::ffff:x.x.x.x)
        if let Some(v4) = v6_addr.to_ipv4_mapped() {
            IpAddr::V4(v4)
        } else {
            IpAddr::V6(v6_addr)
        }
    } else if vflag & 0x1 != 0 {
        // IPv4 — use ina_46 union variant
        let v4 = unsafe { addr.ina_46 };
        let s_addr = v4.i46a_addr4.s_addr;
        let bytes = s_addr.to_ne_bytes();
        IpAddr::V4(Ipv4Addr::new(bytes[0], bytes[1], bytes[2], bytes[3]))
    } else {
        // Unspecified
        IpAddr::V4(Ipv4Addr::UNSPECIFIED)
    };

    Some(SocketAddr::new(ip, port as u16))
}

/// Returns per-process network bytes (rx, tx) using `proc_pid_rusage()`.
/// These are cumulative bytes since process start.
pub fn process_network_bytes(pid: i32) -> Option<(u64, u64)> {
    // RUSAGE_INFO_V4 = 4
    const RUSAGE_INFO_V4: i32 = 4;

    // rusage_info_v4 is large (~296 bytes); we only need the network fields.
    // Network RX is at offset 200 bytes, TX at 208 bytes in rusage_info_v4.
    // We allocate the full struct as zeroed bytes and read the fields.
    #[repr(C)]
    struct RusageInfoV4 {
        _padding: [u8; 200],
        ri_network_rx_bytes: u64, // offset 200
        ri_network_tx_bytes: u64, // offset 208
        _rest: [u8; 80],          // remaining fields up to ~296 bytes total
    }

    let mut info: RusageInfoV4 = unsafe { std::mem::zeroed() };
    let ret = unsafe {
        libc::proc_pid_rusage(
            pid,
            RUSAGE_INFO_V4,
            &mut info as *mut RusageInfoV4 as *mut libc::rusage_info_t,
        )
    };

    if ret == 0 {
        Some((info.ri_network_rx_bytes, info.ri_network_tx_bytes))
    } else {
        None
    }
}

fn tcp_state_from_raw(state: u32) -> ConnectionState {
    // These match the TSI_S_* constants from Apple's netinet/tcp_fsm.h
    match state {
        0 => ConnectionState::Closed,
        1 => ConnectionState::Listen,
        2 => ConnectionState::SynSent,
        3 => ConnectionState::SynReceived,
        4 => ConnectionState::Established,
        5 => ConnectionState::CloseWait,
        6 => ConnectionState::FinWait1,
        7 => ConnectionState::Closing,
        8 => ConnectionState::LastAck,
        9 => ConnectionState::FinWait2,
        10 => ConnectionState::TimeWait,
        _ => ConnectionState::Unknown,
    }
}
