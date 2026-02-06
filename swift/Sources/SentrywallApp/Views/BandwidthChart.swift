import SwiftUI

struct BandwidthChart: View {
    let samples: [BandwidthSample]

    private let barCount = 300
    private let downloadColor = Color.blue
    private let uploadColor = Color.pink

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            // Scale label
            Text(scaleLabel)
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(.secondary)

            Canvas { context, size in
                let barWidth = size.width / CGFloat(barCount)
                let maxRate = maxVisibleRate

                guard maxRate > 0 else { return }

                // Draw bars right-aligned (most recent on the right)
                let startIndex = max(0, samples.count - barCount)
                let visibleSamples = Array(samples[startIndex...])

                for (i, sample) in visibleSamples.enumerated() {
                    let x = size.width - CGFloat(visibleSamples.count - i) * barWidth

                    // Download bar (bottom-up, blue)
                    let dlHeight = CGFloat(sample.rate_in) / CGFloat(maxRate) * size.height
                    let dlRect = CGRect(
                        x: x,
                        y: size.height - dlHeight,
                        width: max(barWidth - 0.5, 0.5),
                        height: dlHeight
                    )
                    context.fill(Path(dlRect), with: .color(downloadColor.opacity(0.8)))

                    // Upload bar (top-down, pink)
                    let ulHeight = CGFloat(sample.rate_out) / CGFloat(maxRate) * size.height
                    let ulRect = CGRect(
                        x: x,
                        y: 0,
                        width: max(barWidth - 0.5, 0.5),
                        height: ulHeight
                    )
                    context.fill(Path(ulRect), with: .color(uploadColor.opacity(0.8)))
                }
            }
            .frame(height: 60)
            .background(Color(nsColor: .controlBackgroundColor).opacity(0.3))
            .clipShape(RoundedRectangle(cornerRadius: 4))

            // Time labels
            HStack {
                Text("5 min ago")
                Spacer()
                Text("now")
            }
            .font(.system(size: 9))
            .foregroundStyle(.tertiary)
        }
    }

    private var maxVisibleRate: UInt64 {
        let startIndex = max(0, samples.count - barCount)
        guard startIndex < samples.count else { return 1 }
        let visible = samples[startIndex...]
        let maxDl = visible.map(\.rate_in).max() ?? 0
        let maxUl = visible.map(\.rate_out).max() ?? 0
        return max(maxDl, maxUl, 1024) // minimum 1 KB scale
    }

    private var scaleLabel: String {
        let rate = maxVisibleRate
        if rate >= 1_000_000_000 {
            return String(format: "%.1f GB/s", Double(rate) / 1_000_000_000)
        } else if rate >= 1_000_000 {
            return String(format: "%.1f MB/s", Double(rate) / 1_000_000)
        } else if rate >= 1_000 {
            return String(format: "%.0f KB/s", Double(rate) / 1_000)
        } else {
            return "\(rate) B/s"
        }
    }
}
