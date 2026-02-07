import SwiftUI

struct BandwidthChart: View {
    let samples: [BandwidthSample]
    var currentRateIn: UInt64 = 0
    var currentRateOut: UInt64 = 0

    private let barCount = 120
    private let downloadColor = Color.blue
    private let uploadColor = Color.pink

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ZStack(alignment: .bottom) {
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
                .frame(height: 70)
                .background(Color(nsColor: .controlBackgroundColor).opacity(0.3))
                .clipShape(RoundedRectangle(cornerRadius: 4))

                // Rate badge overlays
                HStack {
                    rateBadge(label: "\u{2193} \(formatRate(currentRateIn))", color: downloadColor)
                    Spacer()
                    rateBadge(label: "\u{2191} \(formatRate(currentRateOut))", color: uploadColor)
                }
                .padding(.horizontal, 4)
                .padding(.bottom, 4)
            }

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

    private func rateBadge(label: String, color: Color) -> some View {
        Text(label)
            .font(.system(size: 9, weight: .medium, design: .monospaced))
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(
                Capsule()
                    .fill(color.opacity(0.85))
            )
            .foregroundStyle(.white)
    }

    private var maxVisibleRate: UInt64 {
        let startIndex = max(0, samples.count - barCount)
        guard startIndex < samples.count else { return 1 }
        let visible = samples[startIndex...]
        let maxDl = visible.map(\.rate_in).max() ?? 0
        let maxUl = visible.map(\.rate_out).max() ?? 0
        return max(maxDl, maxUl, 1024) // minimum 1 KB scale
    }

    private func formatRate(_ bytesPerSec: UInt64) -> String {
        let value = Double(bytesPerSec)
        if value >= 1_000_000_000 {
            return String(format: "%.1f GB/s", value / 1_000_000_000)
        } else if value >= 1_000_000 {
            return String(format: "%.1f MB/s", value / 1_000_000)
        } else if value >= 1_000 {
            return String(format: "%.0f KB/s", value / 1_000)
        } else {
            return String(format: "%.0f B/s", value)
        }
    }
}
