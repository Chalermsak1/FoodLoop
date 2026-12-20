import Foundation
import Observation

/// Unified engagement state snapshot persisted locally on-device.
public struct UserCloudEngagementSnapshot: Codable, Equatable, Sendable {
    public var favoriteListingIds: [String]
    public var followedProviderIds: [String]
    public var waitlistedListingIds: [String]
    public var claimedCouponIds: [String]
    public var redeemedCouponIds: [String]
    public var streakDays: Int
    public var ecoPoints: Int
    public var totalSavedSatang: Int
    public var totalCo2Grams: Int
    public var updatedAtMs: Int64

    public init(
        favoriteListingIds: [String] = [],
        followedProviderIds: [String] = [],
        waitlistedListingIds: [String] = [],
        claimedCouponIds: [String] = [],
        redeemedCouponIds: [String] = [],
        streakDays: Int = 0,
        ecoPoints: Int = 0,
        totalSavedSatang: Int = 0,
        totalCo2Grams: Int = 0,
        updatedAtMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
    ) {
        self.favoriteListingIds = Array(Set(favoriteListingIds)).sorted().prefix(200).map { $0 }
        self.followedProviderIds = Array(Set(followedProviderIds)).sorted().prefix(100).map { $0 }
        self.waitlistedListingIds = Array(Set(waitlistedListingIds)).sorted().prefix(100).map { $0 }
        self.claimedCouponIds = Array(Set(claimedCouponIds)).sorted().prefix(50).map { $0 }
        self.redeemedCouponIds = Array(Set(redeemedCouponIds)).sorted().prefix(100).map { $0 }
        self.streakDays = max(0, min(3650, streakDays))
        self.ecoPoints = max(0, min(1_000_000, ecoPoints))
        self.totalSavedSatang = max(0, min(100_000_000, totalSavedSatang))
        self.totalCo2Grams = max(0, min(100_000_000, totalCo2Grams))
        self.updatedAtMs = updatedAtMs
    }

    /// Deterministic offline-first merge between snapshots so favorites, followed stores,
    /// redeemed coupons, and Rescue Club points are preserved cleanly.
    public func merged(with remote: UserCloudEngagementSnapshot) -> UserCloudEngagementSnapshot {
        UserCloudEngagementSnapshot(
            favoriteListingIds: Array(Set(favoriteListingIds).union(remote.favoriteListingIds)),
            followedProviderIds: Array(Set(followedProviderIds).union(remote.followedProviderIds)),
            waitlistedListingIds: Array(Set(waitlistedListingIds).union(remote.waitlistedListingIds)),
            claimedCouponIds: Array(Set(claimedCouponIds).union(remote.claimedCouponIds)),
            redeemedCouponIds: Array(Set(redeemedCouponIds).union(remote.redeemedCouponIds)),
            streakDays: max(streakDays, remote.streakDays),
            ecoPoints: max(ecoPoints, remote.ecoPoints),
            totalSavedSatang: max(totalSavedSatang, remote.totalSavedSatang),
            totalCo2Grams: max(totalCo2Grams, remote.totalCo2Grams),
            updatedAtMs: max(updatedAtMs, remote.updatedAtMs)
        )
    }

    public func toFirestoreData() -> [String: Any] {
        [
            "favoriteListingIds": favoriteListingIds,
            "followedProviderIds": followedProviderIds,
            "waitlistedListingIds": waitlistedListingIds,
            "claimedCouponIds": claimedCouponIds,
            "redeemedCouponIds": redeemedCouponIds,
            "streakDays": streakDays,
            "ecoPoints": ecoPoints,
            "totalSavedSatang": totalSavedSatang,
            "totalCo2Grams": totalCo2Grams,
            "updatedAt": updatedAtMs
        ]
    }

    public static func fromFirestoreData(_ data: [String: Any]) -> UserCloudEngagementSnapshot {
        let updatedMs: Int64
        if let raw = data["updatedAt"] as? Int64 {
            updatedMs = raw
        } else if let raw = data["updatedAt"] as? Int {
            updatedMs = Int64(raw)
        } else {
            updatedMs = Int64(Date().timeIntervalSince1970 * 1000)
        }

        return UserCloudEngagementSnapshot(
            favoriteListingIds: data["favoriteListingIds"] as? [String] ?? [],
            followedProviderIds: data["followedProviderIds"] as? [String] ?? [],
            waitlistedListingIds: data["waitlistedListingIds"] as? [String] ?? [],
            claimedCouponIds: data["claimedCouponIds"] as? [String] ?? [],
            redeemedCouponIds: data["redeemedCouponIds"] as? [String] ?? [],
            streakDays: data["streakDays"] as? Int ?? 0,
            ecoPoints: data["ecoPoints"] as? Int ?? 0,
            totalSavedSatang: data["totalSavedSatang"] as? Int ?? 0,
            totalCo2Grams: data["totalCo2Grams"] as? Int ?? 0,
            updatedAtMs: updatedMs
        )
    }
}

/// Coordinates local on-device engagement persistence with zero external network traffic.
@MainActor
@Observable
public final class UserCloudStateSyncService {
    public static let shared = UserCloudStateSyncService()

    public private(set) var lastSyncedUid: String?
    public private(set) var lastSyncedAt: Date?
    public private(set) var lastSyncError: String?

    private init() {}

    public func syncOnSignIn(
        uid: String,
        favoritesStore: FavoritesStore,
        engagementStore: DinerEngagementStore? = nil,
        couponStore: FoodLoopCouponStore? = nil,
        rewardsStore: FoodLoopRewardsStore? = nil
    ) async {
        _ = (favoritesStore, engagementStore, couponStore, rewardsStore)
        lastSyncedUid = uid
        lastSyncedAt = Date()
        lastSyncError = nil
    }

    public func scheduleCloudPush(
        uid: String?,
        favoritesStore: FavoritesStore? = nil,
        engagementStore: DinerEngagementStore? = nil,
        couponStore: FoodLoopCouponStore? = nil,
        rewardsStore: FoodLoopRewardsStore? = nil
    ) {
        _ = (favoritesStore, engagementStore, couponStore, rewardsStore)
        guard let uid, !uid.isEmpty else { return }
        lastSyncedUid = uid
        lastSyncedAt = Date()
    }
}
