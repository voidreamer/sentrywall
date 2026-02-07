import Foundation

// MARK: - Rule Suggestion Model

enum SuggestionType {
    case blockTrackers
    case blockNewDomain
    case protectProcess
}

enum SuggestionPriority: Int, Comparable {
    case low = 0
    case medium = 1
    case high = 2

    static func < (lhs: SuggestionPriority, rhs: SuggestionPriority) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

struct RuleSuggestion: Identifiable {
    let id = UUID()
    let type: SuggestionType
    let title: String
    let description: String
    let rules: [FirewallRule]
    let priority: SuggestionPriority
    let processName: String?
}

// MARK: - Rule Suggestion Engine

final class RuleSuggestionEngine {
    static let shared = RuleSuggestionEngine()

    private let classifier = DomainClassifier.shared
    private var dismissedProcessTrackers: Set<String> = []
    private var timer: Timer?

    private init() {}

    /// Start periodic analysis (every 30s)
    func start(vm: ConnectionMonitorVM) {
        timer?.invalidate()
        // Use weak reference to avoid retaining the VM from timer
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self, weak vm] _ in
            guard let self, let vm else { return }
            self.analyze(vm: vm)
        }
        // Run initial analysis after a short delay
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self, weak vm] in
            guard let self, let vm else { return }
            self.analyze(vm: vm)
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// Analyze current connections and generate suggestions.
    /// Runs analysis on a background queue, then dispatches results to main.
    func analyze(vm: ConnectionMonitorVM) {
        // Snapshot current data on main thread
        let connections = vm.connections
        let rules = vm.rules
        let existingProcessNames = Set(vm.suggestions.map { $0.processName })
        let dismissed = dismissedProcessTrackers

        // Analyze off main thread
        DispatchQueue.global(qos: .utility).async { [weak self, weak vm] in
            guard let self else { return }
            var newSuggestions: [RuleSuggestion] = []

            // Group connections by process
            var processDomains: [String: [(hostname: String, category: DomainCategory)]] = [:]
            for conn in connections {
                guard let hostname = conn.hostname else { continue }
                let category = self.classifier.classify(hostname)
                processDomains[conn.process.name, default: []].append((hostname: hostname, category: category))
            }

            // Trigger: App connects to 3+ tracker/ad domains
            for (processName, domains) in processDomains {
                let trackerDomains = Set(domains.filter { $0.category == .tracker || $0.category == .ad }.map { $0.hostname })
                if trackerDomains.count >= 3 && !dismissed.contains(processName) {
                    let alreadyBlocked = trackerDomains.allSatisfy { domain in
                        rules.contains { rule in
                            rule.action == .Deny && rule.enabled &&
                            (rule.remote_host == .hostname(domain) || rule.remote_host == .hostname("*.\(domain)"))
                        }
                    }
                    if !alreadyBlocked {
                        let ruleList = trackerDomains.map { domain in
                            FirewallRule(
                                id: UUID().uuidString,
                                name: "Block \(domain) for \(processName)",
                                enabled: true,
                                action: .Deny,
                                process: .name(processName),
                                remote_host: .hostname(domain),
                                remote_port: .any,
                                protocol: .any,
                                created_at: ISO8601DateFormatter().string(from: Date()),
                                notes: "auto:suggestion"
                            )
                        }

                        let domainList = Array(trackerDomains.prefix(3)).joined(separator: ", ")
                        let suffix = trackerDomains.count > 3 ? ", ..." : ""

                        newSuggestions.append(RuleSuggestion(
                            type: .blockTrackers,
                            title: "Block \(trackerDomains.count) tracker domains for \(processName)",
                            description: "\(processName) is connecting to \(domainList)\(suffix)",
                            rules: ruleList,
                            priority: .high,
                            processName: processName
                        ))
                    }
                }
            }

            // Filter to unique suggestions not already shown
            let unique = newSuggestions
                .filter { !existingProcessNames.contains($0.processName) }
                .sorted { $0.priority > $1.priority }

            guard !unique.isEmpty else { return }

            // Dispatch single mutation to main thread
            DispatchQueue.main.async { [weak vm] in
                vm?.suggestions.append(contentsOf: unique)
            }
        }
    }

    /// Mark a process as dismissed for tracker suggestions
    func dismissTrackerSuggestion(for processName: String) {
        dismissedProcessTrackers.insert(processName)
    }
}
