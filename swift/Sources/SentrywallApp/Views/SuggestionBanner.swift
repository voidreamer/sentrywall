import SwiftUI

struct SuggestionBanner: View {
    @Environment(ConnectionMonitorVM.self) private var vm
    let suggestion: RuleSuggestion

    var body: some View {
        HStack(spacing: 12) {
            // Priority indicator
            Circle()
                .fill(priorityColor)
                .frame(width: 8, height: 8)

            Image(systemName: suggestionIcon)
                .font(.system(size: 14))
                .foregroundStyle(priorityColor)

            VStack(alignment: .leading, spacing: 2) {
                Text(suggestion.title)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                Text(suggestion.description)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Button("Apply") {
                withAnimation(.easeInOut(duration: 0.2)) {
                    vm.applySuggestion(suggestion)
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .tint(priorityColor)

            Button("Dismiss") {
                withAnimation(.easeInOut(duration: 0.2)) {
                    if let name = suggestion.processName {
                        RuleSuggestionEngine.shared.dismissTrackerSuggestion(for: name)
                    }
                    vm.dismissSuggestion(suggestion)
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
        .overlay(
            Rectangle()
                .fill(priorityColor.opacity(0.3))
                .frame(height: 2),
            alignment: .bottom
        )
    }

    private var priorityColor: Color {
        switch suggestion.priority {
        case .high: return .red
        case .medium: return .orange
        case .low: return .blue
        }
    }

    private var suggestionIcon: String {
        switch suggestion.type {
        case .blockTrackers: return "eye.trianglebadge.exclamationmark"
        case .blockNewDomain: return "globe.badge.chevron.backward"
        case .protectProcess: return "shield.lefthalf.filled"
        }
    }
}
