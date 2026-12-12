import Foundation
import Observation

// MARK: - Zero-PII Offline Single-Use Pickup QR Pass Cache

/// Lightweight, Zero-PII cached pickup pass stored locally on-device so recipients can open
/// their active single-use QR ticket even inside malls or basement food courts with no signal.
public struct CachedOfflinePickupPass: Codable, Hashable, Identifiable, Sendable {
    public var id: String { reservationId }
    public let reservationId: String
    public let seekerUid: String?
    public let referenceCode: String
    public let listingId: String
    public let listingTitle: String
    public let providerName: String
    public let pickupAddress: String
    public let pickupInstructions: String
    public let quantity: Int
    public let priceMode: PriceMode
    public let amountDueSatang: Int
    public let pickupStartAt: Date
    public let pickupEndAt: Date
    public let latitude: Double?
    public let longitude: Double?
    /// Opaque 256-bit single-use token (ZERO PII).
    public let rawPickupToken: String
    public let cachedAt: Date

    public var coordinate: GeoCoordinate? {
        guard let latitude, let longitude else { return nil }
        return GeoCoordinate(latitude: latitude, longitude: longitude)
    }

    public func isStillRelevant(at now: Date = Date()) -> Bool {
        // Retain up to 2 hours past pickupEndAt for receipt/verification reference, then auto-prune
        pickupEndAt.addingTimeInterval(2 * 3600) > now
    }

    public func asReservation(seekerUid: String = "offline_cached") -> Reservation {
        Reservation(
            id: reservationId,
            referenceCode: referenceCode,
            listingId: listingId,
            listingTitle: listingTitle,
            providerId: "cached_provider",
            providerOwnerUid: "cached_owner",
            providerName: providerName,
            pickupAddress: pickupAddress,
            pickupInstructions: pickupInstructions,
            seekerUid: seekerUid,
            quantity: quantity,
            status: .confirmed,
            priceMode: priceMode,
            amountDueSatang: amountDueSatang,
            pickupStartAt: pickupStartAt,
            pickupEndAt: pickupEndAt,
            requestId: "cached_\(reservationId)",
            cancellationReason: nil,
            stockReturned: false,
            createdAt: cachedAt,
            pickedUpAt: nil
        )
    }
}

@MainActor
@Observable
public final class OfflinePickupPassCache {
    public static let shared = OfflinePickupPassCache()

    public private(set) var activeUserId: String?
    public private(set) var cachedPasses: [String: CachedOfflinePickupPass] = [:]

    private let defaults: UserDefaults
    private let tokenStore: PickupTokenKeychainStore
    private let keyPrefix = "foodloop.offline.pickup.passes.v2."

    public var activeStorageKey: String {
        "\(keyPrefix)\(activeUserId ?? "guest")"
    }

    private var storageKey: String {
        activeStorageKey
    }

    public init(
        defaults: UserDefaults = .standard,
        activeUserId: String? = nil,
        tokenStore: PickupTokenKeychainStore = .shared
    ) {
        self.defaults = defaults
        self.activeUserId = activeUserId
        self.tokenStore = tokenStore
        loadFromDisk()
        pruneExpired()
    }

    /// Switches cached offline QR pass storage strictly to the authenticated user's `uid`.
    public func switchUser(uid: String?) {
        guard activeUserId != uid else { return }
        activeUserId = uid
        cachedPasses = [:]
        loadFromDisk()
        pruneExpired()
    }

    /// Saves or refreshes an active PickupPass for guaranteed offline QR display (ZERO PII).
    public func save(pass: PickupPass, coordinate: GeoCoordinate? = nil) {
        save(reservation: pass.reservation, rawPickupToken: pass.rawPickupToken, coordinate: coordinate)
    }

    public func save(reservation: Reservation, rawPickupToken: String, coordinate: GeoCoordinate? = nil) {
        guard reservation.status == .confirmed, !rawPickupToken.isEmpty else {
            remove(reservationId: reservation.id)
            return
        }
        // Defense-in-depth: if scoped to a specific user, never cache another user's pass into this bucket
        if let activeUserId, reservation.seekerUid != activeUserId {
            return
        }

        let existingCoord = cachedPasses[reservation.id]?.coordinate
        let resolvedCoord = coordinate ?? existingCoord

        let record = CachedOfflinePickupPass(
            reservationId: reservation.id,
            seekerUid: reservation.seekerUid,
            referenceCode: reservation.referenceCode,
            listingId: reservation.listingId,
            listingTitle: reservation.listingTitle,
            providerName: reservation.providerName,
            pickupAddress: reservation.pickupAddress,
            pickupInstructions: reservation.pickupInstructions,
            quantity: reservation.quantity,
            priceMode: reservation.priceMode,
            amountDueSatang: reservation.amountDueSatang,
            pickupStartAt: reservation.pickupStartAt,
            pickupEndAt: reservation.pickupEndAt,
            latitude: resolvedCoord?.latitude,
            longitude: resolvedCoord?.longitude,
            rawPickupToken: rawPickupToken,
            cachedAt: Date()
        )
        cachedPasses[reservation.id] = record
        tokenStore.save(token: rawPickupToken, for: reservation.id, userId: activeUserId ?? reservation.seekerUid)
        persistToDisk()
    }

    public func cachedPass(forReservationId id: String) -> CachedOfflinePickupPass? {
        cachedPasses[id]
    }

    public func activePasses(now: Date = Date()) -> [CachedOfflinePickupPass] {
        cachedPasses.values
            .filter { $0.isStillRelevant(at: now) }
            .sorted { $0.pickupEndAt < $1.pickupEndAt }
    }

    public func remove(reservationId id: String) {
        let removed = cachedPasses.removeValue(forKey: id)
        tokenStore.remove(for: id, userId: activeUserId ?? removed?.seekerUid)
        guard removed != nil else { return }
        persistToDisk()
    }

    public func pruneExpired(now: Date = Date()) {
        let expired = cachedPasses.values.filter { !$0.isStillRelevant(at: now) }
        guard !expired.isEmpty else { return }
        for item in expired {
            cachedPasses.removeValue(forKey: item.reservationId)
            tokenStore.remove(for: item.reservationId, userId: activeUserId ?? item.seekerUid)
        }
        persistToDisk()
    }

    public func clearAll() {
        for item in cachedPasses.values {
            tokenStore.remove(for: item.reservationId, userId: activeUserId ?? item.seekerUid)
        }
        cachedPasses.removeAll()
        defaults.removeObject(forKey: storageKey)
    }

    private func loadFromDisk() {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([String: CachedOfflinePickupPass].self, from: data)
        else { return }

        var hydrated: [String: CachedOfflinePickupPass] = [:]
        var migratedPlaintext = false

        for (id, item) in decoded {
            let scopeUid = activeUserId ?? item.seekerUid
            // Migrate any legacy plaintext UserDefaults token securely into Keychain on first read
            if !item.rawPickupToken.isEmpty {
                tokenStore.save(token: item.rawPickupToken, for: id, userId: scopeUid)
                migratedPlaintext = true
            }
            let secureToken = tokenStore.token(for: id, userId: scopeUid) ?? item.rawPickupToken
            guard !secureToken.isEmpty else { continue }
            hydrated[id] = CachedOfflinePickupPass(
                reservationId: item.reservationId,
                seekerUid: item.seekerUid,
                referenceCode: item.referenceCode,
                listingId: item.listingId,
                listingTitle: item.listingTitle,
                providerName: item.providerName,
                pickupAddress: item.pickupAddress,
                pickupInstructions: item.pickupInstructions,
                quantity: item.quantity,
                priceMode: item.priceMode,
                amountDueSatang: item.amountDueSatang,
                pickupStartAt: item.pickupStartAt,
                pickupEndAt: item.pickupEndAt,
                latitude: item.latitude,
                longitude: item.longitude,
                rawPickupToken: secureToken,
                cachedAt: item.cachedAt
            )
        }

        cachedPasses = hydrated
        if migratedPlaintext {
            persistToDisk()
        }
    }

    private func persistToDisk() {
        // Persist zero-token metadata to UserDefaults while raw single-use tokens live exclusively in Keychain
        var sanitized: [String: CachedOfflinePickupPass] = [:]
        for (id, item) in cachedPasses {
            sanitized[id] = CachedOfflinePickupPass(
                reservationId: item.reservationId,
                seekerUid: item.seekerUid,
                referenceCode: item.referenceCode,
                listingId: item.listingId,
                listingTitle: item.listingTitle,
                providerName: item.providerName,
                pickupAddress: item.pickupAddress,
                pickupInstructions: item.pickupInstructions,
                quantity: item.quantity,
                priceMode: item.priceMode,
                amountDueSatang: item.amountDueSatang,
                pickupStartAt: item.pickupStartAt,
                pickupEndAt: item.pickupEndAt,
                latitude: item.latitude,
                longitude: item.longitude,
                rawPickupToken: "",
                cachedAt: item.cachedAt
            )
        }
        guard let data = try? JSONEncoder().encode(sanitized) else { return }
        defaults.set(data, forKey: storageKey)
    }
}
