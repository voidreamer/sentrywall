import Foundation
import os.log

@Observable
final class NotificationManager {
    static let shared = NotificationManager()

    var notificationsEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: "notificationsEnabled") }
        set { UserDefaults.standard.set(newValue, forKey: "notificationsEnabled") }
    }

    private let logger = Logger(subsystem: "com.sentrywall.app", category: "NotificationManager")

    /// Tracks recently notified process+host combos to throttle (max 1 per 30s per process)
    private var recentNotifications: [String: Date] = [:]
    private let throttleInterval: TimeInterval = 30

    /// Set to true once the app is fully launched
    private var ready = false

    private init() {
        if UserDefaults.standard.object(forKey: "notificationsEnabled") == nil {
            UserDefaults.standard.set(true, forKey: "notificationsEnabled")
        }
    }

    func requestPermission() {
        ready = true
    }

    func notifyBlocked(processName: String, remoteHost: String) {
        guard notificationsEnabled, ready else { return }

        // Throttle: max 1 notification per process per throttleInterval
        let key = processName
        let now = Date()
        if let lastNotified = recentNotifications[key],
           now.timeIntervalSince(lastNotified) < throttleInterval {
            return
        }
        recentNotifications[key] = now

        // Clean up old entries
        recentNotifications = recentNotifications.filter { now.timeIntervalSince($0.value) < throttleInterval }

        // Sanitize inputs for AppleScript
        let safeProcess = processName.replacingOccurrences(of: "\"", with: "'")
        let safeHost = remoteHost.replacingOccurrences(of: "\"", with: "'")

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", "display notification \"\(safeProcess) → \(safeHost)\" with title \"Connection Blocked\""]
        try? process.run()
    }
}
