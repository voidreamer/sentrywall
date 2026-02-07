import SwiftUI

struct ConnectionTable: View {
    @Environment(ConnectionMonitorVM.self) private var vm
    @State private var ruleEditorRule: FirewallRule? = nil
    @State private var showRuleEditor = false

    var body: some View {
        @Bindable var vm = vm

        Table(of: Connection.self, selection: $vm.selectedConnectionId) {
            TableColumn("") { conn in
                VerdictBadge(verdict: conn.verdict)
            }
            .width(min: 24, ideal: 28, max: 32)

            TableColumn("Proto") { conn in
                Text(conn.connId.protocol.displayName)
                    .font(.system(.body, design: .monospaced))
            }
            .width(min: 40, ideal: 50, max: 60)

            TableColumn("State") { conn in
                Text(conn.state.displayName)
                    .foregroundStyle(conn.stateColor)
                    .font(.system(.body, design: .monospaced))
            }
            .width(min: 80, ideal: 100, max: 120)

            TableColumn("Process") { conn in
                Text("\(conn.process.name) (\(conn.process.pid))")
            }
            .width(min: 100, ideal: 150, max: 200)

            TableColumn("Local") { conn in
                Text(conn.connId.local_addr)
                    .font(.system(.body, design: .monospaced))
            }
            .width(min: 120, ideal: 160, max: 220)

            TableColumn("Remote") { conn in
                Text(conn.connId.remote_addr)
                    .font(.system(.body, design: .monospaced))
            }
            .width(min: 120, ideal: 160, max: 220)

            TableColumn("Hostname") { conn in
                Text(conn.hostname ?? "\u{2014}")
                    .foregroundStyle(conn.hostname != nil ? .primary : .secondary)
            }
            .width(min: 100, ideal: 180)

            TableColumn("Category") { conn in
                let category = DomainClassifier.shared.classify(conn.hostname)
                if category != .unknown {
                    DomainCategoryTag(category: category)
                }
            }
            .width(min: 60, ideal: 75, max: 90)

            TableColumn("Location") { conn in
                Text(conn.hasGeoLocation ? conn.locationLabel : "\u{2014}")
                    .foregroundStyle(conn.hasGeoLocation ? .primary : .secondary)
            }
            .width(min: 80, ideal: 120, max: 160)
        } rows: {
            ForEach(vm.selectedProcessConnections) { conn in
                TableRow(conn)
                    .contextMenu {
                        Button {
                            if let rule = vm.createRuleFromConnection(conn) {
                                ruleEditorRule = rule
                                showRuleEditor = true
                            }
                        } label: {
                            Label("Create Rule from Connection...", systemImage: "shield.lefthalf.filled")
                        }
                        Button {
                            vm.detailConnection = conn
                        } label: {
                            Label("Show Details", systemImage: "info.circle")
                        }
                        if conn.hasGeoLocation {
                            Divider()
                            Button {
                                vm.snapToConnection(conn)
                            } label: {
                                Label("Show on Map", systemImage: "map")
                            }
                        }
                    }
            }
        }
        .background {
            TableDoubleClickHandler {
                if let conn = vm.selectedConnection {
                    vm.detailConnection = conn
                }
            }
        }
        .sheet(isPresented: $showRuleEditor) {
            RuleEditorSheet(existingRule: ruleEditorRule)
                .environment(vm)
        }
    }
}

// MARK: - Verdict Badge

struct VerdictBadge: View {
    let verdict: Verdict?

    var body: some View {
        Group {
            switch verdict?.action {
            case .Allow:
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .help(verdict?.matched_rule_name ?? "Allowed")
            case .Deny:
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.red)
                    .help(verdict?.matched_rule_name ?? "Denied")
            case nil:
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green.opacity(0.4))
                    .help("Default: Allow")
            }
        }
        .font(.system(size: 13))
    }
}

// MARK: - NSTableView double-click hook

/// Walks the view hierarchy to find the underlying NSTableView and sets its doubleAction.
private struct TableDoubleClickHandler: NSViewRepresentable {
    let action: () -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        // Defer so the NSTableView is in the hierarchy
        DispatchQueue.main.async {
            installDoubleAction(on: view, context: context)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.action = action
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(action: action)
    }

    private func installDoubleAction(on view: NSView, context: Context) {
        guard let tableView = findTableView(in: view) else { return }
        tableView.doubleAction = #selector(Coordinator.onDoubleClick)
        tableView.target = context.coordinator
    }

    private func findTableView(in view: NSView) -> NSTableView? {
        // Walk up to the window, then search down for the NSTableView
        guard let root = view.window?.contentView else { return nil }
        return findTableViewInHierarchy(root)
    }

    private func findTableViewInHierarchy(_ view: NSView) -> NSTableView? {
        if let tv = view as? NSTableView { return tv }
        for subview in view.subviews {
            if let found = findTableViewInHierarchy(subview) { return found }
        }
        return nil
    }

    final class Coordinator: NSObject {
        var action: () -> Void

        init(action: @escaping () -> Void) {
            self.action = action
        }

        @objc func onDoubleClick() {
            action()
        }
    }
}
