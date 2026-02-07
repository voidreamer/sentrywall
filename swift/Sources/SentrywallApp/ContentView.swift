import SwiftUI

struct ContentView: View {
    @Environment(ConnectionMonitorVM.self) private var vm
    @Environment(\.openWindow) private var openWindow
    @State private var extensionManager = ExtensionManager.shared

    var body: some View {
        @Bindable var vm = vm

        NavigationSplitView {
            ProcessSidebar()
        } detail: {
            if vm.showMap {
                ConnectionMapView()
                    .overlay(alignment: .top) {
                        suggestionBannerOverlay
                    }
            } else {
                VStack(spacing: 0) {
                    suggestionBannerOverlay
                    ConnectionTable()
                    if vm.showEventLog {
                        Divider()
                        EventLogPanel()
                            .frame(height: 200)
                    }
                }
            }
        }
        // Bottom status bar (Feature 8)
        .safeAreaInset(edge: .bottom) {
            StatusBar()
        }
        // Statistics panel (Feature 7)
        .inspector(isPresented: $vm.showStatistics) {
            StatisticsPanel()
                .inspectorColumnWidth(min: 260, ideal: 280, max: 320)
        }
        .toolbar {
            ToolbarItemGroup(placement: .automatic) {
                FilterBar()

                Spacer()

                Button {
                    vm.togglePause()
                } label: {
                    Label(vm.isPaused ? "Resume" : "Pause",
                          systemImage: vm.isPaused ? "play.fill" : "pause.fill")
                }
                .help(vm.isPaused ? "Resume monitoring" : "Pause monitoring")

                Button {
                    vm.showMap.toggle()
                } label: {
                    Label("Map", systemImage: vm.showMap ? "map.fill" : "map")
                }
                .help("Toggle map view")

                Button {
                    vm.showEventLog.toggle()
                } label: {
                    Label("Events", systemImage: "list.bullet.rectangle")
                }
                .help("Toggle event log")

                Button {
                    vm.showStatistics.toggle()
                } label: {
                    Label("Statistics", systemImage: "chart.bar")
                }
                .help("Toggle statistics panel")

                Button {
                    if extensionManager.filterState == .running {
                        extensionManager.disableFilter()
                    } else {
                        extensionManager.installExtension()
                    }
                } label: {
                    Label(extensionManager.filterState == .running
                          ? "Firewall" : "Activate",
                          systemImage: extensionManager.filterState == .running
                          ? "shield.checkered" : "shield.slash")
                }
                .help(extensionManager.filterState == .running
                    ? "Firewall active" : "Activate firewall")

                Button {
                    openWindow(id: "rules")
                } label: {
                    Label("Rules", systemImage: "shield.lefthalf.filled")
                }
                .help("Manage rules")

                if vm.deniedCount > 0 {
                    Text("\(vm.deniedCount) denied")
                        .font(.caption)
                        .foregroundStyle(.red)
                        .padding(.leading, 4)
                }

                Text("TCP: \(vm.tcpCount)  UDP: \(vm.udpCount)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 8)
            }
        }
        .sheet(item: $vm.detailConnection) { conn in
            ProcessDetailSheet(connection: conn)
        }
        .frame(minWidth: 900, minHeight: 500)
    }

    // MARK: - Suggestion Banner

    @ViewBuilder
    private var suggestionBannerOverlay: some View {
        if let suggestion = vm.activeSuggestion {
            SuggestionBanner(suggestion: suggestion)
        }
    }
}

// MARK: - Bottom Status Bar

private struct StatusBar: View {
    @Environment(ConnectionMonitorVM.self) private var vm

    var body: some View {
        HStack(spacing: 16) {
            // Current speeds
            HStack(spacing: 8) {
                Label(vm.formattedDownSpeed, systemImage: "arrow.down")
                    .foregroundStyle(.blue)
                Label(vm.formattedUpSpeed, systemImage: "arrow.up")
                    .foregroundStyle(.pink)
            }
            .font(.system(size: 11, weight: .medium, design: .monospaced))

            Divider()
                .frame(height: 12)

            // Cumulative
            HStack(spacing: 8) {
                Text("Recv: \(vm.formattedTotalIn)")
                Text("Sent: \(vm.formattedTotalOut)")
            }
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(.secondary)

            Divider()
                .frame(height: 12)

            // Active protection modes
            let activeModes = ProtectionMode.allCases.filter { vm.isProtectionModeActive($0) }
            if !activeModes.isEmpty {
                HStack(spacing: 4) {
                    ForEach(activeModes) { mode in
                        HStack(spacing: 3) {
                            Image(systemName: mode.icon)
                                .font(.system(size: 9))
                            Text(mode.label)
                                .font(.system(size: 10))
                        }
                        .foregroundStyle(mode.color)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 4)
                                .fill(mode.color.opacity(0.1))
                        )
                    }
                }

                Divider()
                    .frame(height: 12)
            }

            // Connection count
            Text("\(vm.totalCount) connections")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.bar)
        .overlay(Divider(), alignment: .top)
    }
}
