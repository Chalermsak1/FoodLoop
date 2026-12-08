import FirebaseFirestore
import Foundation
import Observation

/// Unified cross-device engagement state snapshot stored at `users/{uid}/appState/engagement`.
/// Strictly schema-validated by Firestore Security Rules (owner-only, bounded lists & counters).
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

    /// Deterministic offline-first merge between local device state and cloud snapshot so switching
    /// devices or reinstalling never loses favorites, followed stores, redeemed coupons, or Rescue Club points.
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
            "updatedAt": FieldValue.serverTimestamp()
        ]
    }

    public static func fromFirestoreData(_ data: [String: Any]) -> UserCloudEngagementSnapshot {
        let updatedMs: Int64
        if let ts = data["updatedAt"] as? Timestamp {
            updatedMs = Int64(ts.dateValue().timeIntervalSince1970 * 1000)
        } else if let raw = data["updatedAt"] as? Int64 {
            updatedMs = raw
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

/// Coordinates offline-first Firestore sync for Favorites, Followed Stores, Waitlists,
/// Coupons, and Rescue Club progress under `users/{uid}/appState/engagement`.
/// Safe no-op in Pilot mode when Firebase is not configured.
@MainActor
@Observable
public final class UserCloudStateSyncService {
    public static let shared = UserCloudStateSyncService()

    public private(set) var lastSyncedUid: String?
    public private(set) var lastSyncedAt: Date?
    public private(set) var lastSyncError: String?

    private var pendingPushTask: Task<Void, Never>?

    private init() {}

    /// Pulls remote `users/{uid}/appState/engagement`, merges with local stores, and pushes the merged state back.
    public func syncOnSignIn(
        uid: String,
        favoritesStore: FavoritesStore,
        engagementStore: DinerEngagementStore? = nil,
        couponStore: FoodLoopCouponStore? = nil,
        rewardsStore: FoodLoopRewardsStore? = nil
    ) async {
        guard FirebaseBootstrap.isFirebaseConfigured else { return }
        let eng = engagementStore ?? .shared
        let coupons = couponStore ?? .shared
        let rewards = rewardsStore ?? .shared

        let local = captureLocalSnapshot(
            favoritesStore: favoritesStore,
            engagementStore: eng,
            couponStore: coupons,
            rewardsStore: rewards
        )

        let docRef = Firestore.firestore()
            .collection("users")
            .document(uid)
            .collection("appState")
            .document("engagement")

        do {
            let snap = try await docRef.getDocument()
            let merged: UserCloudEngagementSnapshot
            if snap.exists, let data = snap.data() {
                let remote = UserCloudEngagementSnapshot.fromFirestoreData(data)
                merged = local.merged(with: remote)
                applySnapshot(
                    merged,
                    favoritesStore: favoritesStore,
                    engagementStore: eng,
                    couponStore: coupons,
                    rewardsStore: rewards
                )
            } else {
                merged = local
            }

            try await docRef.setData(merged.toFirestoreData(), merge: true)
            lastSyncedUid = uid
            lastSyncedAt = Date()
            lastSyncError = nil
        } catch {
            lastSyncError = error.localizedDescription
        }
    }

    /// Debounced background write of current local engagement state to Firestore.
    public func scheduleCloudPush(
        uid: String?,
        favoritesStore: FavoritesStore? = nil,
        engagementStore: DinerEngagementStore? = nil,
        couponStore: FoodLoopCouponStore? = nil,
        rewardsStore: FoodLoopRewardsStore? = nil
    ) {
        guard let uid, !uid.isEmpty, FirebaseBootstrap.isFirebaseConfigured else { return }
        let eng = engagementStore ?? .shared
        let coupons = couponStore ?? .shared
        let rewards = rewardsStore ?? .shared

        let snapshot = captureLocalSnapshot(
            favoritesStore: favoritesStore,
            engagementStore: eng,
            couponStore: coupons,
            rewardsStore: rewards
        )

        pendingPushTask?.cancel()
        pendingPushTask = Task {
            try? await Task.sleep(for: .milliseconds(650))
            guard !Task.isCancelled else { return }
            let docRef = Firestore.firestore()
                .collection("users")
                .document(uid)
                .collection("appState")
                .document("engagement")
            do {
                try await docRef.setData(snapshot.toFirestoreData(), merge: true)
                self.lastSyncedUid = uid
                self.lastSyncedAt = Date()
                self.lastSyncError = nil
            } catch {
                self.lastSyncError = error.localizedDescription
            }
        }
    }

    private func captureLocalSnapshot(
        favoritesStore: FavoritesStore?,
        engagementStore: DinerEngagementStore,
        couponStore: FoodLoopCouponStore,
        rewardsStore: FoodLoopRewardsStore
    ) -> UserCloudEngagementSnapshot {
        UserCloudEngagementSnapshot(
            favoriteListingIds: Array(favoritesStore?.favoriteListingIds ?? []),
            followedProviderIds: Array(engagementStore.followedProviderIds),
            waitlistedListingIds: Array(engagementStore.waitlistedListingIds),
            claimedCouponIds: Array(couponStore.claimedCouponIds),
            redeemedCouponIds: Array(couponStore.redeemedCouponIds),
            streakDays: rewardsStore.streakDays,
            ecoPoints: rewardsStore.ecoPoints,
            totalSavedSatang: rewardsStore.totalSavedSatang,
            totalCo2Grams: rewardsStore.totalCo2Grams
        )
    }

    private func applySnapshot(
        _ snapshot: UserCloudEngagementSnapshot,
        favoritesStore: FavoritesStore,
        engagementStore: DinerEngagementStore,
        couponStore: FoodLoopCouponStore,
        rewardsStore: FoodLoopRewardsStore
    ) {
        favoritesStore.mergeFromCloud(listingIds: snapshot.favoriteListingIds)
        engagementStore.mergeFromCloud(
            followedProviderIds: snapshot.followedProviderIds,
            waitlistedListingIds: snapshot.waitlistedListingIds
        )
        couponStore.mergeFromCloud(
            claimedIds: snapshot.claimedCouponIds,
            redeemedIds: snapshot.redeemedCouponIds
        )
        rewardsStore.mergeFromCloud(
            streakDays: snapshot.streakDays,
            ecoPoints: snapshot.ecoPoints,
            totalSavedSatang: snapshot.totalSavedSatang,
            totalCo2Grams: snapshot.totalCo2Grams
        )
    }
}
