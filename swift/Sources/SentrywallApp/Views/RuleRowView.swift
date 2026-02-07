import SwiftUI

struct RuleRowView: View {
    let rule: FirewallRule
    let onToggle: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Toggle("", isOn: Binding(
                get: { rule.enabled },
                set: { _ in onToggle() }
            ))
            .toggleStyle(.switch)
            .controlSize(.small)
            .labelsHidden()

            Text(rule.action == .Allow ? "ALLOW" : "DENY")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(rule.action == .Allow ? .green : .red)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    (rule.action == .Allow ? Color.green : Color.red).opacity(0.15),
                    in: RoundedRectangle(cornerRadius: 4)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(rule.name)
                    .fontWeight(.medium)
                Text(rule.criteriaSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .opacity(rule.enabled ? 1.0 : 0.5)
    }
}
