import Foundation

struct BlocklistSubscription: Codable, Identifiable {
    let id: UUID
    var name: String
    var url: URL
    var category: DomainCategory
    var enabled: Bool
    var lastUpdated: Date?
    var domainCount: Int

    private enum CodingKeys: String, CodingKey {
        case id, name, url, category, enabled, lastUpdated, domainCount
    }

    init(name: String, url: URL, category: DomainCategory) {
        self.id = UUID()
        self.name = name
        self.url = url
        self.category = category
        self.enabled = true
        self.lastUpdated = nil
        self.domainCount = 0
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        url = try container.decode(URL.self, forKey: .url)
        let rawCategory = try container.decode(String.self, forKey: .category)
        category = DomainCategory(rawValue: rawCategory) ?? .tracker
        enabled = try container.decode(Bool.self, forKey: .enabled)
        lastUpdated = try container.decodeIfPresent(Date.self, forKey: .lastUpdated)
        domainCount = try container.decode(Int.self, forKey: .domainCount)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(url, forKey: .url)
        try container.encode(category.rawValue, forKey: .category)
        try container.encode(enabled, forKey: .enabled)
        try container.encodeIfPresent(lastUpdated, forKey: .lastUpdated)
        try container.encode(domainCount, forKey: .domainCount)
    }
}

@Observable
final class BlocklistManager {
    static let shared = BlocklistManager()

    var subscriptions: [BlocklistSubscription] = []
    var isRefreshing = false

    private let blocklistsDir: URL
    private let userDefaultsKey = "blocklistSubscriptions"
    private var lastRefreshDate: Date? {
        UserDefaults.standard.object(forKey: "blocklistLastRefresh") as? Date
    }

    private init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        blocklistsDir = appSupport.appendingPathComponent("Sentrywall/blocklists")
        try? FileManager.default.createDirectory(at: blocklistsDir, withIntermediateDirectories: true)
        loadSubscriptions()
    }

    // MARK: - Persistence

    private func loadSubscriptions() {
        guard let data = UserDefaults.standard.data(forKey: userDefaultsKey) else { return }
        subscriptions = (try? JSONDecoder().decode([BlocklistSubscription].self, from: data)) ?? []
    }

    private func saveSubscriptions() {
        if let data = try? JSONEncoder().encode(subscriptions) {
            UserDefaults.standard.set(data, forKey: userDefaultsKey)
        }
    }

    // MARK: - Management

    func addSubscription(name: String, url: URL, category: DomainCategory) {
        let sub = BlocklistSubscription(name: name, url: url, category: category)
        subscriptions.append(sub)
        saveSubscriptions()
    }

    func removeSubscription(id: UUID) {
        subscriptions.removeAll { $0.id == id }
        // Remove cached file
        let file = blocklistsDir.appendingPathComponent("\(id).txt")
        try? FileManager.default.removeItem(at: file)
        saveSubscriptions()
        DomainClassifier.shared.reloadSubscriptions()
    }

    func toggleSubscription(id: UUID) {
        guard let idx = subscriptions.firstIndex(where: { $0.id == id }) else { return }
        subscriptions[idx].enabled.toggle()
        saveSubscriptions()
        DomainClassifier.shared.reloadSubscriptions()
    }

    // MARK: - Refresh

    func refreshAll() async {
        await MainActor.run { isRefreshing = true }
        defer { Task { @MainActor in isRefreshing = false } }

        for i in subscriptions.indices {
            let sub = subscriptions[i]
            guard sub.enabled else { continue }

            do {
                let (data, _) = try await URLSession.shared.data(from: sub.url)
                guard let content = String(data: data, encoding: .utf8) else { continue }

                // Save to disk
                let file = blocklistsDir.appendingPathComponent("\(sub.id).txt")
                try content.write(to: file, atomically: true, encoding: .utf8)

                // Count domains
                let count = content.components(separatedBy: .newlines)
                    .filter { line in
                        let trimmed = line.trimmingCharacters(in: .whitespaces)
                        return !trimmed.isEmpty && !trimmed.hasPrefix("#")
                    }.count

                await MainActor.run {
                    subscriptions[i].lastUpdated = Date()
                    subscriptions[i].domainCount = count
                }
            } catch {
                print("[BlocklistManager] Failed to refresh \(sub.name): \(error)")
            }
        }

        await MainActor.run {
            saveSubscriptions()
            UserDefaults.standard.set(Date(), forKey: "blocklistLastRefresh")
        }

        DomainClassifier.shared.reloadSubscriptions()
    }

    func refreshIfNeeded() async {
        // Refresh at most once per day
        if let last = lastRefreshDate,
           Calendar.current.isDate(last, inSameDayAs: Date()) {
            return
        }
        await refreshAll()
    }

    // MARK: - File Access

    func listFilePath(for id: UUID) -> URL {
        blocklistsDir.appendingPathComponent("\(id).txt")
    }

    var enabledListFiles: [(url: URL, category: DomainCategory)] {
        subscriptions
            .filter { $0.enabled }
            .map { (url: listFilePath(for: $0.id), category: $0.category) }
    }

    // MARK: - Presets

    static let presets: [(name: String, url: String, category: DomainCategory)] = [
        ("Steven Black Hosts", "https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts", .tracker),
        ("OISD Basic", "https://basic.oisd.nl/domainswild", .tracker),
        ("AdGuard DNS Filter", "https://adguardteam.github.io/AdGuardSDNSFilter/Filters/filter.txt", .ad),
    ]
}
