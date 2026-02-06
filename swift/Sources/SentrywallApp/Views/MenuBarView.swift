import SwiftUI

struct MenuBarView: View {
    @Environment(ConnectionMonitorVM.self) private var vm

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Sentrywall")
                .font(.headline)

            Divider()

            Label("\(vm.totalCount) connections", systemImage: "network")
            Label("\(vm.tcpCount) TCP", systemImage: "arrow.left.arrow.right")
            Label("\(vm.udpCount) UDP", systemImage: "arrow.up.arrow.down")

            Divider()

            Button {
                vm.togglePause()
            } label: {
                Label(
                    vm.isPaused ? "Resume" : "Pause",
                    systemImage: vm.isPaused ? "play.fill" : "pause.fill"
                )
            }

            Divider()

            Button("Quit") {
                vm.stopMonitor()
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
        .padding(4)
    }
}
