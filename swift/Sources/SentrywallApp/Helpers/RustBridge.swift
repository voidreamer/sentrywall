import Foundation
import os.log

private let logger = Logger(subsystem: "com.sentrywall.app", category: "RustBridge")

/// Record an FFI decode failure so the main app can surface that the Rust→Swift
/// channel has become unreliable. We log the payload length — not the content —
/// to avoid spilling anything that might be sensitive into the system log.
private func recordDecodeFailure(channel: String, error: Error, payloadBytes: Int) {
    logger.error("\(channel) decode error (\(payloadBytes) bytes): \(error.localizedDescription)")
    DispatchQueue.main.async {
        ConnectionMonitorVM.shared.recordDecodeFailure()
    }
}

/// Called from Rust via FFI with a JSON-encoded Vec<Connection> snapshot
func swift_on_snapshot(json: RustString) {
    let jsonString = json.toString()
    DispatchQueue.main.async {
        guard let data = jsonString.data(using: .utf8) else { return }
        do {
            let connections = try JSONDecoder().decode([Connection].self, from: data)
            ConnectionMonitorVM.shared.updateSnapshot(connections)
        } catch {
            recordDecodeFailure(channel: "snapshot", error: error, payloadBytes: data.count)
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
            recordDecodeFailure(channel: "event", error: error, payloadBytes: data.count)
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
            recordDecodeFailure(channel: "bandwidth", error: error, payloadBytes: data.count)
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
            recordDecodeFailure(channel: "rules", error: error, payloadBytes: data.count)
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
            recordDecodeFailure(channel: "blocked", error: error, payloadBytes: data.count)
        }
    }
}
