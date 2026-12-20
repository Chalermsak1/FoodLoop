import CoreLocation
import Foundation
import MapKit
import UIKit

// MARK: - Last-Mile Pickup Travel Estimate & External Maps Navigation

public struct PickupTravelEstimate: Equatable, Hashable, Sendable {
    public let distanceMeters: Double
    public let walkingMinutes: Int
    public let drivingMinutes: Int

    public init(distanceMeters: Double) {
        let safeMeters = max(0, distanceMeters)
        self.distanceMeters = safeMeters
        // Realistic Bangkok urban walking pace (~75 m/min accounting for sidewalks/crossings)
        self.walkingMinutes = max(1, Int((safeMeters / 75.0).rounded(.up)))
        // Realistic Bangkok urban driving/motorbike pace (~320 m/min + 2 min pickup parking buffer)
        self.drivingMinutes = max(2, Int((safeMeters / 320.0).rounded(.up)) + 1)
    }

    public var prefersWalking: Bool {
        distanceMeters <= 1_400
    }

    public var distanceText: String {
        DistanceFormatter.format(meters: distanceMeters)
    }

    public var walkingETAText: String {
        "~\(walkingMinutes) min walk"
    }

    public var drivingETAText: String {
        "~\(drivingMinutes) min ride"
    }

    public var primaryETAText: String {
        prefersWalking ? walkingETAText : drivingETAText
    }

    public var primarySymbolName: String {
        prefersWalking ? "figure.walk" : "scooter"
    }

    public var compactBadgeText: String {
        "\(distanceText) · \(primaryETAText)"
    }

    @MainActor
    public var localizedDistanceText: String {
        guard FL.isEnglish else { return distanceText }
        if distanceMeters < 1000 {
            return "\(Int(distanceMeters.rounded())) m"
        }
        return String(format: "%.1f km", distanceMeters / 1000.0)
    }

    @MainActor
    public var localizedPrimaryETAText: String {
        guard FL.isEnglish else { return primaryETAText }
        return prefersWalking ? "~\(walkingMinutes) min walk" : "~\(drivingMinutes) min ride"
    }

    @MainActor
    public var localizedCompactBadgeText: String {
        "\(localizedDistanceText) · \(localizedPrimaryETAText)"
    }
}

public enum PickupNavigationService {
    /// Computes walking and driving travel estimates from live GPS or selected district fallback.
    public static func estimate(
        from origin: GeoCoordinate?,
        fallbackZone: PilotZone?,
        to target: GeoCoordinate
    ) -> PickupTravelEstimate? {
        let startLocation: CLLocation?
        if let origin {
            startLocation = origin.clLocation
        } else if let fallbackZone {
            startLocation = CLLocation(latitude: fallbackZone.latitude, longitude: fallbackZone.longitude)
        } else {
            startLocation = nil
        }

        guard let startLocation else { return nil }
        let meters = startLocation.distance(from: target.clLocation)
        return PickupTravelEstimate(distanceMeters: meters)
    }

    /// Opens turn-by-turn directions directly in Apple Maps.
    @MainActor
    public static func openInAppleMaps(
        coordinate: GeoCoordinate,
        placeName: String,
        address: String?,
        walking: Bool = true
    ) {
        let clCoord = CLLocationCoordinate2D(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let placemark = MKPlacemark(coordinate: clCoord)
        let mapItem = MKMapItem(placemark: placemark)
        mapItem.name = address?.isEmpty == false ? "\(placeName) (\(address!))" : placeName
        let mode = walking ? MKLaunchOptionsDirectionsModeWalking : MKLaunchOptionsDirectionsModeDriving
        mapItem.openInMaps(launchOptions: [
            MKLaunchOptionsDirectionsModeKey: mode
        ])
    }

    /// Builds a deep-link URL for Google Maps directions (opens Google Maps app or browser cleanly).
    public static func googleMapsDirectionsURL(
        coordinate: GeoCoordinate,
        walking: Bool = true
    ) -> URL? {
        let mode = walking ? "walking" : "driving"
        let dest = String(format: "%.6f,%.6f", coordinate.latitude, coordinate.longitude)
        return URL(string: "https://www.google.com/maps/dir/?api=1&destination=\(dest)&travelmode=\(mode)")
    }

    @MainActor
    public static func openInGoogleMaps(coordinate: GeoCoordinate, walking: Bool = true) {
        // Offline-safe fallback: route via native Apple Maps pin instead of opening an external web browser URL.
        openInAppleMaps(coordinate: coordinate, placeName: "FoodLoop Pickup Point", address: nil, walking: walking)
    }
}
