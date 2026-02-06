import SwiftUI

struct ContentView: View {
    @Environment(ConnectionMonitorVM.self) private var vm

    var body: some View {
        @Bindable var vm = vm

        NavigationSplitView {
            ProcessSidebar()
        } detail: {
            VStack(spacing: 0) {
                ConnectionTable()
                if vm.showEventLog {
                    Divider()
                    EventLogPanel()
                        .frame(height: 200)
                }
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .automatic) {
                FilterBar()

                Spacer()

                Button {
                    vm.togglePause()
                } label: {
                    Image(systemName: vm.isPaused ? "play.fill" : "pause.fill")
                }
                .help(vm.isPaused ? "Resume monitoring" : "Pause monitoring")

                Button {
                    vm.showEventLog.toggle()
                } label: {
                    Image(systemName: "list.bullet.rectangle")
                }
                .help("Toggle event log")

                Text("TCP: \(vm.tcpCount)  UDP: \(vm.udpCount)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 8)
            }
        }
        .sheet(item: $vm.selectedConnection) { conn in
            ProcessDetailSheet(connection: conn)
        }
        .frame(minWidth: 900, minHeight: 500)
    }
}
