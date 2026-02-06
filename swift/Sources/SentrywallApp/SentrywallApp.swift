import SwiftUI

@main
struct SentrywallApp: App {
    @State private var vm = ConnectionMonitorVM.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(vm)
                .onAppear { vm.startMonitor() }
                .onDisappear { vm.stopMonitor() }
        }
        .windowStyle(.titleBar)

        MenuBarExtra {
            MenuBarView()
                .environment(vm)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "network")
                Text("\u{2193}\u{00A0}\(vm.shortDownSpeed) \u{2191}\u{00A0}\(vm.shortUpSpeed)")
                    .monospacedDigit()
            }
        }
        .menuBarExtraStyle(.window)
    }
}
