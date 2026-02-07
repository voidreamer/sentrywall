import Foundation
import os.log

private let logger = Logger(subsystem: "com.sentrywall.app", category: "RustBridge")

/// Called from Rust via FFI with a JSON-encoded Vec<Connection> snapshot
func swift_on_snapshot(json: RustString) {
    let jsonString = json.toString()
    DispatchQueue.main.async {
        guard let data = jsonString.data(using: .utf8) else { return }
        do {
            let connections = try JSONDecoder().decode([Connection].self, from: data)
            ConnectionMonitorVM.shared.updateSnapshot(connections)
        } catch {
            logger.error("snapshot decode error: \(error.localizedDescription)")
        }
    }
}

/// Called from Rust via FFI with a JSON-encoded ConnectionEvent
func swift_on_event(json: RustString) {
    let jsonString = json.toString()
    DispatchQueue.main.async {
        guard let data = jsonString.data(using: .utf8) else { return }
        do {
            let event = try JSONDecoder().decode(ConnectionEvent.self, from: data)
            ConnectionMonitorVM.shared.handleEvent(event)
        } catch {
            logger.error("event decode error: \(error.localizedDescription)")
        }
    }
}

/// Called from Rust via FFI with a JSON-encoded BandwidthSample
func swift_on_bandwidth(json: RustString) {
    let jsonString = json.toString()
    DispatchQueue.main.async {
        guard let data = jsonString.data(using: .utf8) else { return }
        do {
            let sample = try JSONDecoder().decode(BandwidthSample.self, from: data)
            ConnectionMonitorVM.shared.addBandwidthSample(sample)
        } catch {
            logger.error("bandwidth decode error: \(error.localizedDescription)")
        }
    }
}

/// Called from Rust via FFI when rules change
func swift_on_rules_changed(json: RustString) {
    let jsonString = json.toString()
    DispatchQueue.main.async {
        guard let data = jsonString.data(using: .utf8) else { return }
        do {
            let rules = try JSONDecoder().decode([FirewallRule].self, from: data)
            ConnectionMonitorVM.shared.updateRules(rules)
        } catch {
            logger.error("rules decode error: \(error.localizedDescription)")
        }
    }
}

/// Called from Rust via FFI when a connection is blocked
func swift_on_connection_blocked(json: RustString) {
    let jsonString = json.toString()
    DispatchQueue.main.async {
        guard let data = jsonString.data(using: .utf8) else { return }
        do {
            let conn = try JSONDecoder().decode(Connection.self, from: data)
            NotificationManager.shared.notifyBlocked(
                processName: conn.process.name,
                remoteHost: conn.hostname ?? conn.remoteHost
            )
        } catch {
            logger.error("blocked connection decode error: \(error.localizedDescription)")
        }
    }
}
