import SwiftUI

struct EventLogPanel: View {
    @Environment(ConnectionMonitorVM.self) private var vm

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Event Log")
                    .font(.headline)
                Spacer()
                Text("\(vm.events.count) events")
                    .foregroundStyle(.secondary)
                    .font(.caption)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.bar)

            Divider()

            List(vm.events) { event in
                HStack(spacing: 8) {
                    eventIcon(event)
                    Text(event.summary)
                        .font(.system(.caption, design: .monospaced))
                        .lineLimit(1)
                    Spacer()
                    Text(formatTimestamp(event.timestampString))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .listRowSeparator(.hidden)
                .padding(.vertical, 1)
            }
            .listStyle(.plain)
        }
    }

    @ViewBuilder
    private func eventIcon(_ event: ConnectionEvent) -> some View {
        switch event {
        case .opened:
            Image(systemName: "plus.circle.fill")
                .foregroundStyle(.green)
                .font(.caption)
        case .closed:
            Image(systemName: "minus.circle.fill")
                .foregroundStyle(.red)
                .font(.caption)
        case .stateChanged:
            Image(systemName: "arrow.triangle.2.circlepath")
                .foregroundStyle(.orange)
                .font(.caption)
        }
    }

    private func formatTimestamp(_ ts: String) -> String {
        // Show just time portion — timestamps are ISO-like from chrono
        // e.g. "2025-01-15T14:30:00.123-05:00" -> "14:30:00"
        if let tIndex = ts.firstIndex(of: "T") {
            let timeStart = ts.index(after: tIndex)
            let timeStr = String(ts[timeStart...])
            // Take up to the dot for seconds
            if let dotIndex = timeStr.firstIndex(of: ".") {
                return String(timeStr[..<dotIndex])
            }
            return String(timeStr.prefix(8))
        }
        return ts
    }
}
