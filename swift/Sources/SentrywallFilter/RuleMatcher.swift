import Foundation
import os.log

/// Loads and evaluates firewall rules from the shared rules.json file.
/// Used by the Network Extension filter — pure Swift, no Rust dependency.
class RuleMatcher {
    private let logger = Logger(subsystem: "com.sentrywall.filter", category: "RuleMatcher")
    private var rules: [FirewallRule] = []
    private let lock = NSLock()

    /// Path to the shared rules file
    private var rulesPath: String {
        let home = NSHomeDirectory()
        return "\(home)/Library/Application Support/Sentrywall/rules.json"
    }

    func loadRules() {
        let path = rulesPath
        guard FileManager.default.fileExists(atPath: path) else {
            logger.info("No rules file at \(path), using empty rules")
            lock.lock()
            rules = []
            lock.unlock()
            return
        }

        do {
            let data = try Data(contentsOf: URL(fileURLWithPath: path))
            let file = try JSONDecoder().decode(RulesFile.self, from: data)
            lock.lock()
            rules = file.rules
            lock.unlock()
            logger.info("Loaded \(file.rules.count) rules from \(path)")

            // The NE cannot perform GeoIP lookups (no mmdb reader available
            // in this process), so `.country` matchers silently never match
            // here. Surface that clearly in the extension log so a user
            // wondering why a country rule isn't enforced has something to
            // find.
            let countryRuleCount = file.rules.filter { rule in
                guard rule.enabled else { return false }
                if case .country = rule.remote_host { return true }
                return false
            }.count
            if countryRuleCount > 0 {
                logger.warning("\(countryRuleCount) country-based rule(s) loaded but cannot be enforced by the network extension (GeoIP unavailable here). These rules are informational only.")
            }
        } catch {
            logger.error("Failed to load rules: \(error.localizedDescription)")
        }
    }

    /// Evaluate a flow against loaded rules. First match wins; default is allow.
    func evaluate(processName: String, remoteHost: String, remotePort: UInt16, protocol proto: ProtocolFilter) -> RuleAction {
        lock.lock()
        let snapshot = rules
        lock.unlock()

        for rule in snapshot {
            guard rule.enabled else { continue }

            if matchesProcess(rule.process, name: processName)
                && matchesHost(rule.remote_host, host: remoteHost)
                && matchesPort(rule.remote_port, port: remotePort)
                && matchesProtocol(rule.protocol, proto: proto) {
                return rule.action
            }
        }

        return .Allow
    }

    // MARK: - Matchers

    private func matchesProcess(_ matcher: ProcessMatcher, name: String) -> Bool {
        switch matcher {
        case .any:
            return true
        case .name(let pattern):
            return fnmatchGlob(pattern: pattern, string: name)
        case .path(let pattern):
            return fnmatchGlob(pattern: pattern, string: name)
        }
    }

    private func matchesHost(_ matcher: HostMatcher, host: String) -> Bool {
        switch matcher {
        case .any:
            return true
        case .hostname(let pattern):
            return fnmatchGlob(pattern: pattern, string: host)
        case .ip(let addr):
            return addr == host
        case .cidr(let cidrString):
            return matchesCIDR(cidrString, host: host)
        case .country:
            // Country matching requires GeoIP lookup, which is unavailable in
            // the NE process. We warn once at load time (see loadRules) rather
            // than pretending the rule matched. Tracked for a future pass that
            // will export country→CIDR lists from the main app.
            return false
        }
    }

    private func matchesPort(_ matcher: PortMatcher, port: UInt16) -> Bool {
        switch matcher {
        case .any:
            return true
        case .exact(let expected):
            return port == expected
        case .range(let start, let end):
            return port >= start && port <= end
        }
    }

    private func matchesProtocol(_ matcher: ProtocolFilter, proto: ProtocolFilter) -> Bool {
        switch matcher {
        case .any:
            return true
        case .tcp:
            return proto == .tcp
        case .udp:
            return proto == .udp
        }
    }

    // MARK: - Helpers

    private func fnmatchGlob(pattern: String, string: String) -> Bool {
        return fnmatch(pattern, string, 0) == 0
    }

    /// Basic CIDR matching: parse "a.b.c.d/prefix" and check if host IP falls within.
    private func matchesCIDR(_ cidr: String, host: String) -> Bool {
        let parts = cidr.split(separator: "/")
        guard parts.count == 2,
              let prefixLen = Int(parts[1]),
              let networkIP = ipToUInt32(String(parts[0])),
              let hostIP = ipToUInt32(host) else {
            return false
        }

        guard prefixLen >= 0 && prefixLen <= 32 else { return false }
        let mask: UInt32 = prefixLen == 0 ? 0 : ~UInt32(0) << (32 - prefixLen)
        return (networkIP & mask) == (hostIP & mask)
    }

    private func ipToUInt32(_ ip: String) -> UInt32? {
        let parts = ip.split(separator: ".")
        guard parts.count == 4 else { return nil }
        let octets = parts.compactMap { UInt32($0) }
        guard octets.count == 4, octets.allSatisfy({ $0 <= 255 }) else { return nil }
        return (octets[0] << 24) | (octets[1] << 16) | (octets[2] << 8) | octets[3]
    }
}

// MARK: - Rules file format (matches Rust's RulesFile)

private struct RulesFile: Codable {
    let version: UInt32
    let rules: [FirewallRule]
}
