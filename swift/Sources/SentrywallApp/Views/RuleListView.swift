import SwiftUI

struct RuleListView: View {
    @Environment(ConnectionMonitorVM.self) private var vm
    @State private var showEditor = false
    @State private var editingRule: FirewallRule? = nil
    @State private var selectedRuleId: String? = nil

    var body: some View {
        VStack(spacing: 0) {
            if vm.rules.isEmpty {
                ContentUnavailableView {
                    Label("No Rules", systemImage: "shield.slash")
                } description: {
                    Text("Add rules to allow or deny connections.\nConnections not matching any rule are allowed by default.")
                }
            } else {
                List(selection: $selectedRuleId) {
                    ForEach(vm.rules) { rule in
                        RuleRowView(rule: rule) {
                            vm.toggleRule(id: rule.id)
                        }
                        .tag(rule.id)
                        .contextMenu {
                            Button {
                                editingRule = rule
                                showEditor = true
                            } label: {
                                Label("Edit...", systemImage: "pencil")
                            }
                            Divider()
                            Button(role: .destructive) {
                                vm.removeRule(id: rule.id)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                    .onMove { source, destination in
                        guard let from = source.first else { return }
                        let to = destination > from ? destination - 1 : destination
                        vm.reorderRule(from: from, to: to)
                    }
                }
            }

            Divider()

            HStack {
                Text("Default policy: Allow")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(vm.rules.count) rules")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    editingRule = nil
                    showEditor = true
                } label: {
                    Image(systemName: "plus")
                }
                .help("Add rule")
            }
            ToolbarItem(placement: .destructiveAction) {
                Button {
                    deleteSelectedRule()
                } label: {
                    Image(systemName: "trash")
                }
                .help("Delete selected rule")
                .disabled(selectedRuleId == nil)
            }
        }
        .onDeleteCommand {
            deleteSelectedRule()
        }
        .sheet(isPresented: $showEditor) {
            RuleEditorSheet(existingRule: editingRule)
                .environment(vm)
        }
        .navigationTitle("Rules")
        .frame(minWidth: 500, minHeight: 300)
    }

    private func deleteSelectedRule() {
        guard let id = selectedRuleId else { return }
        vm.removeRule(id: id)
        selectedRuleId = nil
    }
}
