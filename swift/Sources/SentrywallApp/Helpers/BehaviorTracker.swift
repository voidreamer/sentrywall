import Foundation

// MARK: - Behavior Tracker

/// Tracks per-process domain baselines and detects anomalies.
/// Learning period: first 7 days builds baseline, then starts alerting.
final class BehaviorTracker {
    static let shared = BehaviorTracker()

    private static let storageKey = "BehaviorTracker.knownDomains"
    private static let startDateKey = "BehaviorTracker.startDate"
    private static let learningDays = 7

    /// Known domains per process
    private var knownDomains: [String: Set<String>] = [:]

    /// When tracking started
    private var startDate: Date

    private let classifier = DomainClassifier.shared

    private init() {
        // Load persisted data
        if let data = UserDefaults.standard.data(forKey: Self.storageKey),
           let decoded = try? JSONDecoder().decode([String: [String]].self, from: data) {
            knownDomains = decoded.mapValues { Set($0) }
        }

        if let timestamp = UserDefaults.standard.object(forKey: Self.startDateKey) as? Date {
            startDate = timestamp
        } else {
            startDate = Date()
            UserDefaults.standard.set(startDate, forKey: Self.startDateKey)
        }
    }

    /// Whether we're still in the learning period
    var isLearning: Bool {
        Calendar.current.dateComponents([.day], from: startDate, to: Date()).day ?? 0 < Self.learningDays
    }

    /// Days remaining in learning period
    var learningDaysRemaining: Int {
        max(0, Self.learningDays - (Calendar.current.dateComponents([.day], from: startDate, to: Date()).day ?? 0))
    }

    /// Process a snapshot of connections. Returns new domains per process.
    func processSnapshot(_ connections: [Connection]) -> [NewDomainAlert] {
        var alerts: [NewDomainAlert] = []

        var processDomains: [String: Set<String>] = [:]
        for conn in connections {
            guard let hostname = conn.hostname else { continue }
            processDomains[conn.process.name, default: []].insert(hostname)
        }

        for (process, domains) in processDomains {
            let known = knownDomains[process] ?? []
            let newDomains = domains.subtracting(known)

            if !newDomains.isEmpty {
                // Record all new domains
                knownDomains[process, default: []].formUnion(newDomains)

                // Only alert after learning period
                if !isLearning {
                    // Filter: only alert on privacy-concern domains
                    let concerning = newDomains.filter { classifier.classify($0).isPrivacyConcern }
                    if !concerning.isEmpty {
                        alerts.append(NewDomainAlert(
                            processName: process,
                            newDomains: concerning,
                            categories: concerning.map { classifier.classify($0) }
                        ))
                    }
                }
            }
        }

        persist()
        return alerts
    }

    /// Get known domain count for a process
    func knownDomainCount(for process: String) -> Int {
        knownDomains[process]?.count ?? 0
    }

    /// Check if a domain is known for a process
    func isDomainKnown(_ domain: String, for process: String) -> Bool {
        knownDomains[process]?.contains(domain) ?? false
    }

    private func persist() {
        let serializable = knownDomains.mapValues { Array($0) }
        if let data = try? JSONEncoder().encode(serializable) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }
}

// MARK: - Alert Model

struct NewDomainAlert {
    let processName: String
    let newDomains: Set<String>
    let categories: [DomainCategory]
}
