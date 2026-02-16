import SwiftUI

struct ProcessSidebar: View {
    @Environment(ConnectionMonitorVM.self) private var vm
    @State private var ruleEditorProcessName: String? = nil
    @State private var showRuleEditor: Bool = false
    @State private var expandedProcesses: Set<String> = []
    @State private var selectedDomain: DomainKey? = nil

    /// Key for tracking domain-level sub-selection
    private struct DomainKey: Hashable {
        let process: String
        let domain: String
    }

    var body: some View {
        @Bindable var vm = vm

        let groups = vm.processGroupsDetailed
        let pinned = groups.filter { $0.pinned }
        let unpinned = groups.filter { !$0.pinned }

        List(selection: $vm.selectedProcessName) {
            // All Connections
            Section("All Connections (\(vm.filteredConnections.count))") {
                Label {
                    HStack {
                        Text("All Processes")
                        Spacer()
                        Text("\(vm.filteredConnections.count)")
                            .foregroundStyle(.secondary)
                            .font(.caption)
                    }
                } icon: {
                    Image(systemName: "globe")
                }
                .tag(nil as String?)
            }

            // Pinned
            if !pinned.isEmpty {
                Section("Pinned") {
                    ForEach(pinned) { group in
                        processDisclosureGroup(group)
                    }
                }
            }

            // Processes
            Section("Processes") {
                ForEach(unpinned) { group in
                    processDisclosureGroup(group)
                }
            }
        }
        .listStyle(.sidebar)
        .navigationSplitViewColumnWidth(min: 180, ideal: 240, max: 320)
        .onChange(of: vm.selectedProcessName) { _, newValue in
            // Sync sidebar selection when native List selection changes
            if let name = newValue {
                vm.sidebarSelection = .process(name)
            } else {
                vm.sidebarSelection = .all
            }
            selectedDomain = nil
            // Snap map to the selected process's annotations
            vm.snapToSelectedProcess()
        }
        .sheet(isPresented: $showRuleEditor) {
            if let processName = ruleEditorProcessName {
                RuleEditorSheet(existingRule: nil, prefillProcessName: processName, prefillAction: .Deny)
                    .environment(vm)
            }
        }
    }

    // MARK: - Process Disclosure Group

    private func processDisclosureGroup(_ group: ConnectionMonitorVM.ProcessGroup) -> some View {
        DisclosureGroup(
            isExpanded: Binding(
                get: { expandedProcesses.contains(group.name) },
                set: { isExpanded in
                    if isExpanded {
                        expandedProcesses.insert(group.name)
                    } else {
                        expandedProcesses.remove(group.name)
                    }
                }
            )
        ) {
            // Domain sub-rows
            let displayDomains = Array(group.domains.prefix(10))
            let remaining = group.domains.count - displayDomains.count

            ForEach(displayDomains) { domainGroup in
                domainRow(domainGroup, processName: group.name, childCount: group.childProcessNames.count)
            }

            if remaining > 0 {
                Text("\(remaining) more...")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 28)
            }
        } label: {
            processRowLabel(group)
        }
        .tag(group.name as String?)
        .contextMenu {
            processContextMenu(group)
        }
    }

    // MARK: - Process Row Label

    private func processRowLabel(_ group: ConnectionMonitorVM.ProcessGroup) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(group.name)
                        .lineLimit(1)
                    Spacer()

                    // Category summary badges
                    let categories = categorySummary(for: group)
                    if !categories.isEmpty {
                        HStack(spacing: 2) {
                            ForEach(categories, id: \.category) { item in
                                Circle()
                                    .fill(item.category.color)
                                    .frame(width: 6, height: 6)
                                    .help("\(item.count) \(item.category.label)")
                            }
                        }
                    }

                    Text("\(group.connectionCount)")
                        .foregroundStyle(.secondary)
                        .font(.caption)
                }

                // Per-process bandwidth
                if let bw = PerAppBandwidth.shared.formattedBandwidth(for: group.name) {
                    Text(bw)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
        } icon: {
            if group.pinned {
                Image(systemName: "pin.fill")
                    .foregroundStyle(.orange)
            } else {
                AppIconCache.shared.swiftUIIcon(for: group.exePath, size: 16)
            }
        }
    }

    // MARK: - Domain Row

    private func domainRow(_ domainGroup: ConnectionMonitorVM.DomainGroup, processName: String, childCount: Int) -> some View {
        HStack(spacing: 6) {
            DomainCategoryTag(category: domainGroup.category)

            Text(domainGroup.domain)
                .font(.system(size: 11))
                .lineLimit(1)
                .truncationMode(.middle)

            Spacer()

            // Deny toggle button
            Button {
                vm.quickToggleRule(process: processName, childCount: childCount, domain: domainGroup.domain, action: .Deny)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(domainGroup.hasDenyRule ? .red : .secondary.opacity(0.4))
            }
            .buttonStyle(.plain)
            .help(domainGroup.hasDenyRule ? "Remove deny rule" : "Deny \(domainGroup.domain)")

            // Allow toggle button
            Button {
                vm.quickToggleRule(process: processName, childCount: childCount, domain: domainGroup.domain, action: .Allow)
            } label: {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(domainGroup.hasAllowRule ? .green : .secondary.opacity(0.4))
            }
            .buttonStyle(.plain)
            .help(domainGroup.hasAllowRule ? "Remove allow rule" : "Allow \(domainGroup.domain)")

            Text("\(domainGroup.connectionCount)")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.secondary)
        }
        .padding(.leading, 8)
        .padding(.vertical, 1)
        .background(
            selectedDomain == DomainKey(process: processName, domain: domainGroup.domain)
                ? RoundedRectangle(cornerRadius: 4).fill(.selection).opacity(0.5)
                : nil
        )
        .contentShape(Rectangle())
        .onTapGesture {
            let key = DomainKey(process: processName, domain: domainGroup.domain)
            if selectedDomain == key {
                // Deselect domain, stay on process
                selectedDomain = nil
                vm.sidebarSelection = .process(processName)
            } else {
                selectedDomain = key
                vm.selectedProcessName = processName
                vm.sidebarSelection = .domain(process: processName, domain: domainGroup.domain)
            }
        }
    }

    // MARK: - Context Menu

    @ViewBuilder
    private func processContextMenu(_ group: ConnectionMonitorVM.ProcessGroup) -> some View {
        if group.pinned {
            Button {
                vm.unpinProcess(group.name)
            } label: {
                Label("Unpin", systemImage: "pin.slash")
            }
        } else {
            Button {
                vm.pinProcess(group.name)
            } label: {
                Label("Pin", systemImage: "pin.fill")
            }
        }
        Divider()
        Button {
            // Use glob pattern to match all child processes of this app
            ruleEditorProcessName = group.childProcessNames.count > 1 ? "\(group.name)*" : group.name
            showRuleEditor = true
        } label: {
            Label("Create Deny Rule for \(group.name)...", systemImage: "hand.raised")
        }
    }

    // MARK: - Helpers

    private func categorySummary(for group: ConnectionMonitorVM.ProcessGroup) -> [(category: DomainCategory, count: Int)] {
        var counts: [DomainCategory: Int] = [:]
        for domain in group.domains {
            if domain.category.isPrivacyConcern {
                counts[domain.category, default: 0] += domain.connectionCount
            }
        }
        return counts.sorted { $0.value > $1.value }.map { (category: $0.key, count: $0.value) }
    }
}
