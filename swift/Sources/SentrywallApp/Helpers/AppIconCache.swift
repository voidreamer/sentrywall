import AppKit
import SwiftUI

// MARK: - App Icon Cache

final class AppIconCache {
    static let shared = AppIconCache()

    /// NSCache gives us automatic eviction under memory pressure and a
    /// configurable count limit — replaces the previous hand-rolled, unbounded
    /// `[String: NSImage]` / `[String: String]` dictionaries.
    private let iconCache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 512
        return cache
    }()
    private let nameCache: NSCache<NSString, NSString> = {
        let cache = NSCache<NSString, NSString>()
        cache.countLimit = 512
        return cache
    }()
    private let fallbackIcon: NSImage

    private init() {
        fallbackIcon = NSImage(systemSymbolName: "app.fill", accessibilityDescription: "App")
            ?? NSImage()
    }

    // MARK: - App Name Resolution

    /// Resolve the parent application display name for a given executable path.
    /// Walks up to find the **outermost** `.app` bundle and reads its display name.
    /// Returns `nil` for system daemons / processes without an `.app` bundle.
    func appName(for exePath: String?) -> String? {
        guard let exePath = exePath, !exePath.isEmpty else { return nil }
        let key = exePath as NSString

        if let cached = nameCache.object(forKey: key) {
            return cached as String
        }

        guard let bundlePath = outermostAppBundle(for: exePath) else { return nil }

        let name = displayName(forBundleAt: bundlePath)
        nameCache.setObject(name as NSString, forKey: key)
        return name
    }

    /// Resolve the display name for grouping: tries exe_path first, then strips
    /// common helper suffixes from the raw process name as a fallback.
    func resolvedAppName(processName: String, exePath: String?) -> String {
        // 1) Try resolving from exe_path (outermost .app bundle)
        if let name = appName(for: exePath) { return name }

        // 2) Fallback: strip common macOS helper suffixes from the process name.
        //    Longest suffixes first so " Helper (Renderer)" matches before " Helper".
        let helperSuffixes = [
            " Helper (Renderer)",
            " Helper (Plugin)",
            " Helper (GPU)",
            " Helper",
            " Renderer",
            " Worker",
            " Networking",
        ]
        for suffix in helperSuffixes {
            if processName.hasSuffix(suffix) {
                return String(processName.dropLast(suffix.count))
            }
        }

        return processName
    }

    // MARK: - Icon Resolution

    /// Get the app icon for a given executable path.
    /// Walks up the path to find the enclosing .app bundle and uses its icon.
    func icon(for exePath: String?) -> NSImage {
        guard let exePath = exePath, !exePath.isEmpty else {
            return fallbackIcon
        }
        let key = exePath as NSString

        if let cached = iconCache.object(forKey: key) {
            return cached
        }

        let icon = resolveIcon(for: exePath)
        iconCache.setObject(icon, forKey: key)
        return icon
    }

    /// SwiftUI Image from exe path
    func swiftUIIcon(for exePath: String?, size: CGFloat = 20) -> some View {
        Image(nsImage: icon(for: exePath))
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
    }

    // MARK: - Private Helpers

    /// Find the **outermost** `.app` bundle by walking up path components.
    /// This ensures nested helpers (e.g. `Brave Browser Helper.app` inside `Brave Browser.app`)
    /// resolve to the parent application.
    private func outermostAppBundle(for exePath: String) -> String? {
        var outermost: String? = nil
        var path = exePath
        while !path.isEmpty && path != "/" {
            if path.hasSuffix(".app") {
                outermost = path
            }
            path = (path as NSString).deletingLastPathComponent
        }
        return outermost
    }

    /// Read the display name from a `.app` bundle's Info.plist.
    /// Prefers `CFBundleDisplayName`, falls back to `CFBundleName`, then the directory name.
    private func displayName(forBundleAt bundlePath: String) -> String {
        let plistPath = (bundlePath as NSString).appendingPathComponent("Contents/Info.plist")
        if let plist = NSDictionary(contentsOfFile: plistPath) {
            if let displayName = plist["CFBundleDisplayName"] as? String, !displayName.isEmpty {
                return displayName
            }
            if let bundleName = plist["CFBundleName"] as? String, !bundleName.isEmpty {
                return bundleName
            }
        }
        // Fallback: strip .app from the directory name
        let dirName = (bundlePath as NSString).lastPathComponent
        return dirName.hasSuffix(".app") ? String(dirName.dropLast(4)) : dirName
    }

    private func resolveIcon(for exePath: String) -> NSImage {
        // Use the outermost .app bundle for icon resolution
        if let bundlePath = outermostAppBundle(for: exePath) {
            let icon = NSWorkspace.shared.icon(forFile: bundlePath)
            icon.size = NSSize(width: 32, height: 32)
            return icon
        }

        // No .app bundle found — try getting icon for the file directly
        if FileManager.default.fileExists(atPath: exePath) {
            let icon = NSWorkspace.shared.icon(forFile: exePath)
            icon.size = NSSize(width: 32, height: 32)
            return icon
        }

        return fallbackIcon
    }
}
