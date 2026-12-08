import Foundation
import Observation

// MARK: - Post-Pickup Quick Positive Rating Tags (2-Tap Diner Trust Loop)

public enum StoreRatingTag: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case fresh = "fresh"
    case generous = "generous"
    case friendly = "friendly"
    case wellPacked = "well_packed"

    public var id: String { rawValue }

    @MainActor
    public var localizedTitle: String {
        switch self {
        case .fresh: return FL.t("สดใหม่คุณภาพดี", "Fresh & Quality")
        case .generous: return FL.t("ปริมาณคุ้มค่า", "Generous Portion")
        case .friendly: return FL.t("พนักงานน่ารัก", "Friendly Staff")
        case .wellPacked: return FL.t("แพ็กสะอาดปลอดภัย", "Clean & Sealed")
        }
    }

    public var systemImage: String {
        switch self {
        case .fresh: return "sparkles"
        case .generous: return "bag.fill"
        case .friendly: return "heart.fill"
        case .wellPacked: return "checkmark.seal.fill"
        }
    }
}

public struct StorePickupRating: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let reservationId: String
    public let providerId: String
    public let stars: Int
    public let tags: [StoreRatingTag]
    public let createdAt: Date

    public init(
        id: String = UUID().uuidString,
        reservationId: String,
        providerId: String,
        stars: Int,
        tags: [StoreRatingTag],
        createdAt: Date = Date()
    ) {
        self.id = id
        self.reservationId = reservationId
        self.providerId = providerId
        self.stars = max(1, min(5, stars))
        self.tags = tags
        self.createdAt = createdAt
    }
}

public struct StoreTrustSummary: Equatable, Hashable, Sendable {
    public let providerId: String
    public let averageRating: Double
    public let reviewCount: Int
    public let topTag: StoreRatingTag

    public var formattedScore: String {
        String(format: "%.1f", averageRating)
    }
}

// MARK: - Zero-PII Merchant-to-Diner Quick Status Presets (PDPA-Safe — Zero Phone Numbers)

public enum MerchantQuickPreset: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case extraTenMinutes = "extra_10_min"
    case useFrontEntrance = "front_entrance"
    case utensilsIncluded = "utensils_included"
    case bringEcoBag = "bring_eco_bag"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .extraTenMinutes: return "clock.badge.plus"
        case .useFrontEntrance: return "door.left.hand.open"
        case .utensilsIncluded: return "fork.knife"
        case .bringEcoBag: return "leaf.fill"
        }
    }

    @MainActor
    public var localizedMessage: String {
        switch self {
        case .extraTenMinutes:
            return FL.t("ร้านขอเวลาจัดเตรียมเพิ่มอีก ~10 นาที ขออภัยในความไม่สะดวก", "Kitchen needs ~10 extra minutes — thanks for your patience.")
        case .useFrontEntrance:
            return FL.t("กรุณารับอาหารที่เคาน์เตอร์ประตูหลักด้านหน้าร้าน", "Please collect your order at the main front counter entrance.")
        case .utensilsIncluded:
            return FL.t("เตรียมช้อนส้อมและกระดาษทิชชู่ใส่ถุงให้เรียบร้อยแล้ว", "Utensils and napkins are packed inside your bag.")
        case .bringEcoBag:
            return FL.t("หากมีถุงผ้าหรือกล่องส่วนตัว นำมาใช้รับอาหารได้เลย ♻️", "Feel free to bring your own eco-bag or container at pickup ♻️")
        }
    }

    @MainActor
    public var shortMenuLabel: String {
        switch self {
        case .extraTenMinutes: return FL.t("ขอเพิ่มเวลา +10 นาที", "Need +10 min")
        case .useFrontEntrance: return FL.t("รับที่ประตูหน้า", "Use front entrance")
        case .utensilsIncluded: return FL.t("ใส่ช้อนส้อมให้แล้ว", "Utensils included")
        case .bringEcoBag: return FL.t("ชวนนำถุงผ้ามาเอง", "Invite BYOC bag")
        }
    }
}

public struct MerchantPresetUpdate: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let reservationId: String
    public let preset: MerchantQuickPreset
    public let sentAt: Date

    public init(
        id: String = UUID().uuidString,
        reservationId: String,
        preset: MerchantQuickPreset,
        sentAt: Date = Date()
    ) {
        self.id = id
        self.reservationId = reservationId
        self.preset = preset
        self.sentAt = sentAt
    }
}

// MARK: - Diner Engagement, Follow Stores, Waitlist, BYOC, Ratings & Preset Updates Store

/// Shared `@MainActor` per-user persisted store synchronizing:
/// 1. Followed Partner Stores (with Fresh Drop alerts)
/// 2. Sold-Out Listing Waitlist ("Rescue Alert" when a diner releases or merchant relists stock)
/// 3. Bring-Your-Own-Container (`BYOC ♻️`) reservation preference synced to Merchant KDS tickets
/// 4. Post-Pickup 2-Tap Ratings & Store Trust Summaries
/// 5. Zero-PII Merchant-to-Diner Preset Status Updates
@MainActor
@Observable
public final class DinerEngagementStore {
    public static let shared = DinerEngagementStore()

    private let defaults: UserDefaults
    private let prefix = "com.foodloop.engagement.v1."

    public private(set) var activeUserId: String?
    public private(set) var followedProviderIds: Set<String> = []
    public private(set) var waitlistedListingIds: Set<String> = []
    public var defaultBYOCEnabled: Bool = true {
        didSet { persistUserState() }
    }

    /// Global operational sets shared across Diner & Merchant views on-device
    public private(set) var byocReservationIds: Set<String> = ["res_demo_001"]
    public private(set) var ratingsByReservationId: [String: StorePickupRating] = [:]
    public private(set) var presetUpdatesByReservationId: [String: MerchantPresetUpdate] = [:]

    /// Authentic Bangkok pilot baseline trust scores (updated live as diners submit ratings)
    private let baselineTrustByProviderId: [String: (avg: Double, count: Int, tag: StoreRatingTag)] = [
        "prov_kruajaidee": (4.9, 42, .fresh),
        "prov_aroi_siam": (4.8, 36, .generous),
        "prov_samyan_bake": (4.9, 58, .fresh),
        "prov_ari_bakehouse": (4.8, 31, .wellPacked),
        "prov_greenbox_silom": (4.9, 27, .friendly),
        "prov_baanrao_ari": (4.7, 24, .generous),
        "prov_ari_roast": (4.8, 29, .friendly),
        "prov_convent_kitchen": (4.8, 33, .generous)
    ]

    public init(defaults: UserDefaults = .standard, activeUserId: String? = nil) {
        self.defaults = defaults
        self.activeUserId = activeUserId
        loadUserState()
        loadSharedState()
    }

    public func switchUser(uid: String?) {
        guard activeUserId != uid else { return }
        activeUserId = uid
        loadUserState()
    }

    // MARK: Follow Partner Stores

    public func isFollowing(providerId: String) -> Bool {
        followedProviderIds.contains(providerId)
    }

    @discardableResult
    public func toggleFollow(providerId: String) -> Bool {
        let nowFollowing: Bool
        if followedProviderIds.contains(providerId) {
            followedProviderIds.remove(providerId)
            nowFollowing = false
            FoodLoopPushNotificationService.shared.unsubscribeFromStoreDropTopic(providerId: providerId)
        } else {
            followedProviderIds.insert(providerId)
            nowFollowing = true
            FoodLoopPushNotificationService.shared.subscribeToStoreDropTopic(providerId: providerId)
        }
        persistUserState()
        return nowFollowing
    }

    // MARK: Waitlist Rescue Alerts

    public func isWaitlisted(listingId: String) -> Bool {
        waitlistedListingIds.contains(listingId)
    }

    @discardableResult
    public func toggleWaitlist(listingId: String) -> Bool {
        let joined: Bool
        if waitlistedListingIds.contains(listingId) {
            waitlistedListingIds.remove(listingId)
            joined = false
        } else {
            waitlistedListingIds.insert(listingId)
            joined = true
        }
        persistUserState()
        return joined
    }

    /// Triggers an instant Zero-PII waitlist rescue alert if the current user is watching this listing.
    @discardableResult
    public func notifyWaitlistIfStockReturned(
        listingId: String,
        listingTitle: String,
        providerName: String,
        notificationManager: PickupNotificationManager? = nil
    ) async -> Bool {
        guard waitlistedListingIds.contains(listingId) else { return false }
        let notifier = notificationManager ?? .shared
        _ = await notifier.sendWaitlistRescueAlert(
            listingId: listingId,
            listingTitle: listingTitle,
            providerName: providerName
        )
        return true
    }

    // MARK: BYOC (Bring Your Own Container)

    public func isBYOC(reservationId: String) -> Bool {
        byocReservationIds.contains(reservationId)
    }

    public func setBYOC(_ enabled: Bool, forReservationId reservationId: String) {
        if enabled {
            byocReservationIds.insert(reservationId)
        } else {
            byocReservationIds.remove(reservationId)
        }
        persistSharedState()
    }

    public var totalBYOCContainersSaved: Int {
        byocReservationIds.count
    }

    // MARK: Post-Pickup 2-Tap Ratings & Store Trust Score

    public func rating(forReservationId reservationId: String) -> StorePickupRating? {
        ratingsByReservationId[reservationId]
    }

    @discardableResult
    public func submitRating(
        reservationId: String,
        providerId: String,
        stars: Int,
        tags: [StoreRatingTag]
    ) -> StorePickupRating {
        let record = StorePickupRating(
            reservationId: reservationId,
            providerId: providerId,
            stars: stars,
            tags: tags
        )
        ratingsByReservationId[reservationId] = record
        persistSharedState()
        return record
    }

    public func storeTrustSummary(forProviderId providerId: String) -> StoreTrustSummary {
        let base = baselineTrustByProviderId[providerId] ?? (4.8, 18, .fresh)
        let userRatings = ratingsByReservationId.values.filter { $0.providerId == providerId }
        guard !userRatings.isEmpty else {
            return StoreTrustSummary(
                providerId: providerId,
                averageRating: base.avg,
                reviewCount: base.count,
                topTag: base.tag
            )
        }

        let totalScore = (base.avg * Double(base.count)) + userRatings.reduce(0.0) { $0 + Double($1.stars) }
        let totalCount = base.count + userRatings.count
        let roundedAvg = ((totalScore / Double(totalCount)) * 10.0).rounded() / 10.0

        var tagFreq: [StoreRatingTag: Int] = [base.tag: 2]
        for r in userRatings {
            for t in r.tags {
                tagFreq[t, default: 0] += 1
            }
        }
        let dominantTag = tagFreq.max(by: { $0.value < $1.value })?.key ?? base.tag

        return StoreTrustSummary(
            providerId: providerId,
            averageRating: roundedAvg,
            reviewCount: totalCount,
            topTag: dominantTag
        )
    }

    // MARK: Zero-PII Merchant Preset Status Updates

    public func latestPresetUpdate(forReservationId reservationId: String) -> MerchantPresetUpdate? {
        presetUpdatesByReservationId[reservationId]
    }

    @discardableResult
    public func sendPresetUpdate(
        forReservationId reservationId: String,
        preset: MerchantQuickPreset
    ) -> MerchantPresetUpdate {
        let update = MerchantPresetUpdate(reservationId: reservationId, preset: preset)
        presetUpdatesByReservationId[reservationId] = update
        persistSharedState()
        return update
    }

    // MARK: Persistence

    private var userKey: String { "\(prefix)user.\(activeUserId ?? "guest")" }
    private var sharedKey: String { "\(prefix)shared.ops" }

    private struct UserBlob: Codable {
        var followedProviderIds: [String]
        var waitlistedListingIds: [String]
        var defaultBYOCEnabled: Bool
    }

    private struct SharedBlob: Codable {
        var byocReservationIds: [String]
        var ratings: [StorePickupRating]
        var presetUpdates: [MerchantPresetUpdate]
    }

    private func loadUserState() {
        guard let data = defaults.data(forKey: userKey),
              let blob = try? JSONDecoder().decode(UserBlob.self, from: data)
        else {
            // Seed 1 followed flagship bakery on first launch so Saved > Following immediately feels alive
            followedProviderIds = ["prov_samyan_bake"]
            waitlistedListingIds = []
            defaultBYOCEnabled = true
            return
        }
        followedProviderIds = Set(blob.followedProviderIds)
        waitlistedListingIds = Set(blob.waitlistedListingIds)
        defaultBYOCEnabled = blob.defaultBYOCEnabled
    }

    public func mergeFromCloud(followedProviderIds remoteFollowed: [String], waitlistedListingIds remoteWaitlisted: [String]) {
        followedProviderIds.formUnion(remoteFollowed)
        waitlistedListingIds.formUnion(remoteWaitlisted)
        let blob = UserBlob(
            followedProviderIds: Array(followedProviderIds).sorted(),
            waitlistedListingIds: Array(waitlistedListingIds).sorted(),
            defaultBYOCEnabled: defaultBYOCEnabled
        )
        if let data = try? JSONEncoder().encode(blob) {
            defaults.set(data, forKey: userKey)
        }
    }

    private func persistUserState() {
        let blob = UserBlob(
            followedProviderIds: Array(followedProviderIds).sorted(),
            waitlistedListingIds: Array(waitlistedListingIds).sorted(),
            defaultBYOCEnabled: defaultBYOCEnabled
        )
        if let data = try? JSONEncoder().encode(blob) {
            defaults.set(data, forKey: userKey)
        }
        UserCloudStateSyncService.shared.scheduleCloudPush(uid: activeUserId, engagementStore: self)
    }

    private func loadSharedState() {
        guard let data = defaults.data(forKey: sharedKey),
              let blob = try? JSONDecoder().decode(SharedBlob.self, from: data)
        else {
            byocReservationIds = ["res_demo_001"]
            ratingsByReservationId = [:]
            presetUpdatesByReservationId = [:]
            return
        }
        byocReservationIds = Set(blob.byocReservationIds)
        ratingsByReservationId = Dictionary(uniqueKeysWithValues: blob.ratings.map { ($0.reservationId, $0) })
        presetUpdatesByReservationId = Dictionary(uniqueKeysWithValues: blob.presetUpdates.map { ($0.reservationId, $0) })
    }

    private func persistSharedState() {
        let blob = SharedBlob(
            byocReservationIds: Array(byocReservationIds).sorted(),
            ratings: Array(ratingsByReservationId.values),
            presetUpdates: Array(presetUpdatesByReservationId.values)
        )
        if let data = try? JSONEncoder().encode(blob) {
            defaults.set(data, forKey: sharedKey)
        }
    }
}
