import Foundation

enum Protocol: String, Codable, Hashable {
    case Tcp
    case Udp

    var displayName: String {
        switch self {
        case .Tcp: return "TCP"
        case .Udp: return "UDP"
        }
    }
}

enum ConnectionState: String, Codable, Hashable {
    case Listen
    case SynSent
    case SynReceived
    case Established
    case FinWait1
    case FinWait2
    case CloseWait
    case Closing
    case LastAck
    case TimeWait
    case Closed
    case Unknown

    var displayName: String {
        switch self {
        case .Listen: return "LISTEN"
        case .SynSent: return "SYN_SENT"
        case .SynReceived: return "SYN_RCVD"
        case .Established: return "ESTABLISHED"
        case .FinWait1: return "FIN_WAIT1"
        case .FinWait2: return "FIN_WAIT2"
        case .CloseWait: return "CLOSE_WAIT"
        case .Closing: return "CLOSING"
        case .LastAck: return "LAST_ACK"
        case .TimeWait: return "TIME_WAIT"
        case .Closed: return "CLOSED"
        case .Unknown: return "UNKNOWN"
        }
    }

    var isClosing: Bool {
        switch self {
        case .FinWait1, .FinWait2, .CloseWait, .Closing, .LastAck, .TimeWait, .Closed:
            return true
        default:
            return false
        }
    }
}

struct ConnectionId: Codable, Hashable {
    let `protocol`: Protocol
    let local_addr: String
    let remote_addr: String
}

struct ProcessInfo: Codable, Hashable {
    let pid: Int32
    let name: String
    let exe_path: String?
}

struct GeoLocation: Codable, Hashable {
    let country: String
    let country_code: String
    let city: String?
    let latitude: Double
    let longitude: Double
}

struct Connection: Codable, Identifiable, Hashable {
    let connId: ConnectionId
    let state: ConnectionState
    let process: ProcessInfo
    let first_seen: String
    let hostname: String?
    let verdict: Verdict?
    let geo: GeoLocation?

    /// Stable string identifier for Identifiable + Table selection
    var id: String {
        "\(connId.protocol.rawValue):\(connId.local_addr):\(connId.remote_addr)"
    }

    // Map JSON "id" field to our "connId" property
    enum CodingKeys: String, CodingKey {
        case connId = "id"
        case state
        case process
        case first_seen
        case hostname
        case verdict
        case geo
    }

    var localPort: String {
        if let colonIndex = connId.local_addr.lastIndex(of: ":") {
            return String(connId.local_addr[connId.local_addr.index(after: colonIndex)...])
        }
        return connId.local_addr
    }

    var remoteHost: String {
        hostname ?? remoteIP
    }

    var remoteIP: String {
        if let colonIndex = connId.remote_addr.lastIndex(of: ":") {
            return String(connId.remote_addr[connId.remote_addr.startIndex..<colonIndex])
        }
        return connId.remote_addr
    }

    var remotePort: String {
        if let colonIndex = connId.remote_addr.lastIndex(of: ":") {
            return String(connId.remote_addr[connId.remote_addr.index(after: colonIndex)...])
        }
        return connId.remote_addr
    }

    var isLocalhost: Bool {
        let localIP = {
            if let colonIndex = connId.local_addr.lastIndex(of: ":") {
                return String(connId.local_addr[connId.local_addr.startIndex..<colonIndex])
            }
            return connId.local_addr
        }()
        return localIP == "127.0.0.1" && remoteIP == "127.0.0.1"
    }

    var hasGeoLocation: Bool { geo != nil }

    var locationLabel: String {
        guard let geo else { return "Unknown" }
        if let city = geo.city { return "\(city), \(geo.country)" }
        return geo.country
    }
}
