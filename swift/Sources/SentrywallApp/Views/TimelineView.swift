import SwiftUI

struct TimelineView: View {
    @Environment(ConnectionMonitorVM.self) private var vm
    @State private var entries: [TimelineEntry] = []
    @State private var processFilter: String? = nil
    @State private var searchText: String = ""
    @State private var sinceFilter: TimelineRange = .lastHour

    enum TimelineRange: String, CaseIterable {
        case lastHour = "Last Hour"
        case today = "Today"
        case week = "This Week"
        case all = "All Time"

        var date: Date? {
            switch self {
            case .lastHour: return Date().addingTimeInterval(-3600)
            case .today: return Calendar.current.startOfDay(for: Date())
            case .week: return Calendar.current.date(byAdding: .day, value: -7, to: Date())
            case .all: return nil
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            filterBar
            Divider()
            timelineContent
        }
        .navigationTitle("Timeline")
        .frame(minWidth: 700, minHeight: 400)
        .onAppear { refresh() }
        .onChange(of: processFilter) { refresh() }
        .onChange(of: sinceFilter) { refresh() }
        .onChange(of: searchText) { refresh() }
    }

    // MARK: - Filter Bar

    private var filterBar: some View {
        HStack(spacing: 12) {
            Picker("Time", selection: $sinceFilter) {
                ForEach(TimelineRange.allCases, id: \.self) { range in
                    Text(range.rawValue).tag(range)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 400)

            if !processNames.isEmpty {
                Picker("Process", selection: $processFilter) {
                    Text("All Processes").tag(nil as String?)
                    Divider()
                    ForEach(processNames, id: \.self) { name in
                        Text(name).tag(name as String?)
                    }
                }
                .frame(maxWidth: 200)
            }

            Spacer()

            TextField("Search hostname...", text: $searchText)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 200)
        }
        .padding(12)
    }

    // MARK: - Content

    @ViewBuilder
    private var timelineContent: some View {
        if entries.isEmpty {
            ContentUnavailableView {
                Label("No Events", systemImage: "clock")
            } description: {
                Text("Connection events will appear here as they are recorded.")
            }
        } else {
            timelineList
        }
    }

    private var timelineList: some View {
        List(entries) { entry in
            TimelineRowView(entry: entry)
        }
    }

    private var processNames: [String] {
        Array(Set(vm.connections.map { $0.process.name })).sorted()
    }

    private func refresh() {
        entries = TimelineStore.shared.query(
            processName: processFilter,
            hostname: searchText.isEmpty ? nil : searchText,
            since: sinceFilter.date,
            limit: 500
        )
    }
}

// MARK: - Row View

private struct TimelineRowView: View {
    let entry: TimelineEntry

    var body: some View {
        HStack(spacing: 10) {
            Text(entry.timestamp, style: .time)
                .font(.caption.monospacedDigit())
                .frame(width: 70, alignment: .leading)

            Text(entry.type.uppercased())
                .font(.caption2.bold())
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(typeColor.opacity(0.15))
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .frame(width: 80, alignment: .leading)

            Image(systemName: "app.fill")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Text(entry.process)
                .lineLimit(1)
                .frame(minWidth: 100, alignment: .leading)

            Text(entry.hostname ?? entry.remoteAddr)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(minWidth: 120, alignment: .leading)
                .foregroundStyle(.secondary)

            Text(entry.category)
                .font(.caption2)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(categoryColor.opacity(0.15))
                .clipShape(RoundedRectangle(cornerRadius: 4))

            Spacer()

            if let verdict = entry.verdict {
                Text(verdict.uppercased())
                    .font(.caption2.bold())
                    .foregroundStyle(verdict == "denied" ? .red : .green)
            }

            Text(entry.protocolName)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }

    private var typeColor: Color {
        switch entry.type {
        case "opened": return .green
        case "closed": return .red
        case "stateChanged": return .orange
        default: return .gray
        }
    }

    private var categoryColor: Color {
        switch entry.category {
        case "Tracker": return .red
        case "Ad": return .orange
        case "Analytics": return .yellow
        case "CDN": return .blue
        case "Social": return .pink
        case "Cloud": return .cyan
        case "System": return .gray
        default: return .secondary
        }
    }
}
