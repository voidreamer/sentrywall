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

        MenuBarExtra("Sentrywall", systemImage: "network") {
            MenuBarView()
                .environment(vm)
        }
    }
}
