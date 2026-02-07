import SwiftUI

struct BlocklistSubscriptionsView: View {
    @State private var manager = BlocklistManager.shared
    @State private var showAddSheet = false

    var body: some View {
        VStack(spacing: 0) {
            if manager.subscriptions.isEmpty {
                ContentUnavailableView {
                    Label("No Subscriptions", systemImage: "list.bullet.clipboard")
                } description: {
                    Text("Subscribe to remote domain lists to automatically block known trackers, ads, and malware domains.")
                } actions: {
                    Button("Add Subscription") { showAddSheet = true }
                }
            } else {
                List {
                    ForEach(manager.subscriptions) { sub in
                        HStack {
                            Toggle("", isOn: Binding(
                                get: { sub.enabled },
                                set: { _ in manager.toggleSubscription(id: sub.id) }
                            ))
                            .toggleStyle(.switch)
                            .labelsHidden()

                            VStack(alignment: .leading, spacing: 2) {
                                Text(sub.name)
                                    .font(.body)
                                HStack(spacing: 8) {
                                    Text(sub.category.label)
                                        .font(.caption2)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(sub.category.color.opacity(0.15))
                                        .clipShape(RoundedRectangle(cornerRadius: 4))

                                    Text("\(sub.domainCount) domains")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)

                                    if let updated = sub.lastUpdated {
                                        Text("Updated \(updated, style: .relative) ago")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }

                            Spacer()

                            Button(role: .destructive) {
                                manager.removeSubscription(id: sub.id)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.red)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }

            Divider()

            HStack {
                if manager.isRefreshing {
                    ProgressView()
                        .controlSize(.small)
                    Text("Refreshing...")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button("Refresh All") {
                    Task { await manager.refreshAll() }
                }
                .disabled(manager.isRefreshing || manager.subscriptions.isEmpty)

                Button("Add Subscription") { showAddSheet = true }
            }
            .padding(12)
        }
        .sheet(isPresented: $showAddSheet) {
            AddBlocklistSheet()
        }
        .navigationTitle("Blocklist Subscriptions")
        .frame(minWidth: 500, minHeight: 300)
    }
}

struct AddBlocklistSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var urlString = ""
    @State private var category: DomainCategory = .tracker
    @State private var showPresets = true

    private let categories: [DomainCategory] = [.tracker, .ad, .analytics]

    var body: some View {
        VStack(spacing: 16) {
            Text("Add Blocklist Subscription")
                .font(.headline)

            if showPresets {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Presets")
                        .font(.subheadline.bold())
                        .foregroundStyle(.secondary)

                    ForEach(BlocklistManager.presets, id: \.url) { preset in
                        Button {
                            name = preset.name
                            urlString = preset.url
                            category = preset.category
                            showPresets = false
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(preset.name)
                                    Text(preset.category.label)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .foregroundStyle(.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(8)
                        .background(.quaternary)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    }

                    Divider()
                    Button("Custom URL...") { showPresets = false }
                }
            } else {
                Form {
                    TextField("Name", text: $name)
                    TextField("URL", text: $urlString)
                    Picker("Category", selection: $category) {
                        ForEach(categories, id: \.self) { cat in
                            Text(cat.label).tag(cat)
                        }
                    }
                }
            }

            HStack {
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Add") {
                    guard let url = URL(string: urlString), !name.isEmpty else { return }
                    BlocklistManager.shared.addSubscription(name: name, url: url, category: category)
                    Task { await BlocklistManager.shared.refreshAll() }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(name.isEmpty || urlString.isEmpty)
            }
        }
        .padding(24)
        .frame(minWidth: 400)
    }
}
