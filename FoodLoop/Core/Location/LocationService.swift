import CoreLocation
import Foundation
import Observation

/// Core Location service strictly following Spec Section 11 & Apple guidance:
/// - Requests ONLY `When In Use` authorization, and ONLY when the user taps "ใกล้ฉัน" or nearby map.
/// - Never requests Always access and never stores GPS location history.
/// - Provides manual City/Zone fallback cleanly when permission is denied or unavailable (T-11).
@MainActor
@Observable
public final class LocationService: NSObject {
    public private(set) var authorizationStatus: CLAuthorizationStatus
    public private(set) var currentCoordinate: GeoCoordinate?
    public private(set) var lastErrorMessage: String?

    private let manager: CLLocationManager

    public override init() {
        let mgr = CLLocationManager()
        self.manager = mgr
        self.authorizationStatus = mgr.authorizationStatus
        super.init()
        mgr.delegate = self
        mgr.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    public var isAuthorized: Bool {
        authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways
    }

    public var isDeniedOrRestricted: Bool {
        authorizationStatus == .denied || authorizationStatus == .restricted
    }

    /// Triggered strictly on explicit user intent (e.g. tapping "ใกล้ฉัน").
    public func requestWhenInUseAndLocate() {
        lastErrorMessage = nil
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            manager.requestLocation()
        case .denied, .restricted:
            lastErrorMessage = "Location access not granted — you can pick any Bangkok district manually."
        @unknown default:
            break
        }
    }

    /// Computes approximate distance in meters from current user location (or selected zone center).
    public func approximateDistanceMeters(
        to target: GeoCoordinate,
        fallbackZone: PilotZone? = nil
    ) -> Double? {
        let origin: CLLocation?
        if let currentCoordinate {
            origin = currentCoordinate.clLocation
        } else if let fallbackZone {
            origin = CLLocation(latitude: fallbackZone.latitude, longitude: fallbackZone.longitude)
        } else {
            origin = nil
        }
        return origin?.distance(from: target.clLocation)
    }
}

extension LocationService: CLLocationManagerDelegate {
    nonisolated public func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorizationStatus = status
            if status == .authorizedWhenInUse || status == .authorizedAlways {
                manager.requestLocation()
            } else if status == .denied || status == .restricted {
                self.lastErrorMessage = "Location access not granted — showing stores in your selected district."
            }
        }
    }

    nonisolated public func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        let coord = GeoCoordinate(latitude: latest.coordinate.latitude, longitude: latest.coordinate.longitude)
        Task { @MainActor in
            // Transient in-memory coordinate only; never persisted to disk or Firestore.
            self.currentCoordinate = coord
            self.lastErrorMessage = nil
        }
    }

    nonisolated public func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.lastErrorMessage = "Unable to fetch current GPS location — showing stores in your selected district."
        }
    }
}
