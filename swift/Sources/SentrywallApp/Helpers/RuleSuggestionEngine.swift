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
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            self?.analyze(vm: vm)
        }
        // Run initial analysis after a short delay
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            self?.analyze(vm: vm)
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// Analyze current connections and generate suggestions
    func analyze(vm: ConnectionMonitorVM) {
        var newSuggestions: [RuleSuggestion] = []

        // Group connections by process
        var processDomains: [String: [(hostname: String, category: DomainCategory)]] = [:]
        for conn in vm.connections {
            guard let hostname = conn.hostname else { continue }
            let category = classifier.classify(hostname)
            processDomains[conn.process.name, default: []].append((hostname: hostname, category: category))
        }

        // Trigger: App connects to 3+ tracker/ad domains
        for (processName, domains) in processDomains {
            let trackerDomains = Set(domains.filter { $0.category == .tracker || $0.category == .ad }.map { $0.hostname })
            if trackerDomains.count >= 3 && !dismissedProcessTrackers.contains(processName) {
                // Check if we already have deny rules for these
                let alreadyBlocked = trackerDomains.allSatisfy { domain in
                    vm.rules.contains { rule in
                        rule.action == .Deny && rule.enabled &&
                        (rule.remote_host == .hostname(domain) || rule.remote_host == .hostname("*.\(domain)"))
                    }
                }
                if !alreadyBlocked {
                    let rules = trackerDomains.map { domain in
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
                        rules: rules,
                        priority: .high,
                        processName: processName
                    ))
                }
            }
        }

        // Sort by priority (highest first)
        newSuggestions.sort { $0.priority > $1.priority }

        // Only update if we have new suggestions (don't clear user-visible ones)
        if !newSuggestions.isEmpty {
            // Merge: keep existing suggestions that haven't been addressed, add new ones
            let existingIds = Set(vm.suggestions.map { $0.processName })
            let unique = newSuggestions.filter { !existingIds.contains($0.processName) }
            vm.suggestions.append(contentsOf: unique)
        }
    }

    /// Mark a process as dismissed for tracker suggestions
    func dismissTrackerSuggestion(for processName: String) {
        dismissedProcessTrackers.insert(processName)
    }
}
