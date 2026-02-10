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
            } else {
                VStack(spacing: 0) {
                    ConnectionTable()
                    if vm.showEventLog {
                        Divider()
                        EventLogPanel()
                            .frame(height: 200)
                    }
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .navigation) {
                FilterBar()
            }

            ToolbarItemGroup(placement: .primaryAction) {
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
                    openWindow(id: "timeline")
                } label: {
                    Label("Timeline", systemImage: "clock.arrow.circlepath")
                }
                .help("Open timeline")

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
            }

            ToolbarItem(placement: .status) {
                HStack(spacing: 8) {
                    if vm.deniedCount > 0 {
                        Text("\(vm.deniedCount) denied")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }

                    Text("TCP: \(vm.tcpCount)  UDP: \(vm.udpCount)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        // Connection alert overlay (centered, above everything)
        .overlay {
            if ConnectionAlertManager.shared.pendingAlert != nil {
                ZStack {
                    Color.black.opacity(0.3)
                        .ignoresSafeArea()
                    ConnectionAlertView()
                        .transition(.scale(scale: 0.9).combined(with: .opacity))
                }
                .animation(.spring(response: 0.3, dampingFraction: 0.8), value: ConnectionAlertManager.shared.pendingAlert?.id)
            }
        }
        // Suggestion banner (non-intrusive, above detail area)
        .overlay(alignment: .top) {
            if let suggestion = vm.activeSuggestion {
                SuggestionBanner(suggestion: suggestion)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.25), value: vm.activeSuggestion?.id)
        .sheet(item: $vm.detailConnection) { conn in
            ProcessDetailSheet(connection: conn)
        }
        .inspector(isPresented: $vm.showStatistics) {
            StatisticsPanel()
                .inspectorColumnWidth(min: 250, ideal: 280, max: 350)
        }
        // Status bar
        .safeAreaInset(edge: .bottom, spacing: 0) {
            StatusBar()
                .environment(vm)
        }
        .frame(minWidth: 900, minHeight: 500)
    }
}
