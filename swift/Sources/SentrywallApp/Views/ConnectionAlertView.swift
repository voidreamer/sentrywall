import SwiftUI

/// Duration options for temporary rules
enum RuleDuration: String, CaseIterable {
    case permanent = "Forever"
    case fifteenMin = "15 min"
    case oneHour = "1 hour"
    case eightHours = "8 hours"
    case oneDay = "24 hours"

    var seconds: TimeInterval? {
        switch self {
        case .permanent: return nil
        case .fifteenMin: return 900
        case .oneHour: return 3600
        case .eightHours: return 28800
        case .oneDay: return 86400
        }
    }

    var expiresAt: String? {
        guard let secs = seconds else { return nil }
        let date = Date().addingTimeInterval(secs)
        return ISO8601DateFormatter().string(from: date)
    }
}

/// Floating alert window shown when a new process connects for the first time.
/// Presents process info, connection details, and Allow/Deny actions.
struct ConnectionAlertView: View {
    @Environment(ConnectionMonitorVM.self) private var vm
    @State private var alertManager = ConnectionAlertManager.shared
    @State private var selectedDuration: RuleDuration = .permanent
    @State private var showDurationPicker = false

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

            // Duration picker
            VStack(spacing: 8) {
                HStack {
                    Image(systemName: "clock")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Text("Duration")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                }

                HStack(spacing: 6) {
                    ForEach(RuleDuration.allCases, id: \.self) { duration in
                        Button {
                            selectedDuration = duration
                        } label: {
                            Text(duration.rawValue)
                                .font(.system(size: 11, weight: .medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(selectedDuration == duration ? Color.accentColor.opacity(0.2) : Color.clear)
                                .clipShape(Capsule())
                                .overlay(
                                    Capsule()
                                        .stroke(selectedDuration == duration ? Color.accentColor : Color.secondary.opacity(0.3), lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)

            Divider()

            // Actions
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    Button {
                        if var rule = alertManager.denyProcess(remember: true) {
                            rule.expires_at = selectedDuration.expiresAt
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
                        if var rule = alertManager.denyConnection() {
                            rule.expires_at = selectedDuration.expiresAt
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
        .frame(width: 440)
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
