import SwiftUI

// MARK: - Data-Driven Promotions, Campaigns & App Highlights Catalog

public enum PromotionAudience: String, CaseIterable, Identifiable, Sendable {
    case all
    case free
    case deals
    case dietary
    case updates

    public var id: String { rawValue }

    @MainActor
    public var localizedTitle: String {
        switch self {
        case .all: return FL.t("ทั้งหมด", "All")
        case .free: return FL.t("ฟรี ฿0", "Free")
        case .deals: return FL.t("ลดราคา", "Deals")
        case .dietary: return FL.t("เฉพาะทาง", "Dietary")
        case .updates: return FL.t("ไฮไลต์", "Highlights")
        }
    }
}

public enum PromotionAction: Equatable, Sendable {
    case endingSoonDeals
    case freeMeals
    case category(FoodCategory)
    case dietary(DietaryTag)
    case allStoresDirectory
    case cityImpact3D
    case nearbyMapRadar
}

/// Distinct commercial poster art-direction layouts so every campaign card feels bespoke,
/// vibrant, uncropped, and handcrafted rather than a repetitive template.
public enum PromotionPosterStyle: String, CaseIterable, Sendable {
    /// Perforated scalloped coupon stub on left + golden NO.1 seal + circular price stamp (Ref 3 style)
    case scallopedTicket
    /// Full-bleed electric spotlight stage + contoured hero crest + frosted feature checklist (uncropped 3-dish showcase)
    case spotlightStage
    /// Center-bold white-outlined comic display + dual angled `+` voucher ribbons over sky/cloud scene (Ref 2 style)
    case dualVoucherBillboard
    /// Bold outlined headline + stacked geometric `+` perk cards + circular arrow CTA (Ref 4 style)
    case megaPerkStack
    /// Full-bleed festive drop burst + angled ribbon header + circular markdown seal + uncropped bursting bag
    case surpriseDropRibbon
}

public struct FoodLoopPromotion: Identifiable, Equatable, Sendable {
    public let id: String
    public let audience: PromotionAudience
    public let posterStyle: PromotionPosterStyle
    public let isFeatureHighlight: Bool
    public let headerActionTh: String
    public let headerActionEn: String
    public let stickerBadgeTh: String
    public let stickerBadgeEn: String
    public let stickerSymbol: String
    public let stickerHex: UInt32
    public let heroPunchTh: String
    public let heroPunchEn: String
    public let promoCodeBadge: String
    public let priceSealNowTh: String
    public let priceSealNowEn: String
    public let priceSealWasTh: String
    public let priceSealWasEn: String
    public let secondaryPerkTh: String
    public let secondaryPerkEn: String
    public let eyebrowTh: String
    public let eyebrowEn: String
    public let titleTh: String
    public let titleEn: String
    public let subtitleTh: String
    public let subtitleEn: String
    public let captionSourceTh: String
    public let captionSourceEn: String
    public let ctaTh: String
    public let ctaEn: String
    public let offerTagTh: String
    public let offerTagEn: String
    public let bannerAssetName: String
    public let splitLifestyleAssetName: String
    public let heroAssetName: String
    public let secondaryAssetName: String
    public let action: PromotionAction
    public let isLightCard: Bool
    public let gradientHexes: [UInt32]
    public let primaryBloomHex: UInt32
    public let secondaryBloomHex: UInt32
    public let accentHex: UInt32
    public let ctaTintHex: UInt32
    public let featuredInBanner: Bool

    @MainActor public var headerAction: String { FL.t(headerActionTh, headerActionEn) }
    @MainActor public var stickerBadge: String { FL.t(stickerBadgeTh, stickerBadgeEn) }
    @MainActor public var heroPunch: String { FL.t(heroPunchTh, heroPunchEn) }
    @MainActor public var priceSealNow: String { FL.t(priceSealNowTh, priceSealNowEn) }
    @MainActor public var priceSealWas: String { FL.t(priceSealWasTh, priceSealWasEn) }
    @MainActor public var secondaryPerk: String { FL.t(secondaryPerkTh, secondaryPerkEn) }
    @MainActor public var eyebrow: String { FL.t(eyebrowTh, eyebrowEn) }
    @MainActor public var title: String { FL.t(titleTh, titleEn) }
    @MainActor public var subtitle: String { FL.t(subtitleTh, subtitleEn) }
    @MainActor public var captionSource: String { FL.t(captionSourceTh, captionSourceEn) }
    @MainActor public var cta: String { FL.t(ctaTh, ctaEn) }
    @MainActor public var offerTag: String { FL.t(offerTagTh, offerTagEn) }
}

/// Deterministic bidirectional & infinite-ring index arithmetic for the auto-scrolling & manual-swipe carousel.
public enum PromotionCarouselNavigator {
    public static func nextIndex(after current: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return (current + 1) % count
    }

    public static func previousIndex(before current: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return (current - 1 + count) % count
    }

    /// 3-copy ring buffer so users can seamlessly swipe backward from slide 0
    /// and auto-scroll can glide continuously forward past the final slide without jumping back.
    public static func loopSlotCount(for count: Int) -> Int {
        guard count > 0 else { return 0 }
        return count > 1 ? count * 3 : 1
    }

    /// Starts in the middle copy of the 3x ring so both backward and forward neighbors exist immediately.
    public static func initialSlot(forLogicalIndex logical: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        let clamped = min(max(0, logical), count - 1)
        return count > 1 ? count + clamped : 0
    }

    public static func logicalIndex(forSlot slot: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return ((slot % count) + count) % count
    }

    /// Returns the equivalent middle-copy slot if `slot` has drifted into copy 0 or copy 2;
    /// returns `nil` when already inside the middle copy.
    public static func recenteredSlotIfNeeded(for slot: Int, count: Int) -> Int? {
        guard count > 1 else { return nil }
        if slot < count || slot >= count * 2 {
            return count + logicalIndex(forSlot: slot, count: count)
        }
        return nil
    }

    /// Picks the closest equivalent slot to `currentSlot` for a target logical slide index
    /// so tapping any indicator dot glides smoothly along the shortest path.
    public static func nearestSlot(from currentSlot: Int, toLogicalIndex targetLogical: Int, count: Int) -> Int {
        guard count > 1 else { return 0 }
        let normalizedTarget = ((targetLogical % count) + count) % count
        let candidates = [
            normalizedTarget,
            count + normalizedTarget,
            (count * 2) + normalizedTarget
        ]
        return candidates.min(by: { abs($0 - currentSlot) < abs($1 - currentSlot) }) ?? (count + normalizedTarget)
    }
}

public enum FoodLoopPromotionCatalog {
    /// Curated mix of 5 vibrant offers + 2 standout FoodLoop feature highlights (7 spotlight banners, 8 hub cards),
    /// each styled with one of 4 bespoke commercial campaign poster layouts & live Bangkok inventory metrics.
    public static let allPromotions: [FoodLoopPromotion] = [
        FoodLoopPromotion(
            id: "promo_last_hour_flash",
            audience: .deals,
            posterStyle: .scallopedTicket,
            isFeatureHighlight: false,
            headerActionTh: "จองเลย",
            headerActionEn: "Order Now",
            stickerBadgeTh: "โค้งสุดท้ายวันนี้",
            stickerBadgeEn: "LAST-HOUR FLASH",
            stickerSymbol: "flame.fill",
            stickerHex: 0xE62E19,
            heroPunchTh: "ลดสูงสุด 60%",
            heroPunchEn: "UP TO 60% OFF",
            promoCodeBadge: "FLASH60",
            priceSealNowTh: "เริ่ม 49 บ.",
            priceSealNowEn: "From ฿49",
            priceSealWasTh: "120 บ.",
            priceSealWasEn: "฿120",
            secondaryPerkTh: "จองแล้วรับทันที",
            secondaryPerkEn: "Instant QR",
            eyebrowTh: "โปรโค้งสุดท้ายวันนี้",
            eyebrowEn: "LAST-HOUR FLASH",
            titleTh: "อิ่มคุ้มก่อนปิดร้าน ลดสูงสุด 60% · จองรับได้ทันที",
            titleEn: "Up to 60% Off Before Close · Instant QR Pickup",
            subtitleTh: "เมนูดังใกล้ปิดรับทั่วกรุงเทพฯ",
            subtitleEn: "Hot dishes closing soon across Bangkok",
            captionSourceTh: "โปรโมชัน · FoodLoop",
            captionSourceEn: "Promotion · FoodLoop",
            ctaTh: "จองดีลเลย",
            ctaEn: "Order Now",
            offerTagTh: "ลดสูงสุด 60%",
            offerTagEn: "Up to -60%",
            bannerAssetName: "PromoBannerFlash",
            splitLifestyleAssetName: "QuickTileHotDeals",
            heroAssetName: "FoodKrapow",
            secondaryAssetName: "FoodMangoStickyRice",
            action: .endingSoonDeals,
            isLightCard: false,
            gradientHexes: [0xFF3326, 0xFF631A, 0xFF941F],
            primaryBloomHex: 0xFFF0B3,
            secondaryBloomHex: 0xA61C0A,
            accentHex: 0xFFE866,
            ctaTintHex: 0xD92B11,
            featuredInBanner: true
        ),
        FoodLoopPromotion(
            id: "promo_free_community",
            audience: .free,
            posterStyle: .dualVoucherBillboard,
            isFeatureHighlight: false,
            headerActionTh: "รับฟรีเลย",
            headerActionEn: "Claim Free",
            stickerBadgeTh: "ปันอิ่มฟรีกับ FoodLoop",
            stickerBadgeEn: "FREE WITH FOODLOOP",
            stickerSymbol: "gift.fill",
            stickerHex: 0x008A45,
            heroPunchTh: "ฟรี ฿0 ทุกวัน*",
            heroPunchEn: "FREE ฿0 DAILY*",
            promoCodeBadge: "FREE0",
            priceSealNowTh: "0 บ.",
            priceSealNowEn: "฿0",
            priceSealWasTh: "แบ่งปันฟรี",
            priceSealWasEn: "Free Share",
            secondaryPerkTh: "รับด้วย QR ฟรี",
            secondaryPerkEn: "Instant QR",
            eyebrowTh: "ปันอิ่มฟรีทุกวัน",
            eyebrowEn: "DAILY FREE MEALS",
            titleTh: "แบ่งปันมื้ออร่อย ไม่มีค่าใช้จ่าย · ข้าวกล่อง & เบเกอรี่",
            titleEn: "Quality Meals Shared Free · Bento, Bakery & Fruit",
            subtitleTh: "จองฟรีและรับอาหารด้วย QR ที่ร้านใกล้คุณ",
            subtitleEn: "Reserve at ฿0 with instant counter QR",
            captionSourceTh: "ปันอิ่มฟรี · FoodLoop",
            captionSourceEn: "Free Share · FoodLoop",
            ctaTh: "รับฟรีเลย!",
            ctaEn: "Claim Free!",
            offerTagTh: "ฟรี · ฿0",
            offerTagEn: "Free · ฿0",
            bannerAssetName: "PromoBannerFree",
            splitLifestyleAssetName: "QuickTileFree",
            heroAssetName: "FoodBakeryBox",
            secondaryAssetName: "FoodFruitBox",
            action: .freeMeals,
            isLightCard: false,
            gradientHexes: [0x048751, 0x10B06A, 0x3BD18D],
            primaryBloomHex: 0xC6FFE2,
            secondaryBloomHex: 0x06483B,
            accentHex: 0xFF3B2F,
            ctaTintHex: 0x048744,
            featuredInBanner: true
        ),
        FoodLoopPromotion(
            id: "promo_all_stores_50_districts",
            audience: .updates,
            posterStyle: .spotlightStage,
            isFeatureHighlight: true,
            headerActionTh: "สำรวจทุกร้าน",
            headerActionEn: "Browse Stores",
            stickerBadgeTh: "ฟีเจอร์ใหม่ · 50 เขต กทม.",
            stickerBadgeEn: "NEW · ALL 50 DISTRICTS",
            stickerSymbol: "sparkles",
            stickerHex: 0x0C3BB8,
            heroPunchTh: "59 ร้านดัง",
            heroPunchEn: "59 STORES",
            promoCodeBadge: "BKK50",
            priceSealNowTh: "เช็กเมนูพร้อมจองทุกสาขา",
            priceSealNowEn: "Live dishes at every branch",
            priceSealWasTh: "กดแจ้งเตือนเมื่อหลุดจอง",
            priceSealWasEn: "Instant restock waitlist",
            secondaryPerkTh: "ดูเมนูครบทุกร้านพันธมิตร",
            secondaryPerkEn: "Every Full Partner Menu",
            eyebrowTh: "ฟีเจอร์ใหม่ · ครบ 50 เขต",
            eyebrowEn: "NEW · ALL 50 DISTRICTS",
            titleTh: "ดูเมนูครบทุกร้านพันธมิตรทั่วกรุงเทพฯ พร้อมกดแจ้งเตือน",
            titleEn: "Explore Full Menus of Every Bangkok Partner Store",
            subtitleTh: "เช็กทุกเมนูพร้อมจองและรายการหลุดจองได้ทันที",
            subtitleEn: "View every dish & join instant waitlist alerts",
            captionSourceTh: "ฟีเจอร์ใหม่ · FoodLoop",
            captionSourceEn: "New Feature · FoodLoop",
            ctaTh: "สำรวจเมนูทุกร้าน",
            ctaEn: "Explore Menus",
            offerTagTh: "59+ ร้านดัง",
            offerTagEn: "59+ Stores",
            bannerAssetName: "PromoBannerAllStores",
            splitLifestyleAssetName: "QuickTileNearby",
            heroAssetName: "FoodKhaoManGai",
            secondaryAssetName: "FoodPadThai",
            action: .allStoresDirectory,
            isLightCard: false,
            gradientHexes: [0x0C63FF, 0x168BFF, 0x38BDF8],
            primaryBloomHex: 0xD4F1FF,
            secondaryBloomHex: 0x0A3AB0,
            accentHex: 0x1D4ED8,
            ctaTintHex: 0x0E52DB,
            featuredInBanner: true
        ),
        FoodLoopPromotion(
            id: "promo_bakery_cafe",
            audience: .deals,
            posterStyle: .scallopedTicket,
            isFeatureHighlight: false,
            headerActionTh: "สั่งเลย",
            headerActionEn: "Order Now",
            stickerBadgeTh: "เบเกอรี่รอบบ่าย",
            stickerBadgeEn: "CAFÉ BREAK",
            stickerSymbol: "cup.and.saucer.fill",
            stickerHex: 0xD95800,
            heroPunchTh: "ลดครึ่งราคา",
            heroPunchEn: "50% OFF",
            promoCodeBadge: "CAFE35",
            priceSealNowTh: "เริ่ม 35 บ.",
            priceSealNowEn: "From ฿35",
            priceSealWasTh: "85 บ.",
            priceSealWasEn: "฿85",
            secondaryPerkTh: "อบสดทุกบ่าย",
            secondaryPerkEn: "Baked Fresh",
            eyebrowTh: "เบเกอรี่ & คาเฟ่รอบบ่าย",
            eyebrowEn: "BAKERY & CAFÉ BREAK",
            titleTh: "ครัวซองต์ ชอร์ตเค้ก & มัทฉะ ครึ่งราคาจากคาเฟ่ดัง",
            titleEn: "Artisan Croissants, Shortcake & Matcha 50% Off",
            subtitleTh: "อบสดวันต่อวัน รับง่ายใกล้ BTS/MRT",
            subtitleEn: "Fresh daily pastries from Bangkok cafés",
            captionSourceTh: "โปรเบเกอรี่ · FoodLoop",
            captionSourceEn: "Café Deal · FoodLoop",
            ctaTh: "สั่งเบเกอรี่",
            ctaEn: "Shop Café",
            offerTagTh: "เริ่มต้น ฿35",
            offerTagEn: "From ฿35",
            bannerAssetName: "PromoBannerBakery",
            splitLifestyleAssetName: "QuickTileBakery",
            heroAssetName: "FoodCroissant",
            secondaryAssetName: "FoodThaiTea",
            action: .category(.bakery),
            isLightCard: false,
            gradientHexes: [0xE65C00, 0xFF8811, 0xFFB81C],
            primaryBloomHex: 0xFFF7CC,
            secondaryBloomHex: 0x9C3D00,
            accentHex: 0xFFEA75,
            ctaTintHex: 0xCC4B00,
            featuredInBanner: true
        ),
        FoodLoopPromotion(
            id: "promo_dietary_veggie",
            audience: .dietary,
            posterStyle: .dualVoucherBillboard,
            isFeatureHighlight: false,
            headerActionTh: "เลือกเลย",
            headerActionEn: "Pick Healthy",
            stickerBadgeTh: "อร่อยมั่นใจสายสุขภาพ",
            stickerBadgeEn: "SAFE HEALTHY PICKS",
            stickerSymbol: "leaf.fill",
            stickerHex: 0x007A5E,
            heroPunchTh: "ฮาลาล · เจ สดใหม่*",
            heroPunchEn: "HALAL · VEG FRESH*",
            promoCodeBadge: "SAFE100",
            priceSealNowTh: "ปลอดภัย",
            priceSealNowEn: "Safe",
            priceSealWasTh: "กรองภูมิแพ้",
            priceSealWasEn: "Allergy Filter",
            secondaryPerkTh: "กรองภูมิแพ้อัตโนมัติ",
            secondaryPerkEn: "Auto-Filtered",
            eyebrowTh: "ฮาลาล · มังสวิรัติ · สุขภาพ",
            eyebrowEn: "HALAL · VEGGIE · FRESH",
            titleTh: "คัดเมนูปลอดภัย ตรงสายสุขภาพ · กรองภูมิแพ้อัตโนมัติ",
            titleEn: "Halal, Veggie & Allergy-Safe Picks Auto-Filtered",
            subtitleTh: "มั่นใจทุกจานด้วยมาตรฐานข้อมูลสารก่อภูมิแพ้",
            subtitleEn: "Matched automatically to your allergy profile",
            captionSourceTh: "เมนูเฉพาะทาง · FoodLoop",
            captionSourceEn: "Dietary · FoodLoop",
            ctaTh: "ดูเมนูสุขภาพ!",
            ctaEn: "Browse Picks!",
            offerTagTh: "คัดสดวันนี้",
            offerTagEn: "Fresh Today",
            bannerAssetName: "PromoBannerDietary",
            splitLifestyleAssetName: "QuickTileFree",
            heroAssetName: "FoodSaladBowl",
            secondaryAssetName: "FoodFruitBox",
            action: .dietary(.vegetarian),
            isLightCard: false,
            gradientHexes: [0x007A6B, 0x0AA68D, 0x26C9A6],
            primaryBloomHex: 0xC5FBE0,
            secondaryBloomHex: 0x044C47,
            accentHex: 0x046E42,
            ctaTintHex: 0x036B58,
            featuredInBanner: true
        ),
        FoodLoopPromotion(
            id: "promo_mystery_eco",
            audience: .updates,
            posterStyle: .surpriseDropRibbon,
            isFeatureHighlight: false,
            headerActionTh: "จองถุงสุ่ม",
            headerActionEn: "Grab a Bag",
            stickerBadgeTh: "SURPRISE DROP · BYOC",
            stickerBadgeEn: "SURPRISE DROP · BYOC",
            stickerSymbol: "gift.fill",
            stickerHex: 0xD91A7A,
            heroPunchTh: "ถุงสุ่มรักษ์โลก",
            heroPunchEn: "MYSTERY BAG",
            promoCodeBadge: "BYOC50",
            priceSealNowTh: "59 บ.",
            priceSealNowEn: "฿59",
            priceSealWasTh: "มูลค่า 150 บ.",
            priceSealWasEn: "Worth ฿150",
            secondaryPerkTh: "พกกล่องลดพลาสติก",
            secondaryPerkEn: "Bring Your Container",
            eyebrowTh: "ถุงสุ่มรักษ์โลก · BYOC",
            eyebrowEn: "ZERO-WASTE · BYOC",
            titleTh: "กล่องสุ่มอาหารดี คุ้มเกินราคา · นำกล่องมาเองลดพลาสติก",
            titleEn: "Zero-Waste Surprise Bags · Bring Your Own Container",
            subtitleTh: "รวมเมนูอร่อยคัดพิเศษจากร้านดัง จำนวนจำกัดทุกวัน",
            subtitleEn: "Curated chef surplus drops in limited quantities",
            captionSourceTh: "รักษ์โลก · FoodLoop",
            captionSourceEn: "Zero-Waste · FoodLoop",
            ctaTh: "จองถุงสุ่มเลย!",
            ctaEn: "Grab a Bag!",
            offerTagTh: "จำนวนจำกัด",
            offerTagEn: "Limited Drops",
            bannerAssetName: "PromoBannerMystery",
            splitLifestyleAssetName: "QuickTileAll",
            heroAssetName: "FoodBakeryBox",
            secondaryAssetName: "FoodKrapow",
            action: .category(.mixedBox),
            isLightCard: false,
            gradientHexes: [0x8B2CE8, 0xD926AA, 0xFF3D8B],
            primaryBloomHex: 0xFFE3D4,
            secondaryBloomHex: 0x5C12A3,
            accentHex: 0xFFE95C,
            ctaTintHex: 0x9B1FD6,
            featuredInBanner: true
        ),
        FoodLoopPromotion(
            id: "promo_nearby_map_radar",
            audience: .updates,
            posterStyle: .megaPerkStack,
            isFeatureHighlight: true,
            headerActionTh: "เปิดแผนที่",
            headerActionEn: "Open Map",
            stickerBadgeTh: "LIVE PICKUP MAP",
            stickerBadgeEn: "LIVE PICKUP MAP",
            stickerSymbol: "mappin.and.ellipse",
            stickerHex: 0x0E5C8A,
            heroPunchTh: "แผนที่สดใกล้คุณ",
            heroPunchEn: "LIVE MAP RADAR",
            promoCodeBadge: "MAP50",
            priceSealNowTh: "50 เขต",
            priceSealNowEn: "50 Dist.",
            priceSealWasTh: "เดินรับง่าย",
            priceSealWasEn: "Walk ETA",
            secondaryPerkTh: "เช็กระยะเดินเท้าจริง",
            secondaryPerkEn: "Live Walking ETA",
            eyebrowTh: "แผนที่สด · รับเองใกล้คุณ",
            eyebrowEn: "LIVE PICKUP MAP",
            titleTh: "ปักหมุดดูร้านอาหารและราคาบนแผนที่ เช็กระยะเดินได้ทันที",
            titleEn: "Spot Live Surplus Pins & Walking ETA on the Map",
            subtitleTh: "ดูจุดรับอาหารพร้อมเวลารับรอบตัวคุณ",
            subtitleEn: "Check walking ETA and open counters around you",
            captionSourceTh: "แผนที่สด · FoodLoop",
            captionSourceEn: "Live Map · FoodLoop",
            ctaTh: "เปิดแผนที่เลย!",
            ctaEn: "Open Map!",
            offerTagTh: "แผนที่สด",
            offerTagEn: "Live Map",
            bannerAssetName: "PromoBannerAllStores",
            splitLifestyleAssetName: "QuickTileNearby",
            heroAssetName: "FoodPadThai",
            secondaryAssetName: "FoodKhaoManGai",
            action: .nearbyMapRadar,
            isLightCard: false,
            gradientHexes: [0x0891B2, 0x06B6D4, 0x22D3EE],
            primaryBloomHex: 0xD4F6FF,
            secondaryBloomHex: 0x066D8A,
            accentHex: 0xFFE94A,
            ctaTintHex: 0x0886A8,
            featuredInBanner: false
        ),
        FoodLoopPromotion(
            id: "promo_city_impact_3d",
            audience: .updates,
            posterStyle: .megaPerkStack,
            isFeatureHighlight: true,
            headerActionTh: "เปิดสวน 3D",
            headerActionEn: "Explore 3D",
            stickerBadgeTh: "สวนรักษ์โลก 3 มิติ · กทม.",
            stickerBadgeEn: "3D ECO GARDEN · BKK",
            stickerSymbol: "sparkles",
            stickerHex: 0x067C3F,
            heroPunchTh: "502+ ชุดแล้ว",
            heroPunchEn: "502+ RESCUED",
            promoCodeBadge: "ECO3D",
            priceSealNowTh: "มื้ออร่อยที่ชาวกทม. ช่วยกันทานหมด",
            priceSealNowEn: "Meals saved across Bangkok",
            priceSealWasTh: "ยืนยัน QR จริง",
            priceSealWasEn: "QR Verified",
            secondaryPerkTh: "สวน 3D เติบโตจริง",
            secondaryPerkEn: "Live 3D Forest",
            eyebrowTh: "อัปเดตชุมชน · สวนรักษ์โลก 3D",
            eyebrowEn: "COMMUNITY · 3D ECO GARDEN",
            titleTh: "ช่วยลดอาหารเหลือทั่วกรุง ดูสวน 3 มิติค่อย ๆ โตขึ้นจริง",
            titleEn: "Watch Bangkok's Living 3D Eco-Garden Grow With Every Meal",
            subtitleTh: "ทุกการรับอาหารช่วยลดคาร์บอนและสร้างพื้นที่สีเขียว",
            subtitleEn: "Real QR-verified community impact in 3D",
            captionSourceTh: "อัปเดตชุมชน · FoodLoop",
            captionSourceEn: "Community · FoodLoop",
            ctaTh: "เปิดสวน 3D",
            ctaEn: "Explore 3D",
            offerTagTh: "ยืนยัน QR จริง",
            offerTagEn: "QR Verified",
            bannerAssetName: "PromoBannerEco3D",
            splitLifestyleAssetName: "QuickTileAll",
            heroAssetName: "FoodMangoStickyRice",
            secondaryAssetName: "FoodSaladBowl",
            action: .cityImpact3D,
            isLightCard: false,
            gradientHexes: [0x00A86B, 0x0EC780, 0x34D399],
            primaryBloomHex: 0xFFF0B3,
            secondaryBloomHex: 0x057A4B,
            accentHex: 0xFFE94A,
            ctaTintHex: 0x059669,
            featuredInBanner: true
        )
    ]

    public static var bannerPromotions: [FoodLoopPromotion] {
        allPromotions.filter(\.featuredInBanner)
    }

    /// Computes live matching bookable dishes for any promotion so counts are always real & accurate.
    public static func matchingListings(
        for promo: FoodLoopPromotion,
        in listings: [FoodListing],
        now: Date = Date()
    ) -> [FoodListing] {
        let bookable = listings.filter { $0.isBookable(at: now) }
        switch promo.action {
        case .endingSoonDeals:
            return bookable
                .filter { $0.priceMode == .discounted }
                .sorted { $0.pickupEndAt < $1.pickupEndAt }
        case .freeMeals:
            return bookable.filter { $0.priceMode == .free }
        case .category(let cat):
            return bookable.filter { $0.category == cat }
        case .dietary(let tag):
            return bookable.filter { DietaryTag.inferredTags(for: $0).contains(tag) }
        case .allStoresDirectory, .cityImpact3D, .nearbyMapRadar:
            return bookable
        }
    }

    @MainActor
    public static func liveBadgeMetric(
        for promo: FoodLoopPromotion,
        in listings: [FoodListing],
        partnerCount: Int,
        cityRescuedUnits: Int
    ) -> String? {
        switch promo.action {
        case .allStoresDirectory:
            return FL.t("\(partnerCount) ร้าน · 50 เขต", "\(partnerCount) stores · 50 districts")
        case .cityImpact3D:
            guard cityRescuedUnits > 0 else { return nil }
            return FL.t("ช่วยลดไปแล้ว \(cityRescuedUnits) มื้อ", "\(cityRescuedUnits) meals saved")
        case .nearbyMapRadar:
            let open = listings.filter { $0.isBookable() }.count
            return open > 0 ? FL.t("\(open) จุดรับใกล้คุณ", "\(open) live pins") : nil
        case .endingSoonDeals, .freeMeals, .category, .dietary:
            let count = matchingListings(for: promo, in: listings).count
            return count > 0 ? FL.t("\(count) เมนูพร้อมรับ", "\(count) dishes ready") : nil
        }
    }
}

