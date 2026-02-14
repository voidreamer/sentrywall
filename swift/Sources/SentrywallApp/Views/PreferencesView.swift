import SwiftUI
import ServiceManagement

struct PreferencesView: View {
    var body: some View {
        TabView {
            GeneralTab()
                .tabItem { Label("General", systemImage: "gearshape") }
            ProtectionTab()
                .tabItem { Label("Protection", systemImage: "shield.lefthalf.filled") }
            NotificationsTab()
                .tabItem { Label("Notifications", systemImage: "bell") }
            UpdatesTab()
                .tabItem { Label("Updates", systemImage: "arrow.triangle.2.circlepath") }
            LicenseTab()
                .tabItem { Label("License", systemImage: "key") }
        }
        .frame(width: 500, height: 360)
    }
}

// MARK: - General

private struct GeneralTab: View {
    @State private var launchAtLogin = false
    @State private var defaultPolicyAllow = true
    @State private var alertManager = ConnectionAlertManager.shared

    var body: some View {
        Form {
            Toggle("Launch at Login", isOn: $launchAtLogin)
                .onChange(of: launchAtLogin) { _, newValue in
                    do {
                        if newValue {
                            try SMAppService.mainApp.register()
                        } else {
                            try SMAppService.mainApp.unregister()
                        }
                    } catch {}
                }

            Picker("Default Policy", selection: $defaultPolicyAllow) {
                Text("Allow").tag(true)
                Text("Deny").tag(false)
            }
            .pickerStyle(.segmented)
            .onChange(of: defaultPolicyAllow) { _, newValue in
                ConnectionMonitorVM.shared.setDefaultPolicy(allow: newValue)
            }

            Text("When no rule matches, connections are \(defaultPolicyAllow ? "allowed" : "denied").")
                .font(.caption)
                .foregroundStyle(.secondary)

            Divider()

            Toggle("Connection Alerts", isOn: Binding(
                get: { alertManager.alertsEnabled },
                set: { alertManager.alertsEnabled = $0 }
            ))

            Text("Show an alert when a new process connects for the first time.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Toggle("Silent Mode", isOn: Binding(
                get: { alertManager.silentMode },
                set: { alertManager.silentMode = $0 }
            ))

            Text("Auto-allow new connections without interrupting. Review decisions later in the Timeline.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
        .onAppear {
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
            defaultPolicyAllow = ConnectionMonitorVM.shared.getDefaultPolicy()
        }
    }
}

// MARK: - Protection

private struct ProtectionTab: View {
    var body: some View {
        ProtectionModesView()
    }
}

// MARK: - Notifications

private struct NotificationsTab: View {
    @State private var notificationManager = NotificationManager.shared

    var body: some View {
        Form {
            Toggle("Show Blocked Connection Notifications", isOn: Binding(
                get: { notificationManager.notificationsEnabled },
                set: { notificationManager.notificationsEnabled = $0 }
            ))

            Text("Notifications appear when a connection is blocked by a rule. Throttled to 1 per process per 30 seconds.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
    }
}

// MARK: - Updates

private struct UpdatesTab: View {
    @State private var updater = UpdateChecker.shared
    @State private var isChecking = false

    var body: some View {
        Form {
            Toggle("Check for Updates Automatically", isOn: Binding(
                get: { updater.autoCheckEnabled },
                set: { updater.autoCheckEnabled = $0 }
            ))

            HStack {
                Button("Check Now") {
                    isChecking = true
                    updater.checkForUpdates()
                    // Simple delay to show activity
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        isChecking = false
                    }
                }
                .disabled(isChecking)

                if isChecking {
                    ProgressView()
                        .controlSize(.small)
                }
            }

            if updater.updateAvailable {
                HStack {
                    Label("Update available: v\(updater.latestVersion ?? "")", systemImage: "arrow.down.circle.fill")
                        .foregroundStyle(.blue)
                    Spacer()
                    Button("Download") {
                        updater.openDownloadPage()
                    }
                }
            }

            let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
            Text("Current version: \(version)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
    }
}

// MARK: - License

private struct LicenseTab: View {
    @State private var license = LicenseManager.shared
    @State private var licenseKey = ""
    @State private var errorMessage = ""
    @State private var isActivating = false

    var body: some View {
        Form {
            HStack {
                Text("Status:")
                Text(license.statusText)
                    .fontWeight(.medium)
            }

            if let email = license.licenseEmail {
                HStack {
                    Text("Licensed to:")
                    Text(email)
                        .foregroundStyle(.secondary)
                }
            }

            if !license.isLicensed {
                Divider()

                TextField("License Key", text: $licenseKey)
                    .textFieldStyle(.roundedBorder)

                HStack {
                    Button("Activate") {
                        activateLicense()
                    }
                    .disabled(licenseKey.isEmpty || isActivating)

                    if isActivating {
                        ProgressView()
                            .controlSize(.small)
                    }

                    Spacer()

                    Link("Buy License", destination: URL(string: "https://sentrywall.com")!)
                }

                if !errorMessage.isEmpty {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                        .font(.caption)
                }
            }
        }
        .padding()
    }

    private func activateLicense() {
        isActivating = true
        errorMessage = ""

        let result = license.activateLicense(key: licenseKey)
        isActivating = false

        switch result {
        case .success:
            licenseKey = ""
        case .failure(let error):
            errorMessage = error.message
        }
    }
}
