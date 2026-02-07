import SwiftUI

// MARK: - Protection Mode Enum

enum ProtectionMode: String, CaseIterable, Identifiable {
    case blockTrackers
    case blockAnalytics
    case strictMode

    var id: String { rawValue }

    var label: String {
        switch self {
        case .blockTrackers: return "Block Trackers"
        case .blockAnalytics: return "Block Analytics"
        case .strictMode: return "Strict Mode"
        }
    }

    var description: String {
        switch self {
        case .blockTrackers: return "Deny all connections to known tracker and ad domains"
        case .blockAnalytics: return "Deny connections to analytics services"
        case .strictMode: return "Default-deny — only allow explicitly permitted apps"
        }
    }

    var icon: String {
        switch self {
        case .blockTrackers: return "eye.slash"
        case .blockAnalytics: return "chart.bar.xaxis"
        case .strictMode: return "lock.shield"
        }
    }

    var color: Color {
        switch self {
        case .blockTrackers: return .red
        case .blockAnalytics: return .orange
        case .strictMode: return .purple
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
    @State private var isActive: Bool = false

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

            Toggle("", isOn: $isActive)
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
        .onAppear {
            isActive = vm.isProtectionModeActive(mode)
        }
        .onChange(of: isActive) { _, newValue in
            if newValue {
                vm.applyProtectionMode(mode)
            } else {
                vm.removeProtectionMode(mode)
            }
        }
    }
}

// MARK: - Compact Protection Mode Toggle (for MenuBar)

struct ProtectionModeToggle: View {
    @Environment(ConnectionMonitorVM.self) private var vm
    let mode: ProtectionMode
    @State private var isActive: Bool = false

    var body: some View {
        Button {
            isActive.toggle()
            if isActive {
                vm.applyProtectionMode(mode)
            } else {
                vm.removeProtectionMode(mode)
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
        .onAppear {
            isActive = vm.isProtectionModeActive(mode)
        }
    }
}
