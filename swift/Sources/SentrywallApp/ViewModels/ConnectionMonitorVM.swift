import CoreLocation
import Foundation
import MapKit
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
    var selectedProcessName: String?
    var selectedConnectionId: String?
    var detailConnection: Connection?
    var isPaused: Bool = false
    var showEventLog: Bool = false
    var showMap: Bool = false
    var selectedGeoAnnotationId: String?
    var mapCameraPosition: MapCameraPosition = .automatic

    // User location (for map feature)
    var userLocation: CLLocationCoordinate2D?

    func requestUserLocation() {
        let provider = UserLocationProvider.shared
        provider.onLocationUpdate = { [weak self] coordinate in
            self?.userLocation = coordinate
        }
        provider.requestLocation()
    }

    // Pinned processes (persisted)
    var pinnedProcesses: Set<String> = {
        Set(UserDefaults.standard.stringArray(forKey: "pinnedProcesses") ?? [])
    }()

    // Bandwidth
    var bandwidthHistory: [BandwidthSample] = []
    var currentRateIn: UInt64 = 0
    var currentRateOut: UInt64 = 0

    // Rules
    var rules: [FirewallRule] = []

    /// Number of FFI payloads that failed to decode since launch. Non-zero
    /// means the Rust→Swift channel dropped data; surface this in About view
    /// so a recurring regression isn't invisible.
    var decodeFailureCount: Int = 0

    /// Last FFI call that returned an error payload (e.g. update_rule_json
    /// rejecting an invalid rule). Consumed by the UI for a transient banner.
    var lastRuleError: String?

    func recordDecodeFailure() {
        decodeFailureCount &+= 1
    }

    /// True when at least one enabled rule uses a `.country` host matcher.
    /// The Network Extension cannot perform GeoIP lookups, so these rules are
    /// informational — only connections surfaced through the main app get
    /// flagged. UI uses this to show a soft warning in the rule editor.
    var hasUnenforceableCountryRules: Bool {
        rules.contains { rule in
            guard rule.enabled else { return false }
            if case .country = rule.remote_host { return true }
            return false
        }
    }

    private var monitor: MonitorHandle?

    private static let maxEvents = 200
    private static let maxBandwidthSamples = 300 // 5 minutes at 1 Hz
    private static let maxSuggestions = 100

    private init() {}

    // MARK: - Lifecycle

    func startMonitor() {
        let handle = MonitorHandle()
        handle.start()
        monitor = handle
        loadRules()
        RuleSuggestionEngine.shared.start(vm: self)
    }

    func stopMonitor() {
        monitor?.stop()
        monitor = nil
        RuleSuggestionEngine.shared.stop()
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

    // MARK: - Process pinning

    func pinProcess(_ name: String) {
        pinnedProcesses.insert(name)
        persistPinnedProcesses()
    }

    func unpinProcess(_ name: String) {
        pinnedProcesses.remove(name)
        persistPinnedProcesses()
    }

    func isProcessPinned(_ name: String) -> Bool {
        pinnedProcesses.contains(name)
    }

    private func persistPinnedProcesses() {
        UserDefaults.standard.set(Array(pinnedProcesses), forKey: "pinnedProcesses")
    }

    // MARK: - Data updates (called from RustBridge.swift on main thread)

    func updateSnapshot(_ snapshot: [Connection]) {
        connections = snapshot
        // Sample per-process bandwidth off the main render path to avoid
        // mutating multiple @Observable properties in one call (breaks Map).
        DispatchQueue.global(qos: .utility).async {
            PerAppBandwidth.shared.sample(snapshot)
        }
        // Defer selection cleanup to next run-loop tick to break re-entrant cascade
        DispatchQueue.main.async { [self] in
            if let name = selectedProcessName,
               !connections.contains(where: {
                   (AppIconCache.shared.resolvedAppName(processName: $0.process.name, exePath: $0.process.exe_path)) == name
               }) {
                selectedProcessName = nil
            }
            if let id = selectedConnectionId,
               !connections.contains(where: { $0.id == id }) {
                selectedConnectionId = nil
            }
        }

        // Process connection alerts for first-time processes
        ConnectionAlertManager.shared.processSnapshot(snapshot)

        // Process behavioral baseline off the main render path to avoid
        // mutating multiple @Observable properties in one call (breaks Map).
        DispatchQueue.global(qos: .utility).async {
            let alerts = BehaviorTracker.shared.processSnapshot(snapshot)
            guard !alerts.isEmpty else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                for alert in alerts {
                    let domainList = Array(alert.newDomains.prefix(3)).joined(separator: ", ")
                    let suffix = alert.newDomains.count > 3 ? ", ..." : ""
                    let rules = alert.newDomains.map { domain in
                        FirewallRule(
                            id: UUID().uuidString,
                            name: "Block \(domain) for \(alert.processName)",
                            enabled: true,
                            action: .Deny,
                            process: .name(alert.processName),
                            remote_host: .hostname(domain),
                            remote_port: .any,
                            protocol: .any,
                            created_at: Self.iso8601Formatter.string(from: Date()),
                            notes: "auto:behavior"
                        )
                    }
                    self.suggestions.append(RuleSuggestion(
                        type: .blockNewDomain,
                        title: "New tracker domain for \(alert.processName)",
                        description: "\(alert.processName) is contacting \(domainList)\(suffix) for the first time",
                        rules: rules,
                        priority: .high,
                        processName: alert.processName
                    ))
                    self.trimSuggestions()
                }
            }
        }
    }

    /// Append suggestions, dropping the oldest entries if we exceed the cap.
    func appendSuggestions(_ newSuggestions: [RuleSuggestion]) {
        suggestions.append(contentsOf: newSuggestions)
        trimSuggestions()
    }

    /// Keep `suggestions` bounded by `maxSuggestions`, dropping the oldest.
    private func trimSuggestions() {
        if suggestions.count > Self.maxSuggestions {
            suggestions.removeFirst(suggestions.count - Self.maxSuggestions)
        }
    }

    func handleEvent(_ event: ConnectionEvent) {
        events.insert(event, at: 0)
        if events.count > Self.maxEvents {
            events.removeLast(events.count - Self.maxEvents)
        }
        TimelineStore.shared.recordEvent(event, classifier: classifier)
    }

    func addBandwidthSample(_ sample: BandwidthSample) {
        bandwidthHistory.append(sample)
        if bandwidthHistory.count > Self.maxBandwidthSamples {
            bandwidthHistory.removeFirst(bandwidthHistory.count - Self.maxBandwidthSamples)
        }
        currentRateIn = sample.rate_in
        currentRateOut = sample.rate_out
    }

    // MARK: - Rules (called from RustBridge.swift on main thread)

    func updateRules(_ rules: [FirewallRule]) {
        self.rules = rules
    }

    func loadRules() {
        guard let monitor = monitor else { return }
        let json = monitor.get_rules_json().toString()
        guard let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([FirewallRule].self, from: data) else { return }
        rules = decoded
    }

    func addRule(_ json: String) {
        guard let result = monitor?.add_rule_json(json).toString() else { return }
        checkRuleResponse(result)
    }

    func removeRule(id: String) {
        guard let result = monitor?.remove_rule(id).toString() else { return }
        checkRuleResponse(result)
    }

    func toggleRule(id: String) {
        guard let result = monitor?.toggle_rule(id).toString() else { return }
        checkRuleResponse(result)
    }

    func reorderRule(from: Int, to: Int) {
        monitor?.reorder_rule(UInt(from), UInt(to))
    }

    func updateRule(_ json: String) {
        guard let result = monitor?.update_rule_json(json).toString() else { return }
        checkRuleResponse(result)
    }

    /// The Rust FFI returns either `[...]` (success: serialized rules) or
    /// `{"error": "..."}` (failure). Silently discarding the latter meant bad
    /// rule payloads were a no-op in the UI; now we surface the message via
    /// `lastRuleError` so the shell can render a banner.
    private func checkRuleResponse(_ response: String) {
        guard let data = response.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let message = obj["error"] as? String
        else {
            lastRuleError = nil
            return
        }
        lastRuleError = message
    }

    func importRules(_ rules: [FirewallRule]) {
        for rule in rules {
            let imported = FirewallRule(
                id: UUID().uuidString,
                name: rule.name,
                enabled: rule.enabled,
                action: rule.action,
                process: rule.process,
                remote_host: rule.remote_host,
                remote_port: rule.remote_port,
                protocol: rule.protocol,
                created_at: Self.iso8601Formatter.string(from: Date()),
                notes: rule.notes
            )
            if let data = try? JSONEncoder().encode(imported),
               let json = String(data: data, encoding: .utf8) {
                addRule(json)
            }
        }
    }

    func setDefaultPolicy(allow: Bool) {
        monitor?.set_default_policy(allow)
    }

    func getDefaultPolicy() -> Bool {
        monitor?.get_default_policy() ?? true
    }

    func createRuleFromConnection(_ connection: Connection) -> FirewallRule? {
        guard let monitor = monitor,
              let connData = try? JSONEncoder().encode(connection) else { return nil }
        let json = monitor.create_rule_from_connection(String(data: connData, encoding: .utf8) ?? "").toString()
        guard let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(FirewallRule.self, from: data)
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
                    conn.state.displayName.lowercased().contains(query) ||
                    conn.locationLabel.lowercased().contains(query)
                if !matches { return false }
            }

            return true
        }
    }

    /// Resolved connection for read-only access
    var selectedConnection: Connection? {
        guard let id = selectedConnectionId else { return nil }
        return connections.first { $0.id == id }
    }

    // MARK: - Map navigation

    func snapToConnection(_ connection: Connection) {
        guard let geo = connection.geo else { return }
        showMap = true
        mapCameraPosition = .region(MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: geo.latitude, longitude: geo.longitude),
            span: MKCoordinateSpan(latitudeDelta: 10, longitudeDelta: 10)
        ))
    }

    func snapToAnnotation(_ annotation: GeoAnnotation) {
        mapCameraPosition = .region(MKCoordinateRegion(
            center: annotation.coordinate,
            span: MKCoordinateSpan(latitudeDelta: 10, longitudeDelta: 10)
        ))
        selectedGeoAnnotationId = annotation.id
    }

    /// Snap the map camera to fit all annotations for the current selection.
    /// Called when a process is selected in the sidebar while map is visible.
    func snapToSelectedProcess() {
        guard showMap else { return }
        let annotations = geoAnnotations
        guard !annotations.isEmpty else { return }

        if annotations.count == 1 {
            snapToAnnotation(annotations[0])
        } else {
            // Fit all annotations in view
            let lats = annotations.map { $0.coordinate.latitude }
            let lngs = annotations.map { $0.coordinate.longitude }
            guard let minLat = lats.min(), let maxLat = lats.max(),
                  let minLng = lngs.min(), let maxLng = lngs.max() else {
                return
            }
            let center = CLLocationCoordinate2D(
                latitude: (minLat + maxLat) / 2,
                longitude: (minLng + maxLng) / 2
            )
            let span = MKCoordinateSpan(
                latitudeDelta: max(10, (maxLat - minLat) * 1.4),
                longitudeDelta: max(10, (maxLng - minLng) * 1.4)
            )
            mapCameraPosition = .region(MKCoordinateRegion(center: center, span: span))
            selectedGeoAnnotationId = nil
        }
    }

    // MARK: - GeoIP annotations

    struct GeoAnnotation: Identifiable {
        let id: String
        let coordinate: CLLocationCoordinate2D
        let label: String
        let connections: [Connection]
        var count: Int { connections.count }
        var hasDenied: Bool { connections.contains { $0.verdict?.action == .Deny } }
    }

    var geoAnnotations: [GeoAnnotation] {
        // Group connections by rounded coordinates (~0.5 degree grid for clustering)
        var clusters: [String: (lat: Double, lng: Double, label: String, conns: [Connection])] = [:]

        for conn in sidebarFilteredConnections {
            guard let geo = conn.geo else { continue }
            // Round to 0.5-degree grid
            let gridLat = (geo.latitude * 2).rounded() / 2
            let gridLng = (geo.longitude * 2).rounded() / 2
            let key = "\(gridLat),\(gridLng)"

            if var cluster = clusters[key] {
                cluster.conns.append(conn)
                clusters[key] = cluster
            } else {
                clusters[key] = (lat: geo.latitude, lng: geo.longitude, label: conn.locationLabel, conns: [conn])
            }
        }

        return clusters.map { (key, value) in
            GeoAnnotation(
                id: key,
                coordinate: CLLocationCoordinate2D(latitude: value.lat, longitude: value.lng),
                label: value.label,
                connections: value.conns
            )
        }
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

    /// Top 8 processes by connection count for the popover list (count-descending)
    var recentActivity: [(name: String, count: Int, exePath: String?)] {
        var counts: [String: (count: Int, exePath: String?)] = [:]
        for conn in filteredConnections {
            let name = AppIconCache.shared.resolvedAppName(processName: conn.process.name, exePath: conn.process.exe_path)
            if var entry = counts[name] {
                entry.count += 1
                counts[name] = entry
            } else {
                counts[name] = (count: 1, exePath: conn.process.exe_path)
            }
        }
        return Array(
            counts.sorted { $0.value.count > $1.value.count }
                .map { (name: $0.key, count: $0.value.count, exePath: $0.value.exePath) }
                .prefix(8)
        )
    }

    /// Connections with a Deny verdict
    var recentlyDenied: [Connection] {
        connections.filter { $0.verdict?.action == .Deny }
    }

    var deniedCount: Int {
        connections.count(where: { $0.verdict?.action == .Deny })
    }

    static func formatRate(_ bytesPerSec: UInt64) -> String {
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

    static func formatRateShort(_ bytesPerSec: UInt64) -> String {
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

    /// Shared ISO8601 date formatter (avoid repeated allocations)
    static let iso8601Formatter = ISO8601DateFormatter()

    // MARK: - Stats

    var tcpCount: Int {
        connections.count(where: { $0.connId.protocol == .Tcp })
    }

    var udpCount: Int {
        connections.count(where: { $0.connId.protocol == .Udp })
    }

    var totalCount: Int {
        connections.count
    }

    // MARK: - Domain Intelligence

    private let classifier = DomainClassifier.shared

    func domainCategory(for hostname: String?) -> DomainCategory {
        classifier.classify(hostname)
    }

    // MARK: - Statistics (Feature 7)

    var showStatistics: Bool = false

    var uniqueProcessCount: Int {
        Set(connections.map { $0.process.name }).count
    }

    var uniqueDomainCount: Int {
        Set(connections.compactMap { $0.hostname }).count
    }

    var topDomains: [(domain: String, count: Int, category: DomainCategory)] {
        var counts: [String: Int] = [:]
        for conn in connections {
            guard let host = conn.hostname else { continue }
            let base = DomainClassifier.baseDomain(host)
            counts[base, default: 0] += 1
        }
        return Array(counts.sorted { $0.value > $1.value }
            .map { (domain: $0.key, count: $0.value, category: classifier.classify($0.key)) }
            .prefix(10))
    }

    var categoryBreakdown: [(category: DomainCategory, count: Int)] {
        var counts: [DomainCategory: Int] = [:]
        for conn in connections {
            let cat = classifier.classify(conn.hostname)
            counts[cat, default: 0] += 1
        }
        return DomainCategory.allCases.compactMap { cat in
            guard let count = counts[cat], count > 0 else { return nil }
            return (category: cat, count: count)
        }
    }

    /// Cumulative bytes received from the latest bandwidth sample
    var totalBytesIn: UInt64 {
        bandwidthHistory.last?.bytes_in ?? 0
    }

    /// Cumulative bytes sent from the latest bandwidth sample
    var totalBytesOut: UInt64 {
        bandwidthHistory.last?.bytes_out ?? 0
    }

    var formattedTotalIn: String {
        Self.formatBytes(totalBytesIn)
    }

    var formattedTotalOut: String {
        Self.formatBytes(totalBytesOut)
    }

    // MARK: - Suggestions (Feature 2)

    var suggestions: [RuleSuggestion] = []
    var activeSuggestion: RuleSuggestion? {
        suggestions.first
    }

    func applySuggestion(_ suggestion: RuleSuggestion) {
        for rule in suggestion.rules {
            if let data = try? JSONEncoder().encode(rule),
               let json = String(data: data, encoding: .utf8) {
                addRule(json)
            }
        }
        suggestions.removeAll { $0.id == suggestion.id }
    }

    func dismissSuggestion(_ suggestion: RuleSuggestion) {
        suggestions.removeAll { $0.id == suggestion.id }
    }

    // MARK: - Protection Modes (Feature 3)

    func applyProtectionMode(_ mode: ProtectionMode) {
        let tag = mode.ruleTag
        let domains: [String]

        switch mode {
        case .blockTrackers:
            domains = topDomains.filter { $0.category == .tracker || $0.category == .ad }.map { $0.domain }
        case .blockAnalytics:
            domains = topDomains.filter { $0.category == .analytics }.map { $0.domain }
        case .strictMode:
            // Strict mode: set default policy to deny
            setDefaultPolicy(allow: false)
            return
        case .focusMode:
            domains = DomainClassifier.shared.socialDomainList
        }

        // Create deny rules for each domain with the protection mode tag
        for domain in domains {
            let rule = FirewallRule(
                id: UUID().uuidString,
                name: "\(mode.label): \(domain)",
                enabled: true,
                action: .Deny,
                process: .any,
                remote_host: .hostname(domain),
                remote_port: .any,
                protocol: .any,
                created_at: Self.iso8601Formatter.string(from: Date()),
                notes: tag
            )
            if let data = try? JSONEncoder().encode(rule),
               let json = String(data: data, encoding: .utf8) {
                addRule(json)
            }
        }
    }

    func removeProtectionMode(_ mode: ProtectionMode) {
        let tag = mode.ruleTag
        if mode == .strictMode {
            setDefaultPolicy(allow: true)
            return
        }
        // Remove all rules tagged with this protection mode
        let taggedRules = rules.filter { $0.notes == tag }
        for rule in taggedRules {
            removeRule(id: rule.id)
        }
    }

    func isProtectionModeActive(_ mode: ProtectionMode) -> Bool {
        if mode == .strictMode {
            return !getDefaultPolicy()
        }
        return rules.contains { $0.notes == mode.ruleTag && $0.enabled }
    }

    // MARK: - Sidebar Quick Rules

    /// Find an existing sidebar-created rule matching process + domain + action.
    func findSidebarRule(forProcess processName: String, domain: String, action: RuleAction) -> FirewallRule? {
        let hostPattern = "*." + domain
        return rules.first { rule in
            guard rule.enabled, rule.notes == "auto:sidebar", rule.action == action else { return false }
            // Match process
            switch rule.process {
            case .name(let pattern):
                if pattern != processName && pattern != processName + "*" { return false }
            default:
                return false
            }
            // Match host
            switch rule.remote_host {
            case .hostname(let h):
                return h == domain || h == hostPattern
            default:
                return false
            }
        }
    }

    /// Toggle a sidebar rule: remove if it already exists, create if it doesn't.
    func quickToggleRule(process processName: String, childCount: Int, domain: String, action: RuleAction) {
        if let existing = findSidebarRule(forProcess: processName, domain: domain, action: action) {
            removeRule(id: existing.id)
        } else {
            // Remove opposing sidebar rule if present (e.g. remove allow when adding deny)
            let opposing: RuleAction = action == .Deny ? .Allow : .Deny
            if let opposingRule = findSidebarRule(forProcess: processName, domain: domain, action: opposing) {
                removeRule(id: opposingRule.id)
            }

            let processMatcher: ProcessMatcher = childCount > 1
                ? .name(processName + "*")
                : .name(processName)

            let hostMatcher: HostMatcher = .hostname("*." + domain)

            let rule = FirewallRule(
                id: UUID().uuidString,
                name: "\(action == .Deny ? "Deny" : "Allow") \(domain) for \(processName)",
                enabled: true,
                action: action,
                process: processMatcher,
                remote_host: hostMatcher,
                remote_port: .any,
                protocol: .any,
                created_at: Self.iso8601Formatter.string(from: Date()),
                notes: "auto:sidebar"
            )
            if let data = try? JSONEncoder().encode(rule),
               let json = String(data: data, encoding: .utf8) {
                addRule(json)
            }
        }
    }

    // MARK: - Firewall Mode Presets

    var currentFirewallMode: FirewallMode = .monitor

    func setFirewallMode(_ mode: FirewallMode) {
        currentFirewallMode = mode
        let wantTrackers: Bool
        let wantAnalytics: Bool
        let wantStrict: Bool

        switch mode {
        case .monitor:
            wantTrackers = false
            wantAnalytics = false
            wantStrict = false
        case .shield:
            wantTrackers = true
            wantAnalytics = true
            wantStrict = false
        case .lockdown:
            wantTrackers = true
            wantAnalytics = true
            wantStrict = true
        }

        // Sync each protection mode to desired state (Focus Mode stays independent)
        if wantTrackers != isProtectionModeActive(.blockTrackers) {
            if wantTrackers { applyProtectionMode(.blockTrackers) }
            else { removeProtectionMode(.blockTrackers) }
        }
        if wantAnalytics != isProtectionModeActive(.blockAnalytics) {
            if wantAnalytics { applyProtectionMode(.blockAnalytics) }
            else { removeProtectionMode(.blockAnalytics) }
        }
        if wantStrict != isProtectionModeActive(.strictMode) {
            if wantStrict { applyProtectionMode(.strictMode) }
            else { removeProtectionMode(.strictMode) }
        }
    }

    // MARK: - Process Groups with Domains (Feature 4)

    struct ProcessGroup: Identifiable {
        let name: String
        let pinned: Bool
        let connectionCount: Int
        let domains: [DomainGroup]
        let exePath: String?
        let childProcessNames: Set<String>
        var id: String { name }
    }

    struct DomainGroup: Identifiable {
        let domain: String
        let connectionCount: Int
        let category: DomainCategory
        let hasDenied: Bool
        /// An explicit sidebar-created deny rule exists for this process+domain
        let hasDenyRule: Bool
        /// An explicit sidebar-created allow rule exists for this process+domain
        let hasAllowRule: Bool
        var id: String { domain }
    }

    var processGroupsDetailed: [ProcessGroup] {
        var grouped: [String: (exePath: String?, childNames: Set<String>, conns: [Connection])] = [:]

        for conn in filteredConnections {
            let appName = AppIconCache.shared.resolvedAppName(processName: conn.process.name, exePath: conn.process.exe_path)
            if grouped[appName] == nil {
                grouped[appName] = (exePath: conn.process.exe_path, childNames: [conn.process.name], conns: [conn])
            } else {
                grouped[appName]!.childNames.insert(conn.process.name)
                grouped[appName]!.conns.append(conn)
            }
        }

        return grouped.map { (appName, info) in
            // Build domain sub-groups
            var domainCounts: [String: (count: Int, hasDenied: Bool)] = [:]
            for conn in info.conns {
                let host = conn.hostname.map { DomainClassifier.baseDomain($0) } ?? conn.remoteIP
                let denied = conn.verdict?.action == .Deny
                if var existing = domainCounts[host] {
                    existing.count += 1
                    if denied { existing.hasDenied = true }
                    domainCounts[host] = existing
                } else {
                    domainCounts[host] = (count: 1, hasDenied: denied)
                }
            }

            let domains = domainCounts.map { (domain, info) in
                DomainGroup(
                    domain: domain,
                    connectionCount: info.count,
                    category: classifier.classify(domain),
                    hasDenied: info.hasDenied,
                    hasDenyRule: findSidebarRule(forProcess: appName, domain: domain, action: .Deny) != nil,
                    hasAllowRule: findSidebarRule(forProcess: appName, domain: domain, action: .Allow) != nil
                )
            }.sorted { $0.connectionCount > $1.connectionCount }

            // Auto-promote pinned child process names to the app name
            let isPinned = pinnedProcesses.contains(appName) ||
                info.childNames.contains(where: { pinnedProcesses.contains($0) })

            return ProcessGroup(
                name: appName,
                pinned: isPinned,
                connectionCount: info.conns.count,
                domains: domains,
                exePath: info.exePath,
                childProcessNames: info.childNames
            )
        }.sorted { lhs, rhs in
            if lhs.pinned != rhs.pinned { return lhs.pinned }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    /// Selection for domain-level filtering in sidebar
    enum SidebarSelection: Hashable {
        case all
        case process(String)
        case domain(process: String, domain: String)
    }

    var sidebarSelection: SidebarSelection = .all

    /// Resolve the set of raw process names that belong to a given app group name.
    private func childProcessNames(for appName: String) -> Set<String> {
        var names = Set<String>()
        for conn in filteredConnections {
            let resolved = AppIconCache.shared.resolvedAppName(processName: conn.process.name, exePath: conn.process.exe_path)
            if resolved == appName {
                names.insert(conn.process.name)
            }
        }
        // Also include the appName itself in case it matches a raw process name directly
        names.insert(appName)
        return names
    }

    /// Connections filtered by sidebar selection (process + optional domain)
    var sidebarFilteredConnections: [Connection] {
        switch sidebarSelection {
        case .all:
            return filteredConnections
        case .process(let name):
            let children = childProcessNames(for: name)
            return filteredConnections.filter { children.contains($0.process.name) }
        case .domain(let process, let domain):
            let children = childProcessNames(for: process)
            return filteredConnections.filter { (conn: Connection) -> Bool in
                guard children.contains(conn.process.name) else { return false }
                if let hostname = conn.hostname {
                    return DomainClassifier.baseDomain(hostname) == domain
                } else {
                    return conn.remoteIP == domain
                }
            }
        }
    }

    // MARK: - Byte Formatting

    static func formatBytes(_ bytes: UInt64) -> String {
        let value = Double(bytes)
        if value >= 1_000_000_000 {
            return String(format: "%.1f GB", value / 1_000_000_000)
        } else if value >= 1_000_000 {
            return String(format: "%.1f MB", value / 1_000_000)
        } else if value >= 1_000 {
            return String(format: "%.1f KB", value / 1_000)
        } else {
            return String(format: "%.0f B", value)
        }
    }
}
