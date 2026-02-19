import SwiftUI

struct RuleEditorSheet: View {
    @Environment(ConnectionMonitorVM.self) private var vm
    @Environment(\.dismiss) private var dismiss

    let existingRule: FirewallRule?
    var prefillProcessName: String? = nil
    var prefillAction: RuleAction? = nil

    @State private var name: String = ""
    @State private var action: RuleAction = .Deny
    @State private var processPattern: String = ""
    @State private var hostPattern: String = ""
    @State private var portText: String = ""
    @State private var protocolFilter: ProtocolFilter = .any
    @State private var ruleDuration: RuleDuration = .permanent

    private enum Field { case name }
    @FocusState private var focusedField: Field?

    private var isEditing: Bool { existingRule != nil }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section("General") {
                    TextField("Rule name", text: $name)
                        .focused($focusedField, equals: .name)
                    Picker("Action", selection: $action) {
                        Text("Allow").tag(RuleAction.Allow)
                        Text("Deny").tag(RuleAction.Deny)
                    }
                    .pickerStyle(.segmented)
                }

                Section("Criteria") {
                    TextField("Process name (glob, e.g. Safari or mDNS*)", text: $processPattern)
                    TextField("Remote host (hostname, IP, CIDR, or country code e.g. CN)", text: $hostPattern)
                    TextField("Port (e.g. 443 or 80-443)", text: $portText)
                    Picker("Protocol", selection: $protocolFilter) {
                        Text("Any").tag(ProtocolFilter.any)
                        Text("TCP").tag(ProtocolFilter.tcp)
                        Text("UDP").tag(ProtocolFilter.udp)
                    }
                }

                Section("Duration") {
                    Picker("Expires", selection: $ruleDuration) {
                        ForEach(RuleDuration.allCases, id: \.self) { duration in
                            Text(duration.rawValue).tag(duration)
                        }
                    }
                    .pickerStyle(.segmented)
                    if ruleDuration != .permanent {
                        Text("Rule will auto-expire after \(ruleDuration.rawValue)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .formStyle(.grouped)

            Divider()

            HStack {
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button(isEditing ? "Save" : "Add Rule") {
                    saveRule()
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(name.isEmpty)
            }
            .padding(16)
        }
        .frame(width: 450, height: 440)
        .onAppear {
            if let rule = existingRule {
                populateFromRule(rule)
            } else if let processName = prefillProcessName {
                processPattern = processName
                if let prefillAction {
                    action = prefillAction
                    name = "\(prefillAction) \(processName)"
                } else {
                    name = processName
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                focusedField = .name
            }
        }
    }

    private func populateFromRule(_ rule: FirewallRule) {
        name = rule.name
        action = rule.action
        protocolFilter = rule.protocol

        switch rule.process {
        case .any: processPattern = ""
        case .name(let p): processPattern = p
        case .path(let p): processPattern = p
        }

        switch rule.remote_host {
        case .any: hostPattern = ""
        case .hostname(let h): hostPattern = h
        case .ip(let ip): hostPattern = ip
        case .cidr(let c): hostPattern = c
        case .country(let code): hostPattern = code
        }

        switch rule.remote_port {
        case .any: portText = ""
        case .exact(let p): portText = "\(p)"
        case .range(let s, let e): portText = "\(s)-\(e)"
        }
    }

    private func saveRule() {
        let process: ProcessMatcher = processPattern.isEmpty ? .any : .name(processPattern)
        let host: HostMatcher = parseHost(hostPattern)
        let port: PortMatcher = parsePort(portText)

        if let existing = existingRule {
            // Update existing rule
            var updated = existing
            updated.name = name
            updated.action = action
            updated.process = process
            updated.remote_host = host
            updated.remote_port = port
            updated.protocol = protocolFilter
            updated.expires_at = ruleDuration.expiresAt
            if let json = try? JSONEncoder().encode(updated),
               let jsonStr = String(data: json, encoding: .utf8) {
                vm.updateRule(jsonStr)
            }
        } else {
            // Build a new rule JSON matching Rust's Rule struct
            let id = UUID().uuidString
            let now = ConnectionMonitorVM.iso8601Formatter.string(from: Date())
            let newRule = FirewallRule(
                id: id,
                name: name,
                enabled: true,
                action: action,
                process: process,
                remote_host: host,
                remote_port: port,
                protocol: protocolFilter,
                created_at: now,
                notes: nil,
                expires_at: ruleDuration.expiresAt
            )
            if let json = try? JSONEncoder().encode(newRule),
               let jsonStr = String(data: json, encoding: .utf8) {
                vm.addRule(jsonStr)
            }
        }
    }

    private func parseHost(_ text: String) -> HostMatcher {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return .any }
        // 2-letter country code (e.g. "CN", "RU", "US")
        if trimmed.count == 2 && trimmed.allSatisfy({ $0.isLetter }) {
            return .country(trimmed.uppercased())
        }
        if trimmed.contains("/") { return .cidr(trimmed) }
        // Check if it looks like an IP address
        if trimmed.allSatisfy({ $0.isNumber || $0 == "." || $0 == ":" }) {
            return .ip(trimmed)
        }
        return .hostname(trimmed)
    }

    private func parsePort(_ text: String) -> PortMatcher {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return .any }
        if trimmed.contains("-") {
            let parts = trimmed.split(separator: "-")
            if parts.count == 2,
               let start = UInt16(parts[0]),
               let end = UInt16(parts[1]) {
                return .range(start, end)
            }
        }
        if let port = UInt16(trimmed) {
            return .exact(port)
        }
        return .any
    }
}
