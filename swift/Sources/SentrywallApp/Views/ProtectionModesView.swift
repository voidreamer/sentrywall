import SwiftUI

// MARK: - Firewall Mode Enum (preset combinations)

enum FirewallMode: String, CaseIterable, Identifiable {
    case monitor    // No protection modes active
    case shield     // blockTrackers + blockAnalytics ON
    case lockdown   // blockTrackers + blockAnalytics + strictMode ON

    var id: String { rawValue }

    var label: String {
        switch self {
        case .monitor: return "Monitor"
        case .shield: return "Shield"
        case .lockdown: return "Lockdown"
        }
    }

    var description: String {
        switch self {
        case .monitor: return "Observe traffic without blocking"
        case .shield: return "Block trackers and analytics"
        case .lockdown: return "Default-deny plus tracker blocking"
        }
    }

    var icon: String {
        switch self {
        case .monitor: return "eye"
        case .shield: return "shield.lefthalf.filled"
        case .lockdown: return "lock.shield"
        }
    }

    var color: Color {
        switch self {
        case .monitor: return .green
        case .shield: return .blue
        case .lockdown: return .purple
        }
    }
}

// MARK: - Protection Mode Enum

enum ProtectionMode: String, CaseIterable, Identifiable {
    case blockTrackers
    case blockAnalytics
    case strictMode
    case focusMode

    var id: String { rawValue }

    var label: String {
        switch self {
        case .blockTrackers: return "Block Trackers"
        case .blockAnalytics: return "Block Analytics"
        case .strictMode: return "Strict Mode"
        case .focusMode: return "Focus Mode"
        }
    }

    var description: String {
        switch self {
        case .blockTrackers: return "Deny all connections to known tracker and ad domains"
        case .blockAnalytics: return "Deny connections to analytics services"
        case .strictMode: return "Default-deny — only allow explicitly permitted apps"
        case .focusMode: return "Block social media domains to reduce distractions"
        }
    }

    var icon: String {
        switch self {
        case .blockTrackers: return "eye.slash"
        case .blockAnalytics: return "chart.bar.xaxis"
        case .strictMode: return "lock.shield"
        case .focusMode: return "moon.fill"
        }
    }

    var color: Color {
        switch self {
        case .blockTrackers: return .red
        case .blockAnalytics: return .orange
        case .strictMode: return .purple
        case .focusMode: return .indigo
        }
    }

    var ruleTag: String {
        "auto:\(rawValue)"
    }
}

// MARK: - Protection Modes View (for Preferences)

struct ProtectionModesView: View {
    @Environment(ConnectionMonitorVM.self) private var vm

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Protection Modes")
                .font(.headline)

            ForEach(ProtectionMode.allCases) { mode in
                ProtectionModeCard(mode: mode)
            }
        }
        .padding()
    }
}

// MARK: - Protection Mode Card

struct ProtectionModeCard: View {
    @Environment(ConnectionMonitorVM.self) private var vm
    let mode: ProtectionMode

    private var isActive: Bool {
        vm.isProtectionModeActive(mode)
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: mode.icon)
                .font(.system(size: 20))
                .foregroundStyle(isActive ? mode.color : .secondary)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(mode.label)
                    .font(.system(size: 13, weight: .medium))
                Text(mode.description)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer()

            Toggle("", isOn: Binding(
                get: { isActive },
                set: { newValue in
                    if newValue {
                        vm.applyProtectionMode(mode)
                    } else {
                        vm.removeProtectionMode(mode)
                    }
                }
            ))
            .toggleStyle(.switch)
            .labelsHidden()
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isActive ? mode.color.opacity(0.08) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(isActive ? mode.color.opacity(0.3) : Color.secondary.opacity(0.2), lineWidth: 1)
        )
    }
}

// MARK: - Compact Protection Mode Toggle (for MenuBar)

struct ProtectionModeToggle: View {
    @Environment(ConnectionMonitorVM.self) private var vm
    let mode: ProtectionMode

    private var isActive: Bool {
        vm.isProtectionModeActive(mode)
    }

    var body: some View {
        Button {
            if isActive {
                vm.removeProtectionMode(mode)
            } else {
                vm.applyProtectionMode(mode)
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: mode.icon)
                    .font(.system(size: 11))
                Text(mode.label)
                    .font(.system(size: 12))
                Spacer()
                if isActive {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(mode.color)
                }
            }
        }
        .buttonStyle(.plain)
    }
}
