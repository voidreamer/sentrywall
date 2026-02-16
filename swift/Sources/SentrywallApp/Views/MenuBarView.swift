import SwiftUI

struct MenuBarView: View {
    @Environment(ConnectionMonitorVM.self) private var vm
    @Environment(\.openWindow) private var openWindow

    private var updater: UpdateChecker { UpdateChecker.shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Mode selector
            modeSelector

            // Bandwidth chart with rate badges
            BandwidthChart(
                samples: vm.bandwidthHistory,
                currentRateIn: vm.currentRateIn,
                currentRateOut: vm.currentRateOut
            )

            // Recently Denied
            if !deniedGroups.isEmpty {
                sectionHeader("Recently Denied", icon: "xmark.shield")

                ForEach(deniedGroups.prefix(4), id: \.name) { group in
                    HStack(spacing: 6) {
                        ZStack(alignment: .bottomTrailing) {
                            AppIconCache.shared.swiftUIIcon(for: group.exePath, size: 18)
                            Circle()
                                .fill(Color.red)
                                .frame(width: 6, height: 6)
                                .offset(x: 2, y: 2)
                        }
                        Text(group.name)
                            .font(.system(size: 12))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Text(group.domain)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .frame(maxWidth: 100, alignment: .trailing)
                    }
                }
            }

            // Active Processes
            if !vm.recentActivity.isEmpty {
                sectionHeader("Active Processes", icon: "app.badge")

                ForEach(vm.recentActivity.prefix(6), id: \.name) { entry in
                    HStack(spacing: 6) {
                        AppIconCache.shared.swiftUIIcon(for: entry.exePath, size: 18)
                        Text(entry.name)
                            .font(.system(size: 12))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Text("\(entry.count)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            // Connection summary
            Text("\(vm.totalCount) connections (\(vm.tcpCount)T / \(vm.udpCount)U)")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity)

            Divider()

            // Protection mode toggles
            sectionHeader("Protection", icon: "shield.checkered")

            ForEach(ProtectionMode.allCases) { mode in
                ProtectionModeToggle(mode: mode)
            }

            Divider()

            // Action buttons
            Button("Open Sentrywall...") {
                openWindow(id: "main")
                activateApp(windowTitle: "Sentrywall")
            }

            Button("Manage Rules...") {
                openWindow(id: "rules")
                activateApp(windowTitle: "Rules")
            }

            Button("Preferences...") {
                NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
                activateApp(windowTitle: "Settings")
            }

            if updater.updateAvailable {
                Divider()
                Button("Update Available: v\(updater.latestVersion ?? "")") {
                    updater.openDownloadPage()
                }
                .foregroundStyle(.blue)
            }

            Divider()

            Button("Quit") {
                vm.stopMonitor()
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
        .padding(12)
        .frame(width: 300)
    }

    // MARK: - Mode Selector

    private var modeSelector: some View {
        HStack(spacing: 0) {
            ForEach(FirewallMode.allCases) { mode in
                let isSelected = vm.currentFirewallMode == mode
                Button {
                    vm.setFirewallMode(mode)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: mode.icon)
                            .font(.system(size: 10))
                        Text(mode.label)
                            .font(.system(size: 11, weight: .medium))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(isSelected ? mode.color.opacity(0.2) : Color.clear)
                    )
                    .foregroundStyle(isSelected ? mode.color : .secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
    }

    // MARK: - Section Header

    private func sectionHeader(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
    }

    // MARK: - Denied Groups

    private struct DeniedGroup {
        let name: String
        let domain: String
        let exePath: String?
    }

    private var deniedGroups: [DeniedGroup] {
        var seen = Set<String>()
        var groups: [DeniedGroup] = []
        for conn in vm.recentlyDenied {
            let name = AppIconCache.shared.resolvedAppName(processName: conn.process.name, exePath: conn.process.exe_path)
            guard !seen.contains(name) else { continue }
            seen.insert(name)
            groups.append(DeniedGroup(
                name: name,
                domain: conn.remoteHost,
                exePath: conn.process.exe_path
            ))
        }
        return groups
    }

    // MARK: - Helpers

    private func activateApp(windowTitle: String? = nil) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            NSApplication.shared.setActivationPolicy(.regular)
            NSApplication.shared.activate(ignoringOtherApps: true)
            let target: NSWindow?
            if let title = windowTitle {
                target = NSApplication.shared.windows.first(where: { $0.isVisible && $0.title == title })
            } else {
                target = NSApplication.shared.windows.last(where: { $0.isVisible && !$0.title.isEmpty })
            }
            target?.makeKeyAndOrderFront(nil)
        }
    }
}
