import Foundation
import Observation

// MARK: - FoodLoop Interactive Discount Coupons & Promo Vouchers

public enum CouponDiscountRule: Codable, Equatable, Hashable, Sendable {
    /// Fixed THB discount stored in integer satang (e.g., 2000 = ฿20.00).
    case fixedSatang(Int)
    /// Percentage discount with a maximum cap in integer satang (e.g., 15% up to ฿35).
    case percentOff(percent: Int, maxCapSatang: Int)
}

public enum CouponScope: String, Codable, Equatable, Hashable, Sendable {
    case allDiscounted
    case bakeryOnly
    case cookedMealOnly
    case dietaryHealthy
    case ecoBYOC
}

public struct FoodLoopCoupon: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public let code: String
    public let badgeTh: String
    public let badgeEn: String
    public let valueLabelTh: String
    public let valueLabelEn: String
    public let titleTh: String
    public let titleEn: String
    public let conditionTh: String
    public let conditionEn: String
    public let rule: CouponDiscountRule
    public let minSpendSatang: Int
    public let scope: CouponScope
    public let accentHex: UInt32
    public let secondaryHex: UInt32
    public let symbol: String
    /// Visual progress ratio (0.0...1.0) showing how fast daily quota is being claimed.
    public let claimedRatio: Double
    public let expiresLabelTh: String
    public let expiresLabelEn: String

    @MainActor public var badge: String { FL.t(badgeTh, badgeEn) }
    @MainActor public var valueLabel: String { FL.t(valueLabelTh, valueLabelEn) }
    @MainActor public var title: String { FL.t(titleTh, titleEn) }
    @MainActor public var condition: String { FL.t(conditionTh, conditionEn) }
    @MainActor public var expiresLabel: String { FL.t(expiresLabelTh, expiresLabelEn) }
}

public enum CouponClaimOutcome: Equatable, Sendable {
    case claimed(FoodLoopCoupon)
    case alreadyClaimed(FoodLoopCoupon)
    case alreadyRedeemed(FoodLoopCoupon)
    case invalidCode
}

public enum FoodLoopCouponCatalog {
    public static let allCoupons: [FoodLoopCoupon] = [
        FoodLoopCoupon(
            id: "cpn_rescue20",
            code: "RESCUE20",
            badgeTh: "ฮอตวันนี้",
            badgeEn: "HOT PICK",
            valueLabelTh: "ลด ฿20",
            valueLabelEn: "฿20 OFF",
            titleTh: "ลดทันที ฿20 ทุกเมนูอร่อย",
            titleEn: "฿20 off any meal today",
            conditionTh: "ขั้นต่ำ ฿60 · ใช้ได้ทุกร้าน",
            conditionEn: "Min ฿60 · All partner stores",
            rule: .fixedSatang(2_000),
            minSpendSatang: 6_000,
            scope: .allDiscounted,
            accentHex: 0x0E6B3C,
            secondaryHex: 0x169856,
            symbol: "ticket.fill",
            claimedRatio: 0.84,
            expiresLabelTh: "ใช้ได้ถึงเที่ยงคืนนี้",
            expiresLabelEn: "Valid until midnight"
        ),
        FoodLoopCoupon(
            id: "cpn_flash15",
            code: "FLASH15",
            badgeTh: "โค้งสุดท้าย",
            badgeEn: "FLASH BONUS",
            valueLabelTh: "ลดเพิ่ม 15%",
            valueLabelEn: "EXTRA 15%",
            titleTh: "ลดออนท็อปดีลก่อนร้านปิด",
            titleEn: "Extra savings before closing",
            conditionTh: "ขั้นต่ำ ฿50 · สูงสุด ฿35",
            conditionEn: "Min ฿50 · Cap ฿35",
            rule: .percentOff(percent: 15, maxCapSatang: 3_500),
            minSpendSatang: 5_000,
            scope: .allDiscounted,
            accentHex: 0xC62828,
            secondaryHex: 0xEA580C,
            symbol: "flame.fill",
            claimedRatio: 0.91,
            expiresLabelTh: "รอบด่วนใกล้หมดสิทธิ์",
            expiresLabelEn: "Ending soon today"
        ),
        FoodLoopCoupon(
            id: "cpn_bakery25",
            code: "BAKERY25",
            badgeTh: "สายคาเฟ่",
            badgeEn: "CAFÉ BREAK",
            valueLabelTh: "ลด ฿25",
            valueLabelEn: "฿25 OFF",
            titleTh: "เบเกอรี่ & เค้กอบสดวันนี้",
            titleEn: "Artisan Bakery & Pastry",
            conditionTh: "ขั้นต่ำ ฿80 · หมวดเบเกอรี่",
            conditionEn: "Min ฿80 · Bakery & Café",
            rule: .fixedSatang(2_500),
            minSpendSatang: 8_000,
            scope: .bakeryOnly,
            accentHex: 0xB45309,
            secondaryHex: 0xD97706,
            symbol: "cup.and.saucer.fill",
            claimedRatio: 0.72,
            expiresLabelTh: "ใช้ได้ 3 วัน",
            expiresLabelEn: "Valid 3 days"
        ),
        FoodLoopCoupon(
            id: "cpn_byoc10",
            code: "BYOC10",
            badgeTh: "รักษ์โลก ♻️",
            badgeEn: "ECO BYOC",
            valueLabelTh: "ลด ฿10",
            valueLabelEn: "฿10 OFF",
            titleTh: "พกกล่องมาเอง ลดเพิ่มเลย",
            titleEn: "Bring your own box & save",
            conditionTh: "ขั้นต่ำ ฿35 · ลดพลาสติก",
            conditionEn: "Min ฿35 · Zero single-use",
            rule: .fixedSatang(1_000),
            minSpendSatang: 3_500,
            scope: .ecoBYOC,
            accentHex: 0x15803D,
            secondaryHex: 0x22C55E,
            symbol: "leaf.fill",
            claimedRatio: 0.64,
            expiresLabelTh: "ไม่จำกัดวันใช้",
            expiresLabelEn: "Always active"
        ),
        FoodLoopCoupon(
            id: "cpn_halal20",
            code: "HEALTHY20",
            badgeTh: "ฮาลาล · เจ",
            badgeEn: "HEALTHY",
            valueLabelTh: "ลด ฿20",
            valueLabelEn: "฿20 OFF",
            titleTh: "เมนูสุขภาพ ฮาลาล & มังสวิรัติ",
            titleEn: "Halal, Veg & Clean Eats",
            conditionTh: "ขั้นต่ำ ฿65 · กรองภูมิแพ้",
            conditionEn: "Min ฿65 · Allergen safe",
            rule: .fixedSatang(2_000),
            minSpendSatang: 6_500,
            scope: .dietaryHealthy,
            accentHex: 0x0F766E,
            secondaryHex: 0x14B8A6,
            symbol: "checkmark.shield.fill",
            claimedRatio: 0.58,
            expiresLabelTh: "ใช้ได้ 7 วัน",
            expiresLabelEn: "Valid 7 days"
        ),
        FoodLoopCoupon(
            id: "cpn_first30",
            code: "FIRST30",
            badgeTh: "สมาชิกใหม่",
            badgeEn: "WELCOME",
            valueLabelTh: "ลด ฿30",
            valueLabelEn: "฿30 OFF",
            titleTh: "ของขวัญต้อนรับสมาชิกใหม่",
            titleEn: "Welcome gift for your first order",
            conditionTh: "ขั้นต่ำ ฿90 · 1 สิทธิ์/บัญชี",
            conditionEn: "Min ฿90 · 1x per account",
            rule: .fixedSatang(3_000),
            minSpendSatang: 9_000,
            scope: .allDiscounted,
            accentHex: 0x1D4ED8,
            secondaryHex: 0x3B82F6,
            symbol: "sparkles",
            claimedRatio: 0.78,
            expiresLabelTh: "สำหรับออร์เดอร์แรก",
            expiresLabelEn: "First paid order"
        )
    ]

    /// Exclusive mystery vouchers unlocked via the Daily Lucky Rescue Box (`กล่องสุ่มส่วนลดประจำวัน`).
    public static let mysteryCoupons: [FoodLoopCoupon] = [
        FoodLoopCoupon(
            id: "cpn_lucky35",
            code: "LUCKY35",
            badgeTh: "กล่องสุ่มลับ ✨",
            badgeEn: "LUCKY DROP ✨",
            valueLabelTh: "ลด ฿35",
            valueLabelEn: "฿35 OFF",
            titleTh: "รางวัลกล่องสุ่มลับ ลดทันที ฿35",
            titleEn: "Mystery Box VIP — ฿35 Off",
            conditionTh: "ขั้นต่ำ ฿80 · ใช้ได้ทุกร้าน",
            conditionEn: "Min ฿80 · All partner stores",
            rule: .fixedSatang(3_500),
            minSpendSatang: 8_000,
            scope: .allDiscounted,
            accentHex: 0xD97706,
            secondaryHex: 0xF59E0B,
            symbol: "gift.fill",
            claimedRatio: 0.96,
            expiresLabelTh: "สิทธิ์พิเศษวันนี้เท่านั้น",
            expiresLabelEn: "Exclusive today only"
        ),
        FoodLoopCoupon(
            id: "cpn_vipbakery30",
            code: "VIPBAKERY30",
            badgeTh: "กล่องสุ่มคาเฟ่ ☕",
            badgeEn: "CAFÉ JACKPOT",
            valueLabelTh: "ลด ฿30",
            valueLabelEn: "฿30 OFF",
            titleTh: "คูปองลับสายเบเกอรี่ & คาเฟ่ดัง",
            titleEn: "Secret Artisan Café Jackpot",
            conditionTh: "ขั้นต่ำ ฿75 · หมวดเบเกอรี่",
            conditionEn: "Min ฿75 · Bakery & Café",
            rule: .fixedSatang(3_000),
            minSpendSatang: 7_500,
            scope: .bakeryOnly,
            accentHex: 0xB45309,
            secondaryHex: 0xF59E0B,
            symbol: "birthday.cake.fill",
            claimedRatio: 0.94,
            expiresLabelTh: "สิทธิ์พิเศษวันนี้เท่านั้น",
            expiresLabelEn: "Exclusive today only"
        ),
        FoodLoopCoupon(
            id: "cpn_eco25",
            code: "ECO25",
            badgeTh: "รางวัลรักษ์โลก 🌿",
            badgeEn: "ECO JACKPOT",
            valueLabelTh: "ลดเพิ่ม 25%",
            valueLabelEn: "EXTRA 25%",
            titleTh: "โบนัสลดเพิ่มพิเศษสายรักษ์โลก",
            titleEn: "Super Eco-Rescuer 25% Stack",
            conditionTh: "ขั้นต่ำ ฿60 · สูงสุด ฿45",
            conditionEn: "Min ฿60 · Cap ฿45",
            rule: .percentOff(percent: 25, maxCapSatang: 4_500),
            minSpendSatang: 6_000,
            scope: .allDiscounted,
            accentHex: 0x0E623B,
            secondaryHex: 0x1EA65B,
            symbol: "sparkles",
            claimedRatio: 0.95,
            expiresLabelTh: "สิทธิ์พิเศษวันนี้เท่านั้น",
            expiresLabelEn: "Exclusive today only"
        ),
        FoodLoopCoupon(
            id: "cpn_loopbkk30",
            code: "LOOPBKK30",
            badgeTh: "ชวนเพื่อน 🎁",
            badgeEn: "FRIEND PERK",
            valueLabelTh: "ลด ฿30",
            valueLabelEn: "฿30 OFF",
            titleTh: "โค้ดพิเศษจากเพื่อนชาว FoodLoop",
            titleEn: "Friend Invite Welcome Perk",
            conditionTh: "ขั้นต่ำ ฿80 · ใช้ได้ทุกร้าน",
            conditionEn: "Min ฿80 · All partner stores",
            rule: .fixedSatang(3_000),
            minSpendSatang: 8_000,
            scope: .allDiscounted,
            accentHex: 0x0E623B,
            secondaryHex: 0x1EA65B,
            symbol: "person.2.fill",
            claimedRatio: 0.88,
            expiresLabelTh: "ใช้ได้ 14 วัน",
            expiresLabelEn: "Valid 14 days"
        )
    ]

    public static var allRecognizedCoupons: [FoodLoopCoupon] {
        allCoupons + mysteryCoupons
    }
}

// MARK: - Per-User Persisted Interactive Coupon Wallet Store

@MainActor
@Observable
public final class FoodLoopCouponStore {
    public static let shared = FoodLoopCouponStore()

    private let defaults: UserDefaults
    private let keyPrefix = "com.foodloop.coupons.v1."

    public private(set) var activeUserId: String?
    public private(set) var claimedCouponIds: Set<String> = []
    public private(set) var redeemedCouponIds: Set<String> = []
    public var lastToastMessage: String?

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        loadForCurrentUser()
    }

    /// Public catalog coupons plus any unlocked Mystery Lucky Box coupons for the active user.
    public var allCoupons: [FoodLoopCoupon] {
        let unlockedMystery = FoodLoopCouponCatalog.mysteryCoupons.filter {
            claimedCouponIds.contains($0.id) || redeemedCouponIds.contains($0.id)
        }
        return unlockedMystery + FoodLoopCouponCatalog.allCoupons
    }

    /// Claimed coupons that have not yet been redeemed.
    public var availableClaimedCoupons: [FoodLoopCoupon] {
        allCoupons.filter { claimedCouponIds.contains($0.id) && !redeemedCouponIds.contains($0.id) }
    }

    public var availableClaimedCount: Int {
        availableClaimedCoupons.count
    }

    public func isClaimed(_ couponId: String) -> Bool {
        claimedCouponIds.contains(couponId)
    }

    public func isRedeemed(_ couponId: String) -> Bool {
        redeemedCouponIds.contains(couponId)
    }

    public func switchUser(uid: String?) {
        activeUserId = uid
        loadForCurrentUser()
    }

    @discardableResult
    public func claimCoupon(id: String) -> CouponClaimOutcome {
        guard let coupon = FoodLoopCouponCatalog.allRecognizedCoupons.first(where: { $0.id == id }) else {
            return .invalidCode
        }
        if redeemedCouponIds.contains(coupon.id) {
            return .alreadyRedeemed(coupon)
        }
        if claimedCouponIds.contains(coupon.id) {
            return .alreadyClaimed(coupon)
        }
        claimedCouponIds.insert(coupon.id)
        persistForCurrentUser()
        return .claimed(coupon)
    }

    @discardableResult
    public func claimByCode(_ rawCode: String) -> CouponClaimOutcome {
        let normalized = rawCode
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
            .replacingOccurrences(of: " ", with: "")
        guard !normalized.isEmpty,
              let match = FoodLoopCouponCatalog.allRecognizedCoupons.first(where: { $0.code.uppercased() == normalized })
        else {
            return .invalidCode
        }
        return claimCoupon(id: match.id)
    }

    /// Collects all unclaimed, unredeemed public catalog coupons in 1 tap.
    @discardableResult
    public func claimAllAvailable() -> Int {
        var added = 0
        for coupon in FoodLoopCouponCatalog.allCoupons where !claimedCouponIds.contains(coupon.id) && !redeemedCouponIds.contains(coupon.id) {
            claimedCouponIds.insert(coupon.id)
            added += 1
        }
        if added > 0 {
            persistForCurrentUser()
        }
        return added
    }

    public func markRedeemed(id: String) {
        redeemedCouponIds.insert(id)
        persistForCurrentUser()
    }

    public func resetForCurrentUser() {
        claimedCouponIds.removeAll()
        redeemedCouponIds.removeAll()
        persistForCurrentUser()
    }

    // MARK: - Eligibility & Exact Integer Satang Discount Calculation

    /// Minimum payable satang after coupon discount on paid listings (฿5.00 floor to keep PromptPay QR valid).
    public static let minimumPayableFloorSatang: Int = 500

    public func isEligible(
        _ coupon: FoodLoopCoupon,
        for listing: FoodListing,
        quantity: Int
    ) -> Bool {
        guard !redeemedCouponIds.contains(coupon.id) else { return false }
        guard listing.priceMode == .discounted else { return false }
        let subtotal = max(0, listing.offerPriceSatang * max(1, quantity))
        guard subtotal >= coupon.minSpendSatang else { return false }

        switch coupon.scope {
        case .allDiscounted, .ecoBYOC:
            return true
        case .bakeryOnly:
            return listing.category == .bakery || listing.category == .beverage
        case .cookedMealOnly:
            return listing.category == .cookedMeal || listing.category == .mixedBox
        case .dietaryHealthy:
            let inferred = DietaryTag.inferredTags(for: listing)
            return inferred.contains(.halal)
                || inferred.contains(.vegetarian)
                || inferred.contains(.veganJay)
                || listing.category == .freshProduce
        }
    }

    public func discountSatang(
        for coupon: FoodLoopCoupon,
        listing: FoodListing,
        quantity: Int
    ) -> Int {
        guard isEligible(coupon, for: listing, quantity: quantity) else { return 0 }
        let subtotal = max(0, listing.offerPriceSatang * max(1, quantity))
        let rawDiscount: Int
        switch coupon.rule {
        case .fixedSatang(let amount):
            rawDiscount = amount
        case .percentOff(let percent, let maxCapSatang):
            let computed = Int((Double(subtotal) * Double(percent) / 100.0).rounded())
            // Round cleanly to nearest whole baht (100 satang)
            let roundedBaht = (computed / 100) * 100
            rawDiscount = min(maxCapSatang, max(100, roundedBaht))
        }
        let maxAllowed = max(0, subtotal - Self.minimumPayableFloorSatang)
        return min(rawDiscount, maxAllowed)
    }

    /// Returns all claimed & eligible coupons sorted by highest savings first.
    public func eligibleClaimedCoupons(
        for listing: FoodListing,
        quantity: Int
    ) -> [FoodLoopCoupon] {
        availableClaimedCoupons
            .filter { discountSatang(for: $0, listing: listing, quantity: quantity) > 0 }
            .sorted {
                discountSatang(for: $0, listing: listing, quantity: quantity)
                    > discountSatang(for: $1, listing: listing, quantity: quantity)
            }
    }

    public func bestEligibleClaimedCoupon(
        for listing: FoodListing,
        quantity: Int
    ) -> FoodLoopCoupon? {
        eligibleClaimedCoupons(for: listing, quantity: quantity).first
    }

    // MARK: - Persistence

    private var storageScopeKey: String {
        let uid = (activeUserId?.isEmpty == false) ? activeUserId! : "guest"
        return "\(keyPrefix)\(uid)"
    }

    private func loadForCurrentUser() {
        claimedCouponIds = Set(defaults.stringArray(forKey: "\(storageScopeKey).claimed") ?? [])
        redeemedCouponIds = Set(defaults.stringArray(forKey: "\(storageScopeKey).redeemed") ?? [])
    }

    public func mergeFromCloud(claimedIds: [String], redeemedIds: [String]) {
        claimedCouponIds.formUnion(claimedIds)
        redeemedCouponIds.formUnion(redeemedIds)
        defaults.set(Array(claimedCouponIds).sorted(), forKey: "\(storageScopeKey).claimed")
        defaults.set(Array(redeemedCouponIds).sorted(), forKey: "\(storageScopeKey).redeemed")
    }

    private func persistForCurrentUser() {
        defaults.set(Array(claimedCouponIds).sorted(), forKey: "\(storageScopeKey).claimed")
        defaults.set(Array(redeemedCouponIds).sorted(), forKey: "\(storageScopeKey).redeemed")
        UserCloudStateSyncService.shared.scheduleCloudPush(uid: activeUserId, couponStore: self)
    }
}
