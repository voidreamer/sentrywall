import SwiftUI

struct MenuBarView: View {
    @Environment(ConnectionMonitorVM.self) private var vm

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header: status + pause button
            HStack {
                Circle()
                    .fill(vm.isPaused ? Color.yellow : Color.green)
                    .frame(width: 8, height: 8)
                Text(vm.isPaused ? "Paused" : "Monitoring")
                    .font(.headline)
                Spacer()
                Button {
                    vm.togglePause()
                } label: {
                    Image(systemName: vm.isPaused ? "play.fill" : "pause.fill")
                        .font(.system(size: 14))
                }
                .buttonStyle(.plain)
            }

            // Current speed
            HStack(spacing: 16) {
                Label(vm.formattedDownSpeed, systemImage: "arrow.down")
                    .foregroundStyle(.blue)
                Label(vm.formattedUpSpeed, systemImage: "arrow.up")
                    .foregroundStyle(.pink)
            }
            .font(.system(size: 13, weight: .medium, design: .monospaced))

            // Bandwidth chart
            BandwidthChart(samples: vm.bandwidthHistory)

            // Legend
            HStack(spacing: 12) {
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.blue.opacity(0.8))
                        .frame(width: 10, height: 10)
                    Text("Download")
                }
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.pink.opacity(0.8))
                        .frame(width: 10, height: 10)
                    Text("Upload")
                }
            }
            .font(.system(size: 10))
            .foregroundStyle(.secondary)

            Divider()

            // Recent network activity
            if !vm.recentActivity.isEmpty {
                Text("Recent Network Activity")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                ForEach(vm.recentActivity, id: \.name) { entry in
                    HStack {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 6, height: 6)
                        Text(entry.name)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Text("\(entry.count)")
                            .foregroundStyle(.secondary)
                            .font(.system(.body, design: .monospaced))
                    }
                    .font(.system(size: 12))
                }

                Divider()
            }

            // Connection summary
            Text("\(vm.totalCount) connections (\(vm.tcpCount)T/\(vm.udpCount)U)")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            Divider()

            // Quit
            Button("Quit") {
                vm.stopMonitor()
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
        .padding(12)
        .frame(width: 280)
    }
}
