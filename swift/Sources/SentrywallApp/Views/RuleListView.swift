import SwiftUI

struct RuleListView: View {
    @Environment(ConnectionMonitorVM.self) private var vm
    @State private var showEditor = false
    @State private var editingRule: FirewallRule? = nil
    @State private var selectedRuleId: String? = nil
    @State private var importConfirmation: ImportConfirmation? = nil

    struct ImportConfirmation: Identifiable {
        let id = UUID()
        let rules: [FirewallRule]
        let newCount: Int
        let skipCount: Int
    }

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
            ToolbarItem(placement: .automatic) {
                Button {
                    exportRules()
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                .help("Export rules")
                .disabled(vm.rules.isEmpty)
            }
            ToolbarItem(placement: .automatic) {
                Button {
                    importRules()
                } label: {
                    Image(systemName: "square.and.arrow.down")
                }
                .help("Import rules")
            }
        }
        .onDeleteCommand {
            deleteSelectedRule()
        }
        .sheet(isPresented: $showEditor) {
            RuleEditorSheet(existingRule: editingRule)
                .environment(vm)
        }
        .sheet(item: $importConfirmation) { confirmation in
            VStack(spacing: 16) {
                Text("Import Rules")
                    .font(.headline)
                Text("\(confirmation.newCount) new rules will be added.\n\(confirmation.skipCount) duplicates will be skipped.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                HStack {
                    Button("Cancel") {
                        importConfirmation = nil
                    }
                    .keyboardShortcut(.cancelAction)
                    Button("Import") {
                        vm.importRules(confirmation.rules)
                        importConfirmation = nil
                    }
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding(24)
            .frame(minWidth: 300)
        }
        .navigationTitle("Rules")
        .frame(minWidth: 500, minHeight: 300)
    }

    private func deleteSelectedRule() {
        guard let id = selectedRuleId else { return }
        vm.removeRule(id: id)
        selectedRuleId = nil
    }

    private func exportRules() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "sentrywall-rules.sentryrules"
        panel.title = "Export Rules"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try RuleExporter.exportRules(vm.rules, to: url)
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    private func importRules() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.title = "Import Rules"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let imported = try RuleExporter.importRules(from: url)
            let existingNames = Set(vm.rules.map { $0.name })
            let newRules = imported.filter { !existingNames.contains($0.name) }
            let skipCount = imported.count - newRules.count
            importConfirmation = ImportConfirmation(
                rules: newRules,
                newCount: newRules.count,
                skipCount: skipCount
            )
        } catch {
            NSAlert(error: error).runModal()
        }
    }
}
