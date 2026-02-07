import MapKit
import SwiftUI

struct ConnectionMapView: View {
    @Environment(ConnectionMonitorVM.self) private var vm

    var body: some View {
        @Bindable var vm = vm

        let annotations = vm.geoAnnotations
        let userCoord = vm.userLocation

        Map(position: $vm.mapCameraPosition) {
            // Connection arcs from user to each annotation
            if let origin = userCoord {
                ForEach(annotations) { annotation in
                    let arcPoints = Self.arcPoints(from: origin, to: annotation.coordinate, segments: 30)
                    MapPolyline(coordinates: arcPoints)
                        .stroke(
                            annotation.hasDenied ? Color.red.opacity(0.4) : Color.green.opacity(0.35),
                            lineWidth: Self.arcWidth(for: annotation.count)
                        )
                }
            }

            // Annotation dots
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

            // User location dot
            if let coord = userCoord {
                Annotation("You", coordinate: coord) {
                    UserLocationDot()
                }
            }
        }
        .mapStyle(.standard)
        .onAppear {
            vm.requestUserLocation()
        }
    }

    // MARK: - Arc Geometry

    /// Generate points along a curved arc between two coordinates.
    /// The arc bulges away from the great circle by a fraction of the distance.
    static func arcPoints(
        from start: CLLocationCoordinate2D,
        to end: CLLocationCoordinate2D,
        segments: Int
    ) -> [CLLocationCoordinate2D] {
        var points: [CLLocationCoordinate2D] = []
        let startLat = start.latitude * .pi / 180
        let startLng = start.longitude * .pi / 180
        let endLat = end.latitude * .pi / 180
        let endLng = end.longitude * .pi / 180

        for i in 0...segments {
            let t = Double(i) / Double(segments)

            // Linear interpolation
            let lat = startLat + (endLat - startLat) * t
            let lng = startLng + (endLng - startLng) * t

            // Latitude bulge: sine curve peaks at midpoint
            let bulge = sin(t * .pi) * Self.bulgeAmount(from: start, to: end)

            let finalLat = (lat + bulge) * 180 / .pi
            let finalLng = lng * 180 / .pi

            // Clamp latitude to valid range
            points.append(CLLocationCoordinate2D(
                latitude: max(-85, min(85, finalLat)),
                longitude: finalLng
            ))
        }
        return points
    }

    /// Bulge amount scales with distance — longer arcs curve more.
    static func bulgeAmount(from start: CLLocationCoordinate2D, to end: CLLocationCoordinate2D) -> Double {
        let dLat = abs(start.latitude - end.latitude)
        let dLng = abs(start.longitude - end.longitude)
        let dist = sqrt(dLat * dLat + dLng * dLng) // rough degrees
        return min(0.15, dist * 0.003) // cap the bulge
    }

    /// Line width scales with connection count.
    static func arcWidth(for count: Int) -> CGFloat {
        let base: CGFloat = 1.5
        return base + CGFloat(log2(Double(max(1, count)))) * 0.5
    }
}

// MARK: - User Location Dot

struct UserLocationDot: View {
    @State private var isPulsing = false

    var body: some View {
        ZStack {
            // Pulse ring
            Circle()
                .stroke(Color.blue.opacity(0.3), lineWidth: 1.5)
                .frame(width: 24, height: 24)
                .scaleEffect(isPulsing ? 1.4 : 1.0)
                .opacity(isPulsing ? 0 : 0.6)

            // Outer ring
            Circle()
                .fill(.white)
                .frame(width: 14, height: 14)

            // Inner dot
            Circle()
                .fill(Color.blue)
                .frame(width: 10, height: 10)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 2).repeatForever(autoreverses: false)) {
                isPulsing = true
            }
        }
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
