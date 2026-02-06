import Foundation

/// Called from Rust via FFI with a JSON-encoded Vec<Connection> snapshot
func swift_on_snapshot(json: RustString) {
    let jsonString = json.toString()
    DispatchQueue.main.async {
        guard let data = jsonString.data(using: .utf8) else { return }
        do {
            let connections = try JSONDecoder().decode([Connection].self, from: data)
            ConnectionMonitorVM.shared.updateSnapshot(connections)
        } catch {
            print("[sentrywall] snapshot decode error: \(error)")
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
            print("[sentrywall] event decode error: \(error)")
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
            print("[sentrywall] bandwidth decode error: \(error)")
        }
    }
}
