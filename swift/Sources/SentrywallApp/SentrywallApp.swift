import SwiftUI

@main
struct SentrywallApp: App {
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
                    openAboutWindow()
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
        }

        Window("About Sentrywall", id: "about") {
            AboutView()
        }
        .windowResizability(.contentSize)

        Settings {
            PreferencesView()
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

    private func openAboutWindow() {
        NSApp.sendAction(Selector(("showAboutPanel:")), to: nil, from: nil)
    }
}
