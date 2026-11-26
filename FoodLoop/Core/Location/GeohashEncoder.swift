import Foundation

/// Pure Base32 Geohash encoder & spatial range helper for scalable Firestore geo-queries
/// (avoids citywide full-collection listeners as Bangkok store counts grow).
public enum GeohashEncoder {
    private static let base32Chars = Array("0123456789bcdefghjkmnpqrstuvwxyz")
    private static let base32Lookup: [Character: Int] = {
        var map: [Character: Int] = [:]
        for (idx, char) in base32Chars.enumerated() {
            map[char] = idx
        }
        return map
    }()

    public struct QueryBound: Equatable, Hashable, Sendable {
        public let start: String
        public let end: String

        public init(start: String, end: String) {
            self.start = start
            self.end = end
        }
    }

    /// Encodes WGS-84 coordinates into a deterministic Base32 Geohash string.
    /// Precision 6 ≈ 1.2 km × 0.6 km cell (ideal for Bangkok neighborhood pickup discovery).
    public static func encode(latitude: Double, longitude: Double, precision: Int = 6) -> String {
        let clampedPrecision = min(max(1, precision), 12)
        let lat = min(max(latitude, -90.0), 90.0)
        let lng = min(max(longitude, -180.0), 180.0)

        var latRange = (-90.0, 90.0)
        var lngRange = (-180.0, 180.0)
        var isEvenBit = true
        var bit = 0
        var charIndex = 0
        var result = ""
        result.reserveCapacity(clampedPrecision)

        while result.count < clampedPrecision {
            if isEvenBit {
                let mid = (lngRange.0 + lngRange.1) / 2.0
                if lng >= mid {
                    charIndex = (charIndex << 1) | 1
                    lngRange.0 = mid
                } else {
                    charIndex <<= 1
                    lngRange.1 = mid
                }
            } else {
                let mid = (latRange.0 + latRange.1) / 2.0
                if lat >= mid {
                    charIndex = (charIndex << 1) | 1
                    latRange.0 = mid
                } else {
                    charIndex <<= 1
                    latRange.1 = mid
                }
            }
            isEvenBit.toggle()
            bit += 1

            if bit == 5 {
                result.append(base32Chars[charIndex])
                bit = 0
                charIndex = 0
            }
        }
        return result
    }

    public static func encode(_ coordinate: GeoCoordinate, precision: Int = 6) -> String {
        encode(latitude: coordinate.latitude, longitude: coordinate.longitude, precision: precision)
    }

    /// Returns the center cell + 8 surrounding geohash prefix bounds covering `radiusMeters`
    /// around `(latitude, longitude)` for Firestore range queries (`geohash >= start && geohash <= end`).
    public static func queryBounds(
        centerLatitude: Double,
        centerLongitude: Double,
        radiusMeters: Double
    ) -> [QueryBound] {
        let precision: Int
        if radiusMeters <= 600 {
            precision = 6
        } else if radiusMeters <= 4_500 {
            precision = 5
        } else {
            precision = 4
        }

        // Approximate degree offsets for the target radius at Bangkok's latitude (~13.75°N)
        let latDelta = max(0.004, radiusMeters / 111_320.0)
        let cosLat = max(0.2, cos(centerLatitude * .pi / 180.0))
        let lngDelta = max(0.004, radiusMeters / (111_320.0 * cosLat))

        var prefixes = Set<String>()
        for dLat in [-latDelta, 0.0, latDelta] {
            for dLng in [-lngDelta, 0.0, lngDelta] {
                let hash = encode(
                    latitude: centerLatitude + dLat,
                    longitude: centerLongitude + dLng,
                    precision: precision
                )
                prefixes.insert(hash)
            }
        }

        return prefixes.sorted().map { prefix in
            QueryBound(start: prefix, end: prefix + "~")
        }
    }
}
