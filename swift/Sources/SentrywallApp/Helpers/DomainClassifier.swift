import Foundation
import SwiftUI

// MARK: - Domain Categories

enum DomainCategory: String, CaseIterable {
    case tracker
    case ad
    case analytics
    case cdn
    case social
    case cloud
    case system
    case unknown

    var label: String {
        switch self {
        case .tracker: return "Tracker"
        case .ad: return "Ad"
        case .analytics: return "Analytics"
        case .cdn: return "CDN"
        case .social: return "Social"
        case .cloud: return "Cloud"
        case .system: return "System"
        case .unknown: return "Unknown"
        }
    }

    var color: Color {
        switch self {
        case .tracker, .ad: return .red
        case .analytics: return .orange
        case .cdn, .cloud: return .blue
        case .social: return .purple
        case .system: return .gray
        case .unknown: return .secondary
        }
    }

    var icon: String {
        switch self {
        case .tracker: return "eye.trianglebadge.exclamationmark"
        case .ad: return "megaphone"
        case .analytics: return "chart.bar"
        case .cdn: return "server.rack"
        case .social: return "person.2"
        case .cloud: return "cloud"
        case .system: return "gearshape"
        case .unknown: return "questionmark.circle"
        }
    }

    /// Whether this category represents a privacy concern
    var isPrivacyConcern: Bool {
        switch self {
        case .tracker, .ad, .analytics: return true
        default: return false
        }
    }
}

// MARK: - Domain Classifier

final class DomainClassifier {
    static let shared = DomainClassifier()

    private var trackerDomains: Set<String> = []
    private var adDomains: Set<String> = []
    private var analyticsDomains: Set<String> = []

    // Well-known CDN/cloud/social/system domains (hardcoded, small set)
    private let cdnDomains: Set<String> = [
        "cloudflare.com", "cloudflare-dns.com", "cloudflare.net",
        "akamai.com", "akamai.net", "akamaized.net", "akamaiedge.net",
        "fastly.net", "fastly.com", "fastlylb.net",
        "cloudfront.net", "awsstatic.com",
        "azureedge.net", "azurefd.net", "msecnd.net",
        "gstatic.com", "googleapis.com", "gvt1.com", "gvt2.com",
        "fbcdn.net", "cdninstagram.com",
        "jsdelivr.net", "unpkg.com", "cdnjs.cloudflare.com",
        "edgecastcdn.net", "stackpathdns.com",
        "limelight.com", "llnwd.net",
    ]

    private let socialDomains: Set<String> = [
        "facebook.com", "fb.com", "fbsbx.com",
        "twitter.com", "x.com", "twimg.com", "t.co",
        "instagram.com",
        "linkedin.com", "licdn.com",
        "reddit.com", "redd.it", "redditstatic.com",
        "tiktok.com", "tiktokv.com",
        "snapchat.com", "snap.com", "snapkit.co",
        "pinterest.com", "pinimg.com",
        "discord.com", "discord.gg", "discordapp.com",
        "slack.com", "slack-edge.com",
        "telegram.org", "t.me",
        "whatsapp.com", "whatsapp.net",
        "signal.org",
        "mastodon.social",
        "threads.net",
    ]

    private let cloudDomains: Set<String> = [
        "amazonaws.com", "aws.amazon.com",
        "azure.com", "azure.net", "windows.net", "microsoft.com",
        "cloud.google.com", "googleusercontent.com",
        "digitalocean.com",
        "heroku.com", "herokuapp.com",
        "vercel.app", "vercel.com",
        "netlify.app", "netlify.com",
        "fly.io", "fly.dev",
        "render.com",
        "railway.app",
        "supabase.co", "supabase.com",
        "firebase.google.com", "firebaseio.com",
    ]

    private let systemDomains: Set<String> = [
        "apple.com", "icloud.com", "icloud-content.com", "apple-dns.net",
        "mzstatic.com", "apple-cloudkit.com", "cdn-apple.com",
        "push.apple.com", "ls.apple.com",
        "ocsp.apple.com", "crl.apple.com",
        "xp.apple.com", "configuration.apple.com",
        "swscan.apple.com", "swdist.apple.com",
        "mesu.apple.com", "gdmf.apple.com",
        "localhost", "local",
    ]

    // Subscription-loaded domains (keyed by category)
    private var subscriptionDomains: [DomainCategory: Set<String>] = [:]

    private init() {
        loadBundledLists()
        reloadSubscriptions()
    }

    // MARK: - Classification

    func classify(_ hostname: String?) -> DomainCategory {
        guard let hostname = hostname?.lowercased(), !hostname.isEmpty else {
            return .unknown
        }

        // Check each category, trying exact match then parent domains
        if matchesDomainSet(hostname, in: trackerDomains) { return .tracker }
        if matchesDomainSet(hostname, in: adDomains) { return .ad }
        if matchesDomainSet(hostname, in: analyticsDomains) { return .analytics }
        if matchesDomainSet(hostname, in: cdnDomains) { return .cdn }
        if matchesDomainSet(hostname, in: socialDomains) { return .social }
        if matchesDomainSet(hostname, in: cloudDomains) { return .cloud }
        if matchesDomainSet(hostname, in: systemDomains) { return .system }

        // Check subscription-loaded domains
        for (category, domains) in subscriptionDomains {
            if matchesDomainSet(hostname, in: domains) { return category }
        }

        return .unknown
    }

    // MARK: - Subscriptions

    func reloadSubscriptions() {
        var newSubs: [DomainCategory: Set<String>] = [:]
        for (fileURL, category) in BlocklistManager.shared.enabledListFiles {
            guard let content = try? String(contentsOf: fileURL, encoding: .utf8) else { continue }
            let domains = parseDomainList(content)
            newSubs[category, default: []].formUnion(domains)
        }
        subscriptionDomains = newSubs
    }

    // MARK: - Domain Matching

    /// Checks if hostname or any of its parent domains are in the set.
    /// e.g., "ad.doubleclick.net" matches if "doubleclick.net" is in the set.
    private func matchesDomainSet(_ hostname: String, in domainSet: Set<String>) -> Bool {
        if domainSet.contains(hostname) { return true }

        // Walk up parent domains
        var domain = hostname
        while let dotIndex = domain.firstIndex(of: ".") {
            domain = String(domain[domain.index(after: dotIndex)...])
            if domainSet.contains(domain) { return true }
        }
        return false
    }

    // MARK: - Loading

    private func loadBundledLists() {
        trackerDomains = loadDomainList(named: "trackers")
        adDomains = loadDomainList(named: "ads")
        analyticsDomains = loadDomainList(named: "analytics")
    }

    private func loadDomainList(named name: String) -> Set<String> {
        // Try bundle resource first, then fall back to data directory
        let paths = [
            Bundle.main.path(forResource: name, ofType: "txt"),
            Bundle.main.resourcePath.map { "\($0)/domain-lists/\(name).txt" },
            dataDirectoryPath(for: name),
        ]

        for path in paths.compactMap({ $0 }) {
            if let content = try? String(contentsOfFile: path, encoding: .utf8) {
                return parseDomainList(content)
            }
        }
        return []
    }

    private func dataDirectoryPath(for name: String) -> String {
        // Development fallback: look relative to the executable
        let exe = Foundation.ProcessInfo.processInfo.arguments[0]
        let exeDir = (exe as NSString).deletingLastPathComponent
        return "\(exeDir)/../../../data/domain-lists/\(name).txt"
    }

    private func parseDomainList(_ content: String) -> Set<String> {
        var domains = Set<String>()
        for line in content.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            // Skip empty lines and comments
            if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
            domains.insert(trimmed.lowercased())
        }
        return domains
    }
}
