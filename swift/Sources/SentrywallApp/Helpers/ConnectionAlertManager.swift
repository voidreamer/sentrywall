import Foundation
import os.log

/// Tracks known processes and queues connection alerts for first-time connections.
/// When a process connects for the first time, an alert is queued for user decision.
@Observable
final class ConnectionAlertManager {
    static let shared = ConnectionAlertManager()

    /// Whether the alert system is enabled (user can toggle in preferences)
    var alertsEnabled: Bool {
        get { UserDefaults.standard.object(forKey: "connectionAlertsEnabled") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "connectionAlertsEnabled") }
    }

    /// Current alert waiting for user decision (shown in the alert window)
    var pendingAlert: ConnectionAlert?

    /// Queue of alerts waiting to be shown (FIFO)
    private(set) var alertQueue: [ConnectionAlert] = []

    /// Processes the user has already decided on (persisted)
    private var knownProcesses: Set<String> = []

    /// Processes seen this session but not yet decided (avoids repeated alerts)
    private var pendingProcesses: Set<String> = []

    /// Whether Silent Mode is active (auto-allow, review later).
    /// Defaults to true so users aren't bombarded with popups on first launch.
    var silentMode: Bool {
        get { UserDefaults.standard.object(forKey: "silentMode") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "silentMode") }
    }

    /// Connections auto-allowed in silent mode, for later review
    private(set) var silentModeLog: [ConnectionAlert] = []

    private let logger = Logger(subsystem: "com.sentrywall.app", category: "ConnectionAlertManager")

    private static let knownProcessesKey = "ConnectionAlertManager.knownProcesses"
    private static let silentLogKey = "ConnectionAlertManager.silentLog"

    private init() {
        // Load known processes
        if let saved = UserDefaults.standard.stringArray(forKey: Self.knownProcessesKey) {
            knownProcesses = Set(saved)
        }

        // Load silent mode log
        if let data = UserDefaults.standard.data(forKey: Self.silentLogKey),
           let decoded = try? JSONDecoder().decode([ConnectionAlert].self, from: data) {
            silentModeLog = decoded
        }
    }

    // MARK: - Process Connections

    /// Called from the VM on each snapshot update. Checks for new processes.
    func processSnapshot(_ connections: [Connection]) {
        guard alertsEnabled else { return }

        // Find unique processes in this snapshot
        var processConnections: [String: Connection] = [:]
        for conn in connections {
            let name = conn.process.name
            if processConnections[name] == nil {
                processConnections[name] = conn
            }
        }

        for (processName, connection) in processConnections {
            // Skip if already known or already pending
            guard !knownProcesses.contains(processName),
                  !pendingProcesses.contains(processName) else { continue }

            // Skip system processes that are always expected
            guard !isSystemProcess(processName) else {
                knownProcesses.insert(processName)
                continue
            }

            pendingProcesses.insert(processName)

            let alert = ConnectionAlert(
                processName: processName,
                exePath: connection.process.exe_path ?? "Unknown",
                hostname: connection.hostname ?? connection.remoteIP,
                remoteIP: connection.remoteIP,
                remotePort: UInt16(connection.remotePort) ?? 0,
                country: connection.geo?.country,
                countryCode: connection.geo?.country_code,
                timestamp: Date()
            )

            if silentMode {
                // Auto-allow and log for later review
                silentModeLog.append(alert)
                knownProcesses.insert(processName)
                pendingProcesses.remove(processName)
                persistSilentLog()
                persistKnownProcesses()
                logger.info("Silent mode: auto-allowed \(processName)")
            } else {
                alertQueue.append(alert)
                logger.info("Queued alert for new process: \(processName)")
                showNextAlertIfNeeded()
            }
        }
    }

    // MARK: - Alert Flow

    /// Show the next alert from the queue if nothing is currently pending
    func showNextAlertIfNeeded() {
        guard pendingAlert == nil, !alertQueue.isEmpty else { return }
        pendingAlert = alertQueue.removeFirst()
    }

    /// User decided to allow the process
    func allowProcess(remember: Bool) {
        guard let alert = pendingAlert else { return }
        logger.info("User allowed \(alert.processName) (remember: \(remember))")

        if remember {
            knownProcesses.insert(alert.processName)
            persistKnownProcesses()
        }
        pendingProcesses.remove(alert.processName)
        pendingAlert = nil

        // Show next alert after a short delay
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.showNextAlertIfNeeded()
        }
    }

    /// User decided to allow and create an explicit allow rule
    func allowProcessWithRule() -> FirewallRule? {
        guard let alert = pendingAlert else { return nil }
        logger.info("User allowed \(alert.processName) with rule")

        knownProcesses.insert(alert.processName)
        persistKnownProcesses()
        pendingProcesses.remove(alert.processName)
        pendingAlert = nil

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.showNextAlertIfNeeded()
        }

        return FirewallRule(
            id: UUID().uuidString,
            name: "Allow \(alert.processName)",
            enabled: true,
            action: .Allow,
            process: .name(alert.processName),
            remote_host: .any,
            remote_port: .any,
            protocol: .any,
            created_at: ConnectionMonitorVM.iso8601Formatter.string(from: Date()),
            notes: "auto:alert"
        )
    }

    /// User decided to deny the process
    func denyProcess(remember: Bool) -> FirewallRule? {
        guard let alert = pendingAlert else { return nil }
        logger.info("User denied \(alert.processName) (remember: \(remember))")

        if remember {
            knownProcesses.insert(alert.processName)
            persistKnownProcesses()
        }
        pendingProcesses.remove(alert.processName)
        pendingAlert = nil

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.showNextAlertIfNeeded()
        }

        // Always create a deny rule
        return FirewallRule(
            id: UUID().uuidString,
            name: "Block \(alert.processName)",
            enabled: true,
            action: .Deny,
            process: .name(alert.processName),
            remote_host: .any,
            remote_port: .any,
            protocol: .any,
            created_at: ConnectionMonitorVM.iso8601Formatter.string(from: Date()),
            notes: "auto:alert"
        )
    }

    /// User decided to deny only the specific connection (host-level rule)
    func denyConnection() -> FirewallRule? {
        guard let alert = pendingAlert else { return nil }
        logger.info("User denied connection \(alert.processName) → \(alert.hostname)")

        pendingProcesses.remove(alert.processName)
        pendingAlert = nil

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.showNextAlertIfNeeded()
        }

        let hostMatcher: HostMatcher = alert.hostname.contains(".")
            ? .hostname(alert.hostname)
            : .ip(alert.remoteIP)

        return FirewallRule(
            id: UUID().uuidString,
            name: "Block \(alert.processName) → \(alert.hostname)",
            enabled: true,
            action: .Deny,
            process: .name(alert.processName),
            remote_host: hostMatcher,
            remote_port: .any,
            protocol: .any,
            created_at: ConnectionMonitorVM.iso8601Formatter.string(from: Date()),
            notes: "auto:alert"
        )
    }

    /// Clear the silent mode log
    func clearSilentLog() {
        silentModeLog.removeAll()
        persistSilentLog()
    }

    /// Reset all known processes (triggers alerts again for everything)
    func resetKnownProcesses() {
        knownProcesses.removeAll()
        pendingProcesses.removeAll()
        persistKnownProcesses()
    }

    // MARK: - Helpers

    /// Common system processes that shouldn't trigger alerts
    private func isSystemProcess(_ name: String) -> Bool {
        let systemProcesses: Set<String> = [
            "kernel_task", "launchd", "mDNSResponder", "configd",
            "trustd", "networkd", "syslogd", "powerd", "diskarbitrationd",
            "coreauthd", "securityd", "secinitd", "UserEventAgent",
            "cfprefsd", "nsurlsessiond", "com.apple.WebKit.Networking",
            "identityservicesd", "apsd", "sharingd", "rapportd",
            "com.apple.geod", "locationd", "cloudd", "bird",
            "containermanagerd", "symptomsd", "lsd",
        ]
        return systemProcesses.contains(name)
    }

    private func persistKnownProcesses() {
        UserDefaults.standard.set(Array(knownProcesses), forKey: Self.knownProcessesKey)
    }

    private func persistSilentLog() {
        if let data = try? JSONEncoder().encode(silentModeLog) {
            UserDefaults.standard.set(data, forKey: Self.silentLogKey)
        }
    }
}

// MARK: - Alert Model

struct ConnectionAlert: Codable, Identifiable {
    let id: UUID
    let processName: String
    let exePath: String
    let hostname: String
    let remoteIP: String
    let remotePort: UInt16
    let country: String?
    let countryCode: String?
    let timestamp: Date

    init(processName: String, exePath: String, hostname: String, remoteIP: String, remotePort: UInt16, country: String?, countryCode: String?, timestamp: Date) {
        self.id = UUID()
        self.processName = processName
        self.exePath = exePath
        self.hostname = hostname
        self.remoteIP = remoteIP
        self.remotePort = remotePort
        self.country = country
        self.countryCode = countryCode
        self.timestamp = timestamp
    }
}
