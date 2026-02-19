import Foundation

// MARK: - Matcher enums (match Rust's externally-tagged serde format)

enum ProtocolFilter: Codable, Hashable {
    case any
    case tcp
    case udp

    var displayName: String {
        switch self {
        case .any: return "Any"
        case .tcp: return "TCP"
        case .udp: return "UDP"
        }
    }

    // Rust serializes as "Any" / "Tcp" / "Udp" (simple string variants)
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let value = try container.decode(String.self)
        switch value {
        case "Any": self = .any
        case "Tcp": self = .tcp
        case "Udp": self = .udp
        default:
            throw DecodingError.dataCorrupted(
                DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Unknown ProtocolFilter: \(value)")
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .any: try container.encode("Any")
        case .tcp: try container.encode("Tcp")
        case .udp: try container.encode("Udp")
        }
    }
}

enum ProcessMatcher: Codable, Hashable {
    case any
    case name(String)
    case path(String)

    var summary: String {
        switch self {
        case .any: return "Any process"
        case .name(let pattern): return pattern
        case .path(let pattern): return pattern
        }
    }

    // Rust externally-tagged: "Any" or {"Name": "glob"} or {"Path": "glob"}
    private enum CodingKeys: String, CodingKey {
        case `Any`, Name, Path
    }

    init(from decoder: Decoder) throws {
        // Try string first (for "Any")
        if let container = try? decoder.singleValueContainer(),
           let value = try? container.decode(String.self),
           value == "Any" {
            self = .any
            return
        }

        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let value = try container.decodeIfPresent(String.self, forKey: .Name) {
            self = .name(value)
        } else if let value = try container.decodeIfPresent(String.self, forKey: .Path) {
            self = .path(value)
        } else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Unknown ProcessMatcher variant")
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        switch self {
        case .any:
            var container = encoder.singleValueContainer()
            try container.encode("Any")
        case .name(let value):
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(value, forKey: .Name)
        case .path(let value):
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(value, forKey: .Path)
        }
    }
}

enum HostMatcher: Codable, Hashable {
    case any
    case hostname(String)
    case ip(String)
    case cidr(String)
    case country(String)

    var summary: String {
        switch self {
        case .any: return "Any host"
        case .hostname(let pattern): return pattern
        case .ip(let addr): return addr
        case .cidr(let net): return net
        case .country(let code): return "Country: \(code.uppercased())"
        }
    }

    // Rust externally-tagged: "Any" or {"Hostname": "*.com"} or {"Ip": "1.2.3.4"} or {"Cidr": "10.0.0.0/8"} or {"Country": "CN"}
    private enum CodingKeys: String, CodingKey {
        case `Any`, Hostname, Ip, Cidr, Country
    }

    init(from decoder: Decoder) throws {
        if let container = try? decoder.singleValueContainer(),
           let value = try? container.decode(String.self),
           value == "Any" {
            self = .any
            return
        }

        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let value = try container.decodeIfPresent(String.self, forKey: .Hostname) {
            self = .hostname(value)
        } else if let value = try container.decodeIfPresent(String.self, forKey: .Ip) {
            self = .ip(value)
        } else if let value = try container.decodeIfPresent(String.self, forKey: .Cidr) {
            self = .cidr(value)
        } else if let value = try container.decodeIfPresent(String.self, forKey: .Country) {
            self = .country(value)
        } else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Unknown HostMatcher variant")
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        switch self {
        case .any:
            var container = encoder.singleValueContainer()
            try container.encode("Any")
        case .hostname(let value):
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(value, forKey: .Hostname)
        case .ip(let value):
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(value, forKey: .Ip)
        case .cidr(let value):
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(value, forKey: .Cidr)
        case .country(let value):
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(value, forKey: .Country)
        }
    }
}

enum PortMatcher: Codable, Hashable {
    case any
    case exact(UInt16)
    case range(UInt16, UInt16)

    var summary: String {
        switch self {
        case .any: return "Any port"
        case .exact(let port): return "\(port)"
        case .range(let start, let end): return "\(start)-\(end)"
        }
    }

    // Rust externally-tagged: "Any" or {"Exact": 443} or {"Range": [80, 443]}
    private enum CodingKeys: String, CodingKey {
        case `Any`, Exact, Range
    }

    init(from decoder: Decoder) throws {
        if let container = try? decoder.singleValueContainer(),
           let value = try? container.decode(String.self),
           value == "Any" {
            self = .any
            return
        }

        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let value = try container.decodeIfPresent(UInt16.self, forKey: .Exact) {
            self = .exact(value)
        } else if let value = try container.decodeIfPresent([UInt16].self, forKey: .Range) {
            guard value.count == 2 else {
                throw DecodingError.dataCorrupted(
                    DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Range must have 2 elements")
                )
            }
            self = .range(value[0], value[1])
        } else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Unknown PortMatcher variant")
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        switch self {
        case .any:
            var container = encoder.singleValueContainer()
            try container.encode("Any")
        case .exact(let value):
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(value, forKey: .Exact)
        case .range(let start, let end):
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode([start, end], forKey: .Range)
        }
    }
}

// MARK: - FirewallRule

struct FirewallRule: Codable, Identifiable, Hashable {
    let id: String
    var name: String
    var enabled: Bool
    var action: RuleAction
    var process: ProcessMatcher
    var remote_host: HostMatcher
    var remote_port: PortMatcher
    var `protocol`: ProtocolFilter
    let created_at: String
    var notes: String?
    /// Optional expiry time (ISO 8601) — rule auto-disables after this timestamp
    var expires_at: String?

    var criteriaSummary: String {
        let parts = [
            process.summary,
            remote_host.summary,
            remote_port.summary,
            self.protocol.displayName,
        ].filter { !$0.hasPrefix("Any") }

        return parts.isEmpty ? "All traffic" : parts.joined(separator: " / ")
    }

    /// Check if this rule has expired
    var isExpired: Bool {
        guard let expiresStr = expires_at else { return false }
        let formatter = ISO8601DateFormatter()
        guard let date = formatter.date(from: expiresStr) else { return false }
        return Date() > date
    }

    /// Human-readable time remaining
    var timeRemaining: String? {
        guard let expiresStr = expires_at else { return nil }
        let formatter = ISO8601DateFormatter()
        guard let date = formatter.date(from: expiresStr) else { return nil }
        let remaining = date.timeIntervalSince(Date())
        if remaining <= 0 { return "Expired" }
        if remaining < 3600 { return "\(Int(remaining / 60))m left" }
        if remaining < 86400 { return "\(Int(remaining / 3600))h left" }
        return "\(Int(remaining / 86400))d left"
    }
}
