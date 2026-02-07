import AppKit
import SwiftUI

// MARK: - App Icon Cache

final class AppIconCache {
    static let shared = AppIconCache()

    private var cache: [String: NSImage] = [:]
    private let fallbackIcon: NSImage

    private init() {
        fallbackIcon = NSImage(systemSymbolName: "app.fill", accessibilityDescription: "App")
            ?? NSImage()
    }

    /// Get the app icon for a given executable path.
    /// Walks up the path to find the enclosing .app bundle and uses its icon.
    func icon(for exePath: String?) -> NSImage {
        guard let exePath = exePath, !exePath.isEmpty else {
            return fallbackIcon
        }

        if let cached = cache[exePath] {
            return cached
        }

        let icon = resolveIcon(for: exePath)
        cache[exePath] = icon
        return icon
    }

    /// SwiftUI Image from exe path
    func swiftUIIcon(for exePath: String?, size: CGFloat = 20) -> some View {
        Image(nsImage: icon(for: exePath))
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
    }

    private func resolveIcon(for exePath: String) -> NSImage {
        // Walk up path components looking for a .app bundle
        var path = exePath
        while !path.isEmpty && path != "/" {
            if path.hasSuffix(".app") {
                let icon = NSWorkspace.shared.icon(forFile: path)
                icon.size = NSSize(width: 32, height: 32)
                return icon
            }
            path = (path as NSString).deletingLastPathComponent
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
