import SwiftUI

@main
struct SentrywallApp: App {
    @Environment(\.openWindow) private var openWindow
    @State private var vm = ConnectionMonitorVM.shared
    @State private var showOnboarding = !UserDefaults.standard.bool(forKey: "onboardingComplete")
    @State private var licenseManager = LicenseManager.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(vm)
                .onAppear {
                    vm.startMonitor()
                    // When launched from terminal, macOS doesn't auto-activate the app
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                        NSApp.activate(ignoringOtherApps: true)
                    }
                    // Check for updates
                    UpdateChecker.shared.checkOnLaunchIfNeeded()
                    // Request notification permission
                    NotificationManager.shared.requestPermission()
                    // Check license/trial
                    licenseManager.checkOnLaunch()
                    // Refresh blocklist subscriptions if needed
                    Task { await BlocklistManager.shared.refreshIfNeeded() }
                }
                .onDisappear { vm.stopMonitor() }
                .sheet(isPresented: $showOnboarding) {
                    OnboardingView()
                }
                .sheet(isPresented: $licenseManager.showActivationSheet) {
                    LicenseActivationSheet()
                }
        }
        .windowStyle(.titleBar)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About Sentrywall") {
                    openWindow(id: "about")
                }
            }
            CommandGroup(after: .appSettings) {
                Button("Check for Updates...") {
                    UpdateChecker.shared.checkForUpdates()
                }
            }
        }

        Window("Rules", id: "rules") {
            RuleListView()
                .environment(vm)
        }

        Window("Preferences", id: "preferences") {
            PreferencesView()
                .environment(vm)
        }

        Window("Timeline", id: "timeline") {
            TimelineView()
                .environment(vm)
        }

        Window("Blocklists", id: "blocklists") {
            BlocklistSubscriptionsView()
        }

        Window("About Sentrywall", id: "about") {
            AboutView()
        }
        .windowResizability(.contentSize)

        Settings {
            PreferencesView()
                .environment(vm)
        }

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
