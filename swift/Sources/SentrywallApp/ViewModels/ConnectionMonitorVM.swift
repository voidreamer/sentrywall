import Foundation
import SwiftUI

@Observable
final class ConnectionMonitorVM {
    static let shared = ConnectionMonitorVM()

    // MARK: - State
    var connections: [Connection] = []
    var events: [ConnectionEvent] = []
    var searchText: String = ""
    var showTCP: Bool = true
    var showUDP: Bool = true
    var showListen: Bool = true
    var selectedProcessName: String? = nil
    var selectedConnection: Connection? = nil
    var isPaused: Bool = false
    var showEventLog: Bool = false

    // Bandwidth
    var bandwidthHistory: [BandwidthSample] = []
    var currentRateIn: UInt64 = 0
    var currentRateOut: UInt64 = 0

    private var monitor: MonitorHandle?

    private static let maxEvents = 200
    private static let maxBandwidthSamples = 300 // 5 minutes at 1 Hz

    private init() {}

    // MARK: - Lifecycle

    func startMonitor() {
        let handle = MonitorHandle()
        handle.start()
        monitor = handle
    }

    func stopMonitor() {
        monitor?.stop()
        monitor = nil
    }

    func togglePause() {
        guard let monitor = monitor else { return }
        if isPaused {
            monitor.resume()
        } else {
            monitor.pause()
        }
        isPaused = !isPaused
    }

    // MARK: - Data updates (called from RustBridge.swift on main thread)

    func updateSnapshot(_ snapshot: [Connection]) {
        connections = snapshot
    }

    func handleEvent(_ event: ConnectionEvent) {
        events.insert(event, at: 0)
        if events.count > Self.maxEvents {
            events.removeLast(events.count - Self.maxEvents)
        }
    }

    func addBandwidthSample(_ sample: BandwidthSample) {
        bandwidthHistory.append(sample)
        if bandwidthHistory.count > Self.maxBandwidthSamples {
            bandwidthHistory.removeFirst(bandwidthHistory.count - Self.maxBandwidthSamples)
        }
        currentRateIn = sample.rate_in
        currentRateOut = sample.rate_out
    }

    // MARK: - Computed / Filtered views

    var filteredConnections: [Connection] {
        connections.filter { conn in
            // Protocol filter
            switch conn.connId.protocol {
            case .Tcp:
                if !showTCP { return false }
                if conn.state == .Listen && !showListen { return false }
            case .Udp:
                if !showUDP { return false }
            }

            // Search filter
            if !searchText.isEmpty {
                let query = searchText.lowercased()
                let matches =
                    conn.process.name.lowercased().contains(query) ||
                    conn.connId.local_addr.lowercased().contains(query) ||
                    conn.connId.remote_addr.lowercased().contains(query) ||
                    (conn.hostname?.lowercased().contains(query) ?? false) ||
                    conn.state.displayName.lowercased().contains(query)
                if !matches { return false }
            }

            return true
        }
    }

    /// Connections for the currently selected process
    var selectedProcessConnections: [Connection] {
        guard let name = selectedProcessName else { return filteredConnections }
        return filteredConnections.filter { $0.process.name == name }
    }

    /// Process names grouped with connection counts, sorted by count descending
    var processGroups: [(name: String, count: Int)] {
        var counts: [String: Int] = [:]
        for conn in filteredConnections {
            counts[conn.process.name, default: 0] += 1
        }
        return counts.sorted { $0.value > $1.value }.map { (name: $0.key, count: $0.value) }
    }

    // MARK: - Bandwidth formatting

    var formattedDownSpeed: String {
        Self.formatRate(currentRateIn)
    }

    var formattedUpSpeed: String {
        Self.formatRate(currentRateOut)
    }

    /// Short format for menu bar label (e.g. "1.2M")
    var shortDownSpeed: String {
        Self.formatRateShort(currentRateIn)
    }

    var shortUpSpeed: String {
        Self.formatRateShort(currentRateOut)
    }

    /// Top 8 processes by connection count for the popover list
    var recentActivity: [(name: String, count: Int)] {
        Array(processGroups.prefix(8))
    }

    private static func formatRate(_ bytesPerSec: UInt64) -> String {
        let value = Double(bytesPerSec)
        if value >= 1_000_000_000 {
            return String(format: "%.1f GB/s", value / 1_000_000_000)
        } else if value >= 1_000_000 {
            return String(format: "%.1f MB/s", value / 1_000_000)
        } else if value >= 1_000 {
            return String(format: "%.1f KB/s", value / 1_000)
        } else {
            return String(format: "%.0f B/s", value)
        }
    }

    private static func formatRateShort(_ bytesPerSec: UInt64) -> String {
        let value = Double(bytesPerSec)
        if value >= 1_000_000_000 {
            return String(format: "%.1fG", value / 1_000_000_000)
        } else if value >= 1_000_000 {
            return String(format: "%.1fM", value / 1_000_000)
        } else if value >= 1_000 {
            return String(format: "%.0fK", value / 1_000)
        } else {
            return String(format: "%.0f", value)
        }
    }

    // MARK: - Stats

    var tcpCount: Int {
        connections.filter { $0.connId.protocol == .Tcp }.count
    }

    var udpCount: Int {
        connections.filter { $0.connId.protocol == .Udp }.count
    }

    var totalCount: Int {
        connections.count
    }
}
