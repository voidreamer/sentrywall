import AppKit
import Foundation
import os.log

@Observable
final class UpdateChecker {
    static let shared = UpdateChecker()

    private(set) var updateAvailable = false
    private(set) var latestVersion: String?
    private(set) var downloadURL: String?
    private(set) var releaseNotes: String?

    private let logger = Logger(subsystem: "com.sentrywall.app", category: "UpdateChecker")
    private let updateURL = URL(string: "https://sentrywall.com/api/updates/latest.json")!
    private let checkIntervalKey = "lastUpdateCheck"

    var autoCheckEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: "autoCheckForUpdates") }
        set { UserDefaults.standard.set(newValue, forKey: "autoCheckForUpdates") }
    }

    private init() {
        // Default to auto-check enabled
        if UserDefaults.standard.object(forKey: "autoCheckForUpdates") == nil {
            UserDefaults.standard.set(true, forKey: "autoCheckForUpdates")
        }
    }

    func checkOnLaunchIfNeeded() {
        guard autoCheckEnabled else { return }

        let lastCheck = UserDefaults.standard.double(forKey: checkIntervalKey)
        let now = Date().timeIntervalSince1970
        let oneDayAgo = now - (24 * 60 * 60)

        if lastCheck < oneDayAgo {
            checkForUpdates()
        }
    }

    func checkForUpdates() {
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: checkIntervalKey)

        let task = URLSession.shared.dataTask(with: updateURL) { [weak self] data, response, error in
            guard let self else { return }

            if let error {
                logger.error("Update check failed: \(error.localizedDescription)")
                return
            }

            guard let data,
                  let httpResponse = response as? HTTPURLResponse,
                  httpResponse.statusCode == 200 else {
                logger.warning("Update check returned non-200 or no data")
                return
            }

            do {
                let update = try JSONDecoder().decode(UpdateInfo.self, from: data)
                let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"

                DispatchQueue.main.async {
                    if self.isNewer(update.version, than: currentVersion) {
                        self.updateAvailable = true
                        self.latestVersion = update.version
                        self.downloadURL = update.url
                        self.releaseNotes = update.notes
                        self.logger.info("Update available: \(update.version)")
                    } else {
                        self.updateAvailable = false
                        self.logger.info("App is up to date (\(currentVersion))")
                    }
                }
            } catch {
                logger.error("Failed to decode update info: \(error.localizedDescription)")
            }
        }
        task.resume()
    }

    func openDownloadPage() {
        guard let urlString = downloadURL, let url = URL(string: urlString) else { return }
        NSWorkspace.shared.open(url)
    }

    private func isNewer(_ remote: String, than local: String) -> Bool {
        let remoteParts = remote.split(separator: ".").compactMap { Int($0) }
        let localParts = local.split(separator: ".").compactMap { Int($0) }

        for i in 0..<max(remoteParts.count, localParts.count) {
            let r = i < remoteParts.count ? remoteParts[i] : 0
            let l = i < localParts.count ? localParts[i] : 0
            if r > l { return true }
            if r < l { return false }
        }
        return false
    }
}

private struct UpdateInfo: Decodable {
    let version: String
    let url: String
    let notes: String?
}
