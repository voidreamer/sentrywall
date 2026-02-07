import MapKit
import SwiftUI

struct ConnectionMapView: View {
    @Environment(ConnectionMonitorVM.self) private var vm

    var body: some View {
        @Bindable var vm = vm

        let annotations = vm.geoAnnotations

        Map(position: $vm.mapCameraPosition) {
            ForEach(annotations) { annotation in
                Annotation(annotation.label, coordinate: annotation.coordinate) {
                    MapAnnotationView(
                        annotation: annotation,
                        isSelected: vm.selectedGeoAnnotationId == annotation.id
                    )
                    .onTapGesture {
                        if vm.selectedGeoAnnotationId == annotation.id {
                            vm.selectedGeoAnnotationId = nil
                        } else {
                            vm.snapToAnnotation(annotation)
                        }
                    }
                }
            }
        }
        .mapStyle(.standard)
    }
}

// MARK: - Annotation View

struct MapAnnotationView: View {
    let annotation: ConnectionMonitorVM.GeoAnnotation
    var isSelected: Bool = false

    var body: some View {
        ZStack {
            // Category ring segments
            CategoryRing(segments: categorySegments)
                .frame(width: ringSize, height: ringSize)

            // Inner circle with gradient
            Circle()
                .fill(innerGradient)
                .frame(width: innerSize, height: innerSize)

            // Count label for clusters
            if annotation.count > 1 {
                Text("\(annotation.count)")
                    .font(.system(size: max(8, innerSize * 0.4), weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.5), radius: 1, x: 0, y: 0.5)
            }
        }
        // Selection glow
        .shadow(color: isSelected ? primaryColor.opacity(0.8) : .clear, radius: 8)
        .shadow(color: isSelected ? primaryColor.opacity(0.4) : .clear, radius: 16)
        // Subtle ambient shadow
        .shadow(color: .black.opacity(0.25), radius: 3, x: 0, y: 2)
        .scaleEffect(isSelected ? 1.2 : 1.0)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isSelected)
        .help("\(annotation.label) — \(annotation.count) connection\(annotation.count == 1 ? "" : "s")")
    }

    // MARK: - Sizing

    private var innerSize: CGFloat {
        let base: CGFloat = 14
        let scale: CGFloat = 6
        return base + scale * CGFloat(log2(Double(max(1, annotation.count))))
    }

    private var ringSize: CGFloat {
        innerSize + 6
    }

    // MARK: - Colors

    private var primaryColor: Color {
        if annotation.hasDenied { return .red }
        return .green
    }

    private var innerGradient: some ShapeStyle {
        if annotation.hasDenied {
            return LinearGradient(
                colors: [Color.red.opacity(0.9), Color.red.opacity(0.6)],
                startPoint: .top, endPoint: .bottom
            )
        }
        return LinearGradient(
            colors: [Color.green.opacity(0.9), Color.teal.opacity(0.7)],
            startPoint: .top, endPoint: .bottom
        )
    }

    // MARK: - Category breakdown

    private var categorySegments: [CategoryRing.Segment] {
        var counts: [DomainCategory: Int] = [:]
        let classifier = DomainClassifier.shared
        for conn in annotation.connections {
            let cat = classifier.classify(conn.hostname)
            counts[cat, default: 0] += 1
        }
        let total = max(1, annotation.count)
        return counts
            .sorted { $0.value > $1.value }
            .map { CategoryRing.Segment(color: $0.key.color, fraction: CGFloat($0.value) / CGFloat(total)) }
    }
}

// MARK: - Category Ring

/// A donut-shaped ring with colored segments representing category proportions.
struct CategoryRing: View {
    struct Segment {
        let color: Color
        let fraction: CGFloat
    }

    let segments: [Segment]

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = min(size.width, size.height) / 2
            let lineWidth: CGFloat = 3

            var startAngle = Angle.degrees(-90)
            for segment in segments {
                let sweep = Angle.degrees(360 * Double(segment.fraction))
                let endAngle = startAngle + sweep

                var path = Path()
                path.addArc(center: center, radius: radius - lineWidth / 2,
                            startAngle: startAngle, endAngle: endAngle, clockwise: false)

                context.stroke(path, with: .color(segment.color),
                               style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
                startAngle = endAngle
            }
        }
    }
}
