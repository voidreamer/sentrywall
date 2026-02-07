import CoreLocation
import Foundation

// MARK: - User Location Provider

/// Provides user's approximate location for map arcs.
/// Uses CLLocationManager with callback to avoid @Observable interference with Map.
final class UserLocationProvider: NSObject, CLLocationManagerDelegate {
    static let shared = UserLocationProvider()

    var onLocationUpdate: ((CLLocationCoordinate2D) -> Void)?

    private let locationManager = CLLocationManager()
    private var hasResolved = false

    private override init() {
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyReduced
    }

    func requestLocation() {
        guard !hasResolved else { return }
        locationManager.requestWhenInUseAuthorization()
        locationManager.requestLocation()
    }

    // MARK: - CLLocationManagerDelegate

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        hasResolved = true
        DispatchQueue.main.async { [weak self] in
            self?.onLocationUpdate?(location.coordinate)
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Silently fail — map just won't show user dot
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            if !hasResolved {
                manager.requestLocation()
            }
        default:
            break
        }
    }
}
