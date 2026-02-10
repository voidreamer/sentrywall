import SwiftUI

/// Floating alert window shown when a new process connects for the first time.
/// Presents process info, connection details, and Allow/Deny actions.
struct ConnectionAlertView: View {
    @Environment(ConnectionMonitorVM.self) private var vm
    @State private var alertManager = ConnectionAlertManager.shared

    var body: some View {
        if let alert = alertManager.pendingAlert {
            alertContent(alert)
        }
    }

    @ViewBuilder
    private func alertContent(_ alert: ConnectionAlert) -> some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 12) {
                // Process icon
                ZStack {
                    Circle()
                        .fill(.orange.opacity(0.15))
                        .frame(width: 44, height: 44)
                    Image(systemName: "exclamationmark.shield.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(.orange)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("New Connection")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text(alert.processName)
                        .font(.system(size: 18, weight: .bold))
                }

                Spacer()

                // Queue count
                if !alertManager.alertQueue.isEmpty {
                    Text("+\(alertManager.alertQueue.count)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.ultraThinMaterial)
                        .clipShape(Capsule())
                }
            }
            .padding(20)

            Divider()

            // Connection details
            VStack(spacing: 12) {
                detailRow(icon: "app.badge", label: "Process", value: alert.processName)
                detailRow(icon: "folder", label: "Path", value: alert.exePath)
                detailRow(icon: "globe", label: "Destination", value: alert.hostname)
                detailRow(icon: "network", label: "IP Address", value: "\(alert.remoteIP):\(alert.remotePort)")
                if let country = alert.country, let code = alert.countryCode {
                    detailRow(icon: "map", label: "Location", value: "\(country) (\(code))")
                }
            }
            .padding(20)

            Divider()

            // Actions
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    // Deny button
                    Button {
                        if let rule = alertManager.denyProcess(remember: true) {
                            if let json = try? JSONEncoder().encode(rule),
                               let jsonStr = String(data: json, encoding: .utf8) {
                                vm.addRule(jsonStr)
                            }
                        }
                    } label: {
                        Label("Deny", systemImage: "xmark.shield.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(.red)
                    .controlSize(.large)

                    // Allow button
                    Button {
                        alertManager.allowProcess(remember: true)
                    } label: {
                        Label("Allow", systemImage: "checkmark.shield.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                    .controlSize(.large)
                }

                // Secondary actions
                HStack(spacing: 16) {
                    Button("Deny this connection only") {
                        if let rule = alertManager.denyConnection() {
                            if let json = try? JSONEncoder().encode(rule),
                               let jsonStr = String(data: json, encoding: .utf8) {
                                vm.addRule(jsonStr)
                            }
                        }
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)

                    Spacer()

                    Button("Allow once (don't remember)") {
                        alertManager.allowProcess(remember: false)
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                }
            }
            .padding(20)
        }
        .frame(width: 420)
        .background(.ultraThickMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.3), radius: 20, x: 0, y: 10)
        .shadow(color: .orange.opacity(0.1), radius: 40, x: 0, y: 0)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(.orange.opacity(0.2), lineWidth: 1)
        )
    }

    private func detailRow(icon: String, label: String, value: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(width: 16)
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 80, alignment: .leading)
            Text(value)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
        }
    }
}
