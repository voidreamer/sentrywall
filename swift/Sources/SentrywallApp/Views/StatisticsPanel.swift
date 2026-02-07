import SwiftUI

struct StatisticsPanel: View {
    @Environment(ConnectionMonitorVM.self) private var vm

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Summary
                summarySection

                Divider()

                // Privacy Breakdown
                privacyBreakdownSection

                Divider()

                // Top Processes
                topProcessesSection

                Divider()

                // Top Domains
                topDomainsSection

                Divider()

                // Top Processes by Bandwidth
                topBandwidthSection

                Divider()

                // Bandwidth
                bandwidthSection
            }
            .padding()
        }
        .frame(minWidth: 260, idealWidth: 280)
    }

    // MARK: - Summary

    private var summarySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Summary")
                .font(.headline)

            LazyVGrid(columns: [
                GridItem(.flexible()),
                GridItem(.flexible()),
            ], spacing: 8) {
                StatCard(label: "Processes", value: "\(vm.uniqueProcessCount)", icon: "app.fill", color: .blue)
                StatCard(label: "Domains", value: "\(vm.uniqueDomainCount)", icon: "globe", color: .green)
                StatCard(label: "Connections", value: "\(vm.totalCount)", icon: "link", color: .purple)
                StatCard(label: "Denied", value: "\(vm.deniedCount)", icon: "hand.raised", color: .red)
            }
        }
    }

    // MARK: - Privacy Breakdown

    private var privacyBreakdownSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Privacy Breakdown")
                .font(.headline)

            let breakdown = vm.categoryBreakdown
            let total = max(1, breakdown.reduce(0) { $0 + $1.count })

            ForEach(breakdown, id: \.category) { item in
                HStack(spacing: 8) {
                    Image(systemName: item.category.icon)
                        .font(.system(size: 11))
                        .foregroundStyle(item.category.color)
                        .frame(width: 16)

                    Text(item.category.label)
                        .font(.system(size: 12))
                        .frame(width: 60, alignment: .leading)

                    GeometryReader { geo in
                        RoundedRectangle(cornerRadius: 3)
                            .fill(item.category.color.opacity(0.6))
                            .frame(width: geo.size.width * CGFloat(item.count) / CGFloat(total))
                    }
                    .frame(height: 8)

                    Text("\(item.count)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(width: 32, alignment: .trailing)
                }
            }

            if breakdown.isEmpty {
                Text("No connections")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Top Processes

    private var topProcessesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Top Processes")
                .font(.headline)

            let topProcesses = Array(vm.recentActivity.prefix(5))
            ForEach(topProcesses, id: \.name) { entry in
                HStack(spacing: 8) {
                    AppIconCache.shared.swiftUIIcon(
                        for: vm.connections.first(where: { $0.process.name == entry.name })?.process.exe_path,
                        size: 16
                    )

                    Text(entry.name)
                        .font(.system(size: 12))
                        .lineLimit(1)

                    Spacer()

                    Text("\(entry.count)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }

            if topProcesses.isEmpty {
                Text("No active processes")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Top Domains

    private var topDomainsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Top Domains")
                .font(.headline)

            ForEach(vm.topDomains.prefix(8), id: \.domain) { entry in
                HStack(spacing: 8) {
                    DomainCategoryTag(category: entry.category)

                    Text(entry.domain)
                        .font(.system(size: 12))
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Spacer()

                    Text("\(entry.count)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }

            if vm.topDomains.isEmpty {
                Text("No domains resolved")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Top Bandwidth

    private var topBandwidthSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Top by Bandwidth")
                .font(.headline)

            let topBw = PerAppBandwidth.shared.topProcessesByBandwidth()
            ForEach(topBw, id: \.name) { entry in
                HStack(spacing: 8) {
                    AppIconCache.shared.swiftUIIcon(
                        for: vm.connections.first(where: { $0.process.name == entry.name })?.process.exe_path,
                        size: 16
                    )

                    Text(entry.name)
                        .font(.system(size: 12))
                        .lineLimit(1)

                    Spacer()

                    Text("\u{2193}\(ConnectionMonitorVM.formatBytes(entry.rx))")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.blue)

                    Text("\u{2191}\(ConnectionMonitorVM.formatBytes(entry.tx))")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.pink)
                }
            }

            if topBw.isEmpty {
                Text("No bandwidth data")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Bandwidth

    private var bandwidthSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Bandwidth")
                .font(.headline)

            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Label(vm.formattedDownSpeed, systemImage: "arrow.down")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.blue)
                    Text("Current")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Label(vm.formattedUpSpeed, systemImage: "arrow.up")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.pink)
                    Text("Current")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(vm.formattedTotalIn)
                        .font(.system(size: 12, weight: .medium))
                    Text("Total Received")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(vm.formattedTotalOut)
                        .font(.system(size: 12, weight: .medium))
                    Text("Total Sent")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

// MARK: - Stat Card

private struct StatCard: View {
    let label: String
    let value: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 14))
                .foregroundStyle(color)
            Text(value)
                .font(.system(size: 16, weight: .bold, design: .monospaced))
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(color.opacity(0.06))
        )
    }
}

// MARK: - Domain Category Tag (reusable)

struct DomainCategoryTag: View {
    let category: DomainCategory

    var body: some View {
        Text(category.label)
            .font(.system(size: 9, weight: .medium))
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 3)
                    .fill(category.color.opacity(0.15))
            )
            .foregroundStyle(category.color)
    }
}
