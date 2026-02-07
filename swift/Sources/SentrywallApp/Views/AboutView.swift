import SwiftUI

struct AboutView: View {
    private var license: LicenseManager { LicenseManager.shared }

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "shield.checkered")
                .font(.system(size: 56))
                .foregroundStyle(.blue)

            Text("Sentrywall")
                .font(.title)
                .fontWeight(.bold)

            let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
            Text("Version \(version)")
                .foregroundStyle(.secondary)

            Text("Powered by Rust")
                .font(.caption)
                .foregroundStyle(.secondary)

            Divider()
                .frame(width: 200)

            // License status
            HStack(spacing: 6) {
                Circle()
                    .fill(license.isLicensed ? Color.green : Color.orange)
                    .frame(width: 8, height: 8)
                Text(license.statusText)
                    .font(.callout)
            }

            if let email = license.licenseEmail {
                Text("Licensed to: \(email)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Divider()
                .frame(width: 200)

            HStack(spacing: 24) {
                Link("Website", destination: URL(string: "https://sentrywall.com")!)
                Link("Privacy Policy", destination: URL(string: "https://sentrywall.com/privacy")!)
                Button("Send Feedback") {
                    sendFeedback()
                }
                .buttonStyle(.link)
            }
            .font(.caption)

            Text("Copyright \u{00A9} 2026 Sentrywall. All rights reserved.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(32)
        .frame(width: 380, height: 400)
    }

    private func sendFeedback() {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let osVersion = Foundation.ProcessInfo.processInfo.operatingSystemVersionString
        let subject = "Sentrywall Feedback (v\(version))"
        let body = "\n\n---\nVersion: \(version)\nmacOS: \(osVersion)"

        let encodedSubject = subject.addingPercentEncoding(withAllowedCharacters: CharacterSet.urlQueryAllowed) ?? ""
        let encodedBody = body.addingPercentEncoding(withAllowedCharacters: CharacterSet.urlQueryAllowed) ?? ""
        let mailto = "mailto:feedback@sentrywall.com?subject=\(encodedSubject)&body=\(encodedBody)"

        if let url = URL(string: mailto) {
            NSWorkspace.shared.open(url)
        }
    }
}
