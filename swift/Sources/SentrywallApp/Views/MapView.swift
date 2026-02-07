import MapKit
import SwiftUI

struct ConnectionMapView: View {
    @Environment(ConnectionMonitorVM.self) private var vm

    var body: some View {
        @Bindable var vm = vm

        Map(position: $vm.mapCameraPosition) {
            ForEach(vm.geoAnnotations) { annotation in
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

            // User location marker (if available, driven from VM)
            if let userLoc = vm.userLocation {
                Annotation("You", coordinate: userLoc) {
                    UserLocationMarker()
                }
            }
        }
        .mapStyle(.standard)
        .onAppear {
            vm.requestUserLocation()
        }
    }
}

// MARK: - User Location Marker

private struct UserLocationMarker: View {
    @State private var isPulsing = false

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.blue.opacity(0.15))
                .frame(width: 24, height: 24)
                .scaleEffect(isPulsing ? 1.3 : 1.0)
                .opacity(isPulsing ? 0.0 : 0.5)
                .animation(.easeInOut(duration: 2.0).repeatForever(autoreverses: false), value: isPulsing)

            Circle()
                .fill(Color.blue)
                .frame(width: 10, height: 10)
                .overlay(
                    Circle()
                        .strokeBorder(.white, lineWidth: 2)
                        .frame(width: 12, height: 12)
                )
                .shadow(color: .blue.opacity(0.5), radius: 4)
        }
        .onAppear { isPulsing = true }
    }
}

// MARK: - Map Annotation View

struct MapAnnotationView: View {
    let annotation: ConnectionMonitorVM.GeoAnnotation
    var isSelected: Bool = false

    var body: some View {
        Circle()
            .fill(annotationColor)
            .frame(width: annotationSize, height: annotationSize)
            .overlay(
                Circle()
                    .strokeBorder(isSelected ? .white : annotationColor.opacity(0.5), lineWidth: isSelected ? 3 : 2)
                    .frame(width: annotationSize + 4, height: annotationSize + 4)
            )
            .shadow(color: isSelected ? annotationColor : .clear, radius: 6)
            .help("\(annotation.label) — \(annotation.count) connection\(annotation.count == 1 ? "" : "s")")
    }

    private var annotationColor: Color {
        if annotation.hasDenied {
            return .red
        } else if annotation.hasAllowed {
            return .green
        } else {
            return .blue
        }
    }

    private var annotationSize: CGFloat {
        // Scale from 12 to 32 based on log of connection count
        let base: CGFloat = 12
        let scale: CGFloat = 8
        return base + scale * CGFloat(log2(Double(max(1, annotation.count))))
    }
}
