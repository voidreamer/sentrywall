import Foundation

struct ProcessBandwidth {
    var rx: UInt64 = 0
    var tx: UInt64 = 0
    var rateRx: UInt64 = 0
    var rateTx: UInt64 = 0
}

@Observable
final class PerAppBandwidth {
    static let shared = PerAppBandwidth()

    var processBandwidth: [String: ProcessBandwidth] = [:]

    private struct PidSample {
        let rx: UInt64
        let tx: UInt64
    }

    private var previousSamples: [Int32: PidSample] = [:]

    private init() {}

    func sample(_ connections: [Connection]) {
        // Collect unique PIDs with their process names
        var pidToName: [Int32: String] = [:]
        for conn in connections {
            pidToName[conn.process.pid] = conn.process.name
        }

        var newBandwidth: [String: ProcessBandwidth] = [:]

        for (pid, name) in pidToName {
            let json = MonitorHandle.process_network_bytes(pid).toString()
            guard json != "null",
                  let data = json.data(using: .utf8),
                  let parsed = try? JSONDecoder().decode(NetworkBytes.self, from: data) else {
                continue
            }

            var bw = ProcessBandwidth(rx: parsed.rx, tx: parsed.tx)

            // Calculate rates from previous sample
            if let prev = previousSamples[pid] {
                bw.rateRx = parsed.rx > prev.rx ? parsed.rx - prev.rx : 0
                bw.rateTx = parsed.tx > prev.tx ? parsed.tx - prev.tx : 0
            }

            // Merge if multiple PIDs for same process name
            if var existing = newBandwidth[name] {
                existing.rx += bw.rx
                existing.tx += bw.tx
                existing.rateRx += bw.rateRx
                existing.rateTx += bw.rateTx
                newBandwidth[name] = existing
            } else {
                newBandwidth[name] = bw
            }

            previousSamples[pid] = PidSample(rx: parsed.rx, tx: parsed.tx)
        }

        // Clean stale PIDs
        let activePids = Set(pidToName.keys)
        previousSamples = previousSamples.filter { activePids.contains($0.key) }

        // Publish on main thread (may be called from background queue)
        if Thread.isMainThread {
            processBandwidth = newBandwidth
        } else {
            DispatchQueue.main.async { [self] in
                processBandwidth = newBandwidth
            }
        }
    }

    func formattedBandwidth(for processName: String) -> String? {
        guard let bw = processBandwidth[processName] else { return nil }
        if bw.rx == 0 && bw.tx == 0 { return nil }
        let down = ConnectionMonitorVM.formatBytes(bw.rx)
        let up = ConnectionMonitorVM.formatBytes(bw.tx)
        return "\u{2193} \(down)  \u{2191} \(up)"
    }

    func formattedRate(for processName: String) -> String? {
        guard let bw = processBandwidth[processName] else { return nil }
        if bw.rateRx == 0 && bw.rateTx == 0 { return nil }
        return "\u{2193} \(formatRate(bw.rateRx))  \u{2191} \(formatRate(bw.rateTx))"
    }

    func topProcessesByBandwidth(limit: Int = 5) -> [(name: String, rx: UInt64, tx: UInt64)] {
        processBandwidth
            .map { (name: $0.key, rx: $0.value.rx, tx: $0.value.tx) }
            .sorted { ($0.rx + $0.tx) > ($1.rx + $1.tx) }
            .prefix(limit)
            .map { $0 }
    }

    private func formatRate(_ bytesPerSec: UInt64) -> String {
        let value = Double(bytesPerSec)
        if value >= 1_000_000 {
            return String(format: "%.1f MB/s", value / 1_000_000)
        } else if value >= 1_000 {
            return String(format: "%.1f KB/s", value / 1_000)
        } else {
            return String(format: "%.0f B/s", value)
        }
    }
}

private struct NetworkBytes: Decodable {
    let rx: UInt64
    let tx: UInt64
}
