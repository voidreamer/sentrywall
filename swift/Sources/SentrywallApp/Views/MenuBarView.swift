import SwiftUI

struct MenuBarView: View {
    @Environment(ConnectionMonitorVM.self) private var vm
    @Environment(\.openWindow) private var openWindow

    private var license: LicenseManager { LicenseManager.shared }
    private var updater: UpdateChecker { UpdateChecker.shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header: status + pause button
            HStack {
                Circle()
                    .fill(vm.isPaused ? Color.yellow : Color.green)
                    .frame(width: 8, height: 8)
                Text(vm.isPaused ? "Paused" : "Monitoring")
                    .font(.headline)
                Spacer()
                Button {
                    vm.togglePause()
                } label: {
                    Image(systemName: vm.isPaused ? "play.fill" : "pause.fill")
                        .font(.system(size: 14))
                }
                .buttonStyle(.plain)
            }

            // License status
            HStack(spacing: 4) {
                Circle()
                    .fill(licenseStatusColor)
                    .frame(width: 6, height: 6)
                Text(license.statusText)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            // Current speed
            HStack(spacing: 16) {
                Label(vm.formattedDownSpeed, systemImage: "arrow.down")
                    .foregroundStyle(.blue)
                Label(vm.formattedUpSpeed, systemImage: "arrow.up")
                    .foregroundStyle(.pink)
            }
            .font(.system(size: 13, weight: .medium, design: .monospaced))

            // Bandwidth chart
            BandwidthChart(samples: vm.bandwidthHistory)

            // Legend
            HStack(spacing: 12) {
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.blue.opacity(0.8))
                        .frame(width: 10, height: 10)
                    Text("Download")
                }
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.pink.opacity(0.8))
                        .frame(width: 10, height: 10)
                    Text("Upload")
                }
            }
            .font(.system(size: 10))
            .foregroundStyle(.secondary)

            Divider()

            // Recently Denied
            if !vm.recentlyDenied.isEmpty {
                Text("Recently Denied")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                ForEach(Array(vm.recentlyDenied.prefix(5))) { conn in
                    HStack {
                        Circle()
                            .fill(Color.red)
                            .frame(width: 6, height: 6)
                        Text(conn.process.name)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Text(conn.remoteHost)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    .font(.system(size: 12))
                }

                Divider()
            }

            // Recent network activity
            if !vm.recentActivity.isEmpty {
                Text("Recent Network Activity")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                ForEach(vm.recentActivity, id: \.name) { entry in
                    HStack {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 6, height: 6)
                        Text(entry.name)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Text("\(entry.count)")
                            .foregroundStyle(.secondary)
                            .font(.system(.body, design: .monospaced))
                    }
                    .font(.system(size: 12))
                }

                Divider()
            }

            // Connection summary
            Text("\(vm.totalCount) connections (\(vm.tcpCount)T/\(vm.udpCount)U)")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            Divider()

            // Protection mode quick toggles
            Text("Protection")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            ForEach(ProtectionMode.allCases) { mode in
                ProtectionModeToggle(mode: mode)
            }

            Divider()

            Button("Manage Rules...") {
                openWindow(id: "rules")
                activateApp(windowTitle: "Rules")
            }

            Button("Preferences...") {
                openWindow(id: "preferences")
                activateApp(windowTitle: "Preferences")
            }

            Button("About Sentrywall") {
                openWindow(id: "about")
                activateApp(windowTitle: "About Sentrywall")
            }

            if updater.updateAvailable {
                Divider()
                Button("Update Available: v\(updater.latestVersion ?? "")") {
                    updater.openDownloadPage()
                }
                .foregroundStyle(.blue)
            }

            Divider()

            // Quit
            Button("Quit") {
                vm.stopMonitor()
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
        .padding(12)
        .frame(width: 280)
    }

    private func activateApp(windowTitle: String? = nil) {
        // MenuBarExtra windows don't auto-activate the app; force it
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            NSApplication.shared.setActivationPolicy(.regular)
            NSApplication.shared.activate(ignoringOtherApps: true)
            // Find the target window by title, falling back to the most recently created
            let target: NSWindow?
            if let title = windowTitle {
                target = NSApplication.shared.windows.first(where: { $0.isVisible && $0.title == title })
            } else {
                target = NSApplication.shared.windows.last(where: { $0.isVisible && !$0.title.isEmpty })
            }
            target?.makeKeyAndOrderFront(nil)
        }
    }

    private var licenseStatusColor: Color {
        switch license.statusColor {
        case "green": return .green
        case "blue": return .blue
        case "orange": return .orange
        case "red": return .red
        default: return .secondary
        }
    }
}
