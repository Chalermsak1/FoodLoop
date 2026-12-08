import Foundation
import Observation

// MARK: - FoodLoop Rescue Club · Eco-Rank Tiers, Daily Streak & Mystery Lucky Box

public enum EcoRankTier: String, CaseIterable, Identifiable, Codable, Sendable {
    case sprout
    case leafGuardian
    case bangkokHero
    case zeroWasteLegend

    public var id: String { rawValue }

    public var minPoints: Int {
        switch self {
        case .sprout: return 0
        case .leafGuardian: return 200
        case .bangkokHero: return 600
        case .zeroWasteLegend: return 1_200
        }
    }

    public var nextTier: EcoRankTier? {
        switch self {
        case .sprout: return .leafGuardian
        case .leafGuardian: return .bangkokHero
        case .bangkokHero: return .zeroWasteLegend
        case .zeroWasteLegend: return nil
        }
    }

    @MainActor
    public var localizedTitle: String {
        switch self {
        case .sprout: return FL.t("สายอิ่มคุ้มมือใหม่", "Fresh Starter")
        case .leafGuardian: return FL.t("เพื่อนซี้ร้านอร่อย", "Local Regular")
        case .bangkokHero: return FL.t("ตัวจริงลดอาหารเหลือ", "Waste-Free Pro")
        case .zeroWasteLegend: return FL.t("ไอคอนรักษ์โลก กทม.", "Bangkok Green Icon")
        }
    }

    public var symbol: String {
        switch self {
        case .sprout: return "leaf.fill"
        case .leafGuardian: return "sparkles"
        case .bangkokHero: return "crown.fill"
        case .zeroWasteLegend: return "globe.asia.australia.fill"
        }
    }

    public var badgeHex: UInt32 {
        switch self {
        case .sprout: return 0x1EA65B
        case .leafGuardian: return 0x0E623B
        case .bangkokHero: return 0xE68A00
        case .zeroWasteLegend: return 0x7C3AED
        }
    }

    public static func tier(for points: Int) -> EcoRankTier {
        if points >= zeroWasteLegend.minPoints { return .zeroWasteLegend }
        if points >= bangkokHero.minPoints { return .bangkokHero }
        if points >= leafGuardian.minPoints { return .leafGuardian }
        return .sprout
    }
}

public struct RescueMissionItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let titleTh: String
    public let titleEn: String
    public let subtitleTh: String
    public let subtitleEn: String
    public let rewardPoints: Int
    public let symbol: String
    public let accentHex: UInt32

    @MainActor public var title: String { FL.t(titleTh, titleEn) }
    @MainActor public var subtitle: String { FL.t(subtitleTh, subtitleEn) }
}

public enum RescueMissionCatalog {
    public static let activeMissions: [RescueMissionItem] = [
        RescueMissionItem(
            id: "mission_bakery_rescue",
            titleTh: "ลองจองเบเกอรี่รอบเย็น 1 ชุด",
            titleEn: "Grab 1 Evening Bakery Box",
            subtitleTh: "อร่อยกับขนมอบสดจากคาเฟ่ใกล้คุณก่อนปิดร้าน",
            subtitleEn: "Enjoy fresh café pastries before closing time",
            rewardPoints: 25,
            symbol: "cup.and.saucer.fill",
            accentHex: 0xD97706
        ),
        RescueMissionItem(
            id: "mission_byoc_zero_plastic",
            titleTh: "พกกล่องหรือถุงผ้ามาเองที่ร้าน",
            titleEn: "Bring Your Own Box or Tote",
            subtitleTh: "ใส่โค้ด BYOC10 ลดเพิ่ม ฿10 แถมช่วยลดพลาสติกด้วย",
            subtitleEn: "Use BYOC10 for ฿10 off and skip single-use packaging",
            rewardPoints: 30,
            symbol: "leaf.arrow.triangle.circlepath",
            accentHex: 0x15803D
        ),
        RescueMissionItem(
            id: "mission_share_impact",
            titleTh: "แชร์เรื่องราวดี ๆ ให้เพื่อนดู",
            titleEn: "Share Your Impact Card",
            subtitleTh: "อวดยอดอาหารที่ช่วยลดไป ชวนเพื่อนมาร่วมสนุกกัน",
            subtitleEn: "Show what you've saved and invite friends along",
            rewardPoints: 20,
            symbol: "square.and.arrow.up.fill",
            accentHex: 0x0F766E
        )
    ]
}

@MainActor
@Observable
public final class FoodLoopRewardsStore {
    public static let shared = FoodLoopRewardsStore()

    private struct PersistedRewards: Codable {
        var streakDays: Int
        var ecoPoints: Int
        var totalSavedSatang: Int
        var totalCo2Grams: Int
        var lastCheckInDayKey: String?
        var lastLuckyBoxDayKey: String?
        var todayLuckyCouponId: String?
        var claimedMissionIds: [String]
    }

    private let defaults: UserDefaults
    private let keyPrefix = "com.foodloop.rewards.v1."

    public private(set) var activeUserId: String?
    public private(set) var streakDays: Int = 5
    public private(set) var ecoPoints: Int = 420
    public private(set) var totalSavedSatang: Int = 124_000 // ฿1,240
    public private(set) var totalCo2Grams: Int = 8_400     // 8.4 kg CO₂e
    public private(set) var lastCheckInDayKey: String?
    public private(set) var lastLuckyBoxDayKey: String?
    public private(set) var todayLuckyCouponId: String?
    public private(set) var claimedMissionIds: Set<String> = []

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        loadForCurrentUser()
    }

    public var currentTier: EcoRankTier {
        EcoRankTier.tier(for: ecoPoints)
    }

    public var progressToNextTier: Double {
        guard let next = currentTier.nextTier else { return 1.0 }
        let span = max(1, next.minPoints - currentTier.minPoints)
        return min(1.0, max(0.0, Double(ecoPoints - currentTier.minPoints) / Double(span)))
    }

    public var pointsNeededForNextTier: Int {
        guard let next = currentTier.nextTier else { return 0 }
        return max(0, next.minPoints - ecoPoints)
    }

    public var hasCheckedInToday: Bool {
        lastCheckInDayKey == Self.bangkokDayKey()
    }

    public var hasOpenedLuckyBoxToday: Bool {
        lastLuckyBoxDayKey == Self.bangkokDayKey()
    }

    public var todayLuckyCoupon: FoodLoopCoupon? {
        guard hasOpenedLuckyBoxToday, let id = todayLuckyCouponId else { return nil }
        return FoodLoopCouponCatalog.mysteryCoupons.first(where: { $0.id == id })
    }

    public var formattedTotalCo2Kg: String {
        String(format: "%.1f kg", Double(totalCo2Grams) / 1000.0)
    }

    public func switchUser(uid: String?) {
        activeUserId = uid
        loadForCurrentUser()
    }

    /// Daily Rescue Club check-in (+15 Eco Points, increments daily streak once per Bangkok calendar day).
    @discardableResult
    public func performDailyCheckIn(referenceDate: Date = Date()) -> Bool {
        let today = Self.bangkokDayKey(for: referenceDate)
        guard lastCheckInDayKey != today else { return false }
        lastCheckInDayKey = today
        streakDays += 1
        ecoPoints += 15
        persistForCurrentUser()
        return true
    }

    /// Opens today's Daily Lucky Rescue Box once per day, awarding a real mystery discount voucher
    /// directly into `couponStore` and adding +10 Eco Points.
    @discardableResult
    public func unwrapDailyLuckyBox(
        couponStore: FoodLoopCouponStore? = nil,
        referenceDate: Date = Date()
    ) -> FoodLoopCoupon {
        let store = couponStore ?? FoodLoopCouponStore.shared
        let today = Self.bangkokDayKey(for: referenceDate)
        if lastLuckyBoxDayKey == today,
           let existingId = todayLuckyCouponId,
           let existing = FoodLoopCouponCatalog.mysteryCoupons.first(where: { $0.id == existingId })
        {
            _ = store.claimCoupon(id: existing.id)
            return existing
        }

        // Deterministic-yet-varied daily draw prioritizing unclaimed mystery vouchers first
        let pool = FoodLoopCouponCatalog.mysteryCoupons
        let unclaimed = pool.filter { !store.isClaimed($0.id) && !store.isRedeemed($0.id) }
        let candidates = unclaimed.isEmpty ? pool : unclaimed
        let seed = abs((activeUserId ?? "guest").hashValue ^ today.hashValue)
        let won = candidates[seed % candidates.count]

        lastLuckyBoxDayKey = today
        todayLuckyCouponId = won.id
        ecoPoints += 10
        _ = store.claimCoupon(id: won.id)
        persistForCurrentUser()
        return won
    }

    public func isMissionClaimed(_ missionId: String) -> Bool {
        claimedMissionIds.contains(missionId)
    }

    @discardableResult
    public func claimMissionReward(_ mission: RescueMissionItem) -> Bool {
        guard !claimedMissionIds.contains(mission.id) else { return false }
        claimedMissionIds.insert(mission.id)
        ecoPoints += mission.rewardPoints
        persistForCurrentUser()
        return true
    }

    public func recordRescueImpact(savedSatang: Int, co2Grams: Int = 800, bonusPoints: Int = 20) {
        totalSavedSatang += max(0, savedSatang)
        totalCo2Grams += max(0, co2Grams)
        ecoPoints += max(0, bonusPoints)
        persistForCurrentUser()
    }

    public func resetForCurrentUser() {
        streakDays = 5
        ecoPoints = 420
        totalSavedSatang = 124_000
        totalCo2Grams = 8_400
        lastCheckInDayKey = nil
        lastLuckyBoxDayKey = nil
        todayLuckyCouponId = nil
        claimedMissionIds = []
        persistForCurrentUser()
    }

    public static func bangkokDayKey(for date: Date = Date()) -> String {
        let fmt = DateFormatter()
        fmt.calendar = Calendar(identifier: .gregorian)
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = TimeZone(identifier: "Asia/Bangkok") ?? .current
        fmt.dateFormat = "yyyy-MM-dd"
        return fmt.string(from: date)
    }

    // MARK: - Persistence

    private var storageKey: String {
        "\(keyPrefix)\(activeUserId ?? "guest")"
    }

    private func loadForCurrentUser() {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(PersistedRewards.self, from: data)
        else {
            streakDays = 5
            ecoPoints = 420
            totalSavedSatang = 124_000
            totalCo2Grams = 8_400
            lastCheckInDayKey = nil
            lastLuckyBoxDayKey = nil
            todayLuckyCouponId = nil
            claimedMissionIds = []
            return
        }
        streakDays = decoded.streakDays
        ecoPoints = decoded.ecoPoints
        totalSavedSatang = decoded.totalSavedSatang
        totalCo2Grams = decoded.totalCo2Grams
        lastCheckInDayKey = decoded.lastCheckInDayKey
        lastLuckyBoxDayKey = decoded.lastLuckyBoxDayKey
        todayLuckyCouponId = decoded.todayLuckyCouponId
        claimedMissionIds = Set(decoded.claimedMissionIds)
    }

    public func mergeFromCloud(streakDays remoteStreak: Int, ecoPoints remotePoints: Int, totalSavedSatang remoteSaved: Int, totalCo2Grams remoteCo2: Int) {
        streakDays = max(streakDays, remoteStreak)
        ecoPoints = max(ecoPoints, remotePoints)
        totalSavedSatang = max(totalSavedSatang, remoteSaved)
        totalCo2Grams = max(totalCo2Grams, remoteCo2)
        let payload = PersistedRewards(
            streakDays: streakDays,
            ecoPoints: ecoPoints,
            totalSavedSatang: totalSavedSatang,
            totalCo2Grams: totalCo2Grams,
            lastCheckInDayKey: lastCheckInDayKey,
            lastLuckyBoxDayKey: lastLuckyBoxDayKey,
            todayLuckyCouponId: todayLuckyCouponId,
            claimedMissionIds: Array(claimedMissionIds).sorted()
        )
        if let data = try? JSONEncoder().encode(payload) {
            defaults.set(data, forKey: storageKey)
        }
    }

    private func persistForCurrentUser() {
        let payload = PersistedRewards(
            streakDays: streakDays,
            ecoPoints: ecoPoints,
            totalSavedSatang: totalSavedSatang,
            totalCo2Grams: totalCo2Grams,
            lastCheckInDayKey: lastCheckInDayKey,
            lastLuckyBoxDayKey: lastLuckyBoxDayKey,
            todayLuckyCouponId: todayLuckyCouponId,
            claimedMissionIds: Array(claimedMissionIds).sorted()
        )
        if let data = try? JSONEncoder().encode(payload) {
            defaults.set(data, forKey: storageKey)
        }
        UserCloudStateSyncService.shared.scheduleCloudPush(uid: activeUserId, rewardsStore: self)
    }
}
