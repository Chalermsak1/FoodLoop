import CoreLocation
import Foundation

// MARK: - Core Enums (Spec Section 5 & 8.5)

public enum PriceMode: String, Codable, CaseIterable, Sendable, Hashable {
    case free
    case discounted

    public var displayNameTh: String {
        switch self {
        case .free: return "แจกฟรี"
        case .discounted: return "ราคาพิเศษ"
        }
    }
}

public enum PaymentMethod: String, Codable, CaseIterable, Sendable, Hashable {
    case free
    case promptPayQR = "promptpay_qr"
    case payAtPickup = "pay_at_pickup"

    public var displayNameTh: String {
        switch self {
        case .free: return "แจกฟรี"
        case .promptPayQR: return "พร้อมเพย์ QR (PromptPay)"
        case .payAtPickup: return "ชำระ ณ จุดรับอาหาร"
        }
    }
}

public enum PaymentStatus: String, Codable, CaseIterable, Sendable, Hashable {
    case notRequired = "not_required"
    case pending
    case paid
    case refunded
    case expired

    public var displayNameTh: String {
        switch self {
        case .notRequired: return "ไม่มีค่าใช้จ่าย"
        case .pending: return "รอชำระเงิน"
        case .paid: return "ชำระผ่านพร้อมเพย์แล้ว"
        case .refunded: return "คืนเงินพร้อมเพย์แล้ว"
        case .expired: return "QR หมดอายุ"
        }
    }
}

public enum SimulatedThaiBank: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case kPlus = "K PLUS"
    case scbEasy = "SCB EASY"
    case krungthaiNext = "Krungthai NEXT"
    case krungsri = "KMA Krungsri"

    public var id: String { rawValue }

    public var accentHex: UInt32 {
        switch self {
        case .kPlus: return 0x138F2D
        case .scbEasy: return 0x4E2A84
        case .krungthaiNext: return 0x00A4E4
        case .krungsri: return 0xD98B00
        }
    }

    public var shortCode: String {
        switch self {
        case .kPlus: return "KBANK"
        case .scbEasy: return "SCB"
        case .krungthaiNext: return "KTB"
        case .krungsri: return "BAY"
        }
    }
}

public struct PromptPayTransaction: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public var referenceCode: String
    public var slipNumber: String?
    public var reservationId: String?
    public var reservationReferenceCode: String?
    public var listingId: String
    public var listingTitle: String
    public var providerId: String
    public var providerName: String
    public var seekerUid: String
    public var quantity: Int
    public var amountSatang: Int
    public var originalAmountSatang: Int?
    public var paymentMethod: PaymentMethod
    public var status: PaymentStatus
    public var promptPayProxyMasked: String
    public var payerBankName: String?
    public var emvPayload: String
    public var createdAt: Date
    public var expiresAt: Date
    public var paidAt: Date?
    public var refundedAt: Date?
    public var refundReason: String?

    public var savedSatang: Int {
        guard let original = originalAmountSatang, original > amountSatang else { return 0 }
        return original - amountSatang
    }

    public init(
        id: String,
        referenceCode: String,
        slipNumber: String? = nil,
        reservationId: String? = nil,
        reservationReferenceCode: String? = nil,
        listingId: String,
        listingTitle: String,
        providerId: String,
        providerName: String,
        seekerUid: String,
        quantity: Int,
        amountSatang: Int,
        originalAmountSatang: Int? = nil,
        paymentMethod: PaymentMethod = .promptPayQR,
        status: PaymentStatus = .pending,
        promptPayProxyMasked: String = "0-1055-XXXXX-88-2",
        payerBankName: String? = nil,
        emvPayload: String,
        createdAt: Date = Date(),
        expiresAt: Date = Date().addingTimeInterval(15 * 60),
        paidAt: Date? = nil,
        refundedAt: Date? = nil,
        refundReason: String? = nil
    ) {
        self.id = id
        self.referenceCode = referenceCode
        self.slipNumber = slipNumber
        self.reservationId = reservationId
        self.reservationReferenceCode = reservationReferenceCode
        self.listingId = listingId
        self.listingTitle = listingTitle
        self.providerId = providerId
        self.providerName = providerName
        self.seekerUid = seekerUid
        self.quantity = quantity
        self.amountSatang = amountSatang
        self.originalAmountSatang = originalAmountSatang
        self.paymentMethod = paymentMethod
        self.status = status
        self.promptPayProxyMasked = promptPayProxyMasked
        self.payerBankName = payerBankName
        self.emvPayload = emvPayload
        self.createdAt = createdAt
        self.expiresAt = expiresAt
        self.paidAt = paidAt
        self.refundedAt = refundedAt
        self.refundReason = refundReason
    }
}

public struct MerchantPromptPaySummary: Hashable, Sendable {
    public let settledSatang: Int
    public let escrowPendingSatang: Int
    public let refundedSatang: Int
    public let paidOrderCount: Int
    public let promptPayAccountMasked: String

    public var grossActiveSatang: Int {
        settledSatang + escrowPendingSatang
    }

    public init(
        settledSatang: Int,
        escrowPendingSatang: Int,
        refundedSatang: Int,
        paidOrderCount: Int,
        promptPayAccountMasked: String
    ) {
        self.settledSatang = settledSatang
        self.escrowPendingSatang = escrowPendingSatang
        self.refundedSatang = refundedSatang
        self.paidOrderCount = paidOrderCount
        self.promptPayAccountMasked = promptPayAccountMasked
    }
}

public enum ListingStatus: String, Codable, Sendable, Hashable {
    case draft
    case published
    case paused
    case soldOut = "sold_out"
    case removed
}

public enum DerivedListingState: String, Sendable, Hashable {
    case draft
    case available
    case paused
    case soldOut
    case expired
    case removed
}

public enum ReservationStatus: String, Codable, Sendable, Hashable {
    case confirmed
    case pickedUp = "picked_up"
    case cancelledBySeeker = "cancelled_by_seeker"
    case cancelledByProvider = "cancelled_by_provider"
    case expired
    case noShow = "no_show"

    public var isActive: Bool { self == .confirmed }

    public var displayNameTh: String {
        switch self {
        case .confirmed: return "รอรับ"
        case .pickedUp: return "รับแล้ว"
        case .cancelledBySeeker: return "ยกเลิกโดยผู้รับ"
        case .cancelledByProvider: return "ยกเลิกโดยร้านค้า"
        case .expired: return "หมดเวลา"
        case .noShow: return "ไม่มารับตามเวลา"
        }
    }
}

public enum VerificationStatus: String, Codable, Sendable, Hashable {
    case pending
    case approved
    case rejected
    case suspended

    public var displayNameTh: String {
        switch self {
        case .pending: return "รอการตรวจสอบ"
        case .approved: return "อนุมัติแล้ว"
        case .rejected: return "ไม่ผ่านการตรวจสอบ"
        case .suspended: return "ระงับชั่วคราว"
        }
    }
}

public enum UserRole: String, Codable, Sendable, Hashable {
    case guest
    case seeker
    case provider
    case admin
}

public enum FoodCategory: String, Codable, CaseIterable, Identifiable, Sendable, Hashable {
    case cookedMeal = "cooked_meal"
    case bakery
    case beverage
    case freshProduce = "fresh_produce"
    case mixedBox = "mixed_box"

    public var id: String { rawValue }

    public var displayNameTh: String {
        switch self {
        case .cookedMeal: return "อาหารปรุงสำเร็จ"
        case .bakery: return "เบเกอรี่ / ของหวาน"
        case .beverage: return "เครื่องดื่ม"
        case .freshProduce: return "ผัก / ผลไม้"
        case .mixedBox: return "ชุดอาหารรวม"
        }
    }

    public var systemImage: String {
        switch self {
        case .cookedMeal: return "fork.knife"
        case .bakery: return "birthday.cake.fill"
        case .beverage: return "cup.and.saucer.fill"
        case .freshProduce: return "leaf.fill"
        case .mixedBox: return "takeoutbag.and.cup.and.straw.fill"
        }
    }
}

public enum StorageMethod: String, Codable, CaseIterable, Identifiable, Sendable, Hashable {
    case chilledBelow5C = "chilled_below_5c"
    case hotAbove63C = "hot_above_63c"
    case ambientSealed = "ambient_sealed"
    case frozen

    public var id: String { rawValue }

    public var displayNameTh: String {
        switch self {
        case .chilledBelow5C: return "เก็บในตู้เย็น (ต่ำกว่า 5°C)"
        case .hotAbove63C: return "ควบคุมความร้อน (มากกว่า 63°C)"
        case .ambientSealed: return "อุณหภูมิห้องในภาชนะปิดสนิท"
        case .frozen: return "แช่แข็ง (ต่ำกว่า -18°C)"
        }
    }

    public var systemImage: String {
        switch self {
        case .chilledBelow5C: return "snowflake"
        case .hotAbove63C: return "flame.fill"
        case .ambientSealed: return "shippingbox.fill"
        case .frozen: return "thermometer.snowflake"
        }
    }
}

// MARK: - Religious & Lifestyle Dietary Tags (Halal, Vegetarian, Vegan/Jay, Pork-Free, Beef-Free)

public enum DietaryTag: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case halal = "halal"
    case vegetarian = "vegetarian"
    case veganJay = "vegan_jay"
    case porkFree = "pork_free"
    case beefFree = "beef_free"

    public var id: String { rawValue }

    @MainActor
    public var localizedTitle: String {
        switch self {
        case .halal: return FL.t("ฮาลาล", "Halal")
        case .vegetarian: return FL.t("มังสวิรัติ", "Vegetarian")
        case .veganJay: return FL.t("วีแกน / เจ", "Vegan / Jay")
        case .porkFree: return FL.t("ไม่ใส่หมู", "Pork-Free")
        case .beefFree: return FL.t("ไม่ใส่เนื้อ", "Beef-Free")
        }
    }

    public var systemImage: String {
        switch self {
        case .halal: return "moon.stars.fill"
        case .vegetarian: return "leaf.fill"
        case .veganJay: return "camera.macro"
        case .porkFree: return "checkmark.shield.fill"
        case .beefFree: return "sparkles"
        }
    }

    /// Infers conservative dietary suitability tags from dish title, description, category, and allergens
    /// while strictly honoring T-12 (never asserts Halal/Vegan/Pork-Free on undisclosed mixed mystery boxes!).
    public static func inferredTags(for listing: FoodListing) -> [DietaryTag] {
        guard !listing.allergenUnknown && listing.category != .mixedBox else {
            return []
        }

        let corpus = "\(listing.title) \(listing.description)".lowercased()
        let hasPork = ["หมู", "เบคอน", "แฮม", "คัตสึ", "ทงคัตสึ", "pork", "bacon", "ham", "tonkatsu"].contains { corpus.contains($0) }
        let hasBeef = ["เนื้อวัว", "สเต็กเนื้อ", "ก๋วยเตี๋ยวเนื้อ", "beef", "steak", "wagyu"].contains { corpus.contains($0) }
        let loweredAllergens = listing.allergenDisclosure.map { $0.lowercased() }
        let hasMeatOrSeafood = hasPork || hasBeef || [
            "ไก่", "เป็ด", "กุ้ง", "ปลา", "ทูน่า", "แซลมอน", "ปู", "หอย", "ปลาหมึก", "ทะเล", "น้ำปลา",
            "chicken", "duck", "shrimp", "prawn", "fish", "tuna", "salmon", "crab", "seafood"
        ].contains { corpus.contains($0) }
            || loweredAllergens.contains(where: { $0.contains("ปลา") || $0.contains("fish") || $0.contains("กุ้ง") || $0.contains("shellfish") || $0.contains("shrimp") || $0.contains("seafood") })

        let hasDairyOrEgg = loweredAllergens.contains(where: { $0 == "นม" || $0.contains("dairy") || $0 == "milk" || $0.contains("ไข่") || $0.contains("egg") })
            || ["นม", "ครีม", "เนย", "ชีส", "ไข่", "cream", "butter", "cheese", "egg", "latte"].contains { corpus.contains($0) }
            || (corpus.contains("milk") && !corpus.contains("coconut milk"))

        var tags: [DietaryTag] = []
        if !hasPork {
            tags.append(.porkFree)
            if !hasBeef {
                tags.append(.beefFree)
            }
        }
        if !hasMeatOrSeafood {
            tags.append(.vegetarian)
            if !hasDairyOrEgg {
                tags.append(.veganJay)
            }
        }
        if corpus.contains("ฮาลาล") || corpus.contains("halal") || (!hasPork && (listing.category == .freshProduce || listing.category == .beverage || corpus.contains("มะม่วง") || corpus.contains("mango") || corpus.contains("สลัด") || corpus.contains("salad") || corpus.contains("ผลไม้") || corpus.contains("fruit") || corpus.contains("กะเพราไก่") || corpus.contains("basil") || corpus.contains("ข้าวมันไก่") || corpus.contains("chicken rice"))) {
            tags.append(.halal)
        }
        return tags
    }
}

public enum PickupVerificationOutcome: String, Codable, Sendable, Hashable {
    case valid = "VALID"
    case alreadyUsed = "ALREADY_USED"
    case expired = "EXPIRED"
    case invalid = "INVALID"
}

// MARK: - Operational Kitchen Preparation & Handover Simulation Stage

/// Granular operational sub-stage used to simulate and track real-world kitchen preparation,
/// food-safety inspection, counter staging, and single-use QR handover before citywide rollout.
public enum FoodPreparationStage: Int, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case orderReceived = 0
    case preparingInKitchen = 1
    case safetyCheckedAndPacked = 2
    case readyAtCounter = 3
    case handedOver = 4

    public var id: Int { rawValue }

    /// Canonical snake_case stage key matching the backend Cloud Function `updateReservationPrepStage`.
    public var backendStageKey: String {
        switch self {
        case .orderReceived: return "order_received"
        case .preparingInKitchen: return "preparing_in_kitchen"
        case .safetyCheckedAndPacked: return "safety_checked_and_packed"
        case .readyAtCounter: return "ready_at_counter"
        case .handedOver: return "handed_over"
        }
    }

    /// Decodes a canonical snake_case stage key from Firestore (`reservations/{id}.preparationStage`).
    public init?(backendStageKey: String) {
        switch backendStageKey.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "order_received": self = .orderReceived
        case "preparing_in_kitchen": self = .preparingInKitchen
        case "safety_checked_and_packed": self = .safetyCheckedAndPacked
        case "ready_at_counter": self = .readyAtCounter
        case "handed_over": self = .handedOver
        default: return nil
        }
    }

    public var titleTh: String {
        switch self {
        case .orderReceived: return "ร้านรับคำสั่งจองแล้ว"
        case .preparingInKitchen: return "กำลังจัดเตรียมอาหารในครัว"
        case .safetyCheckedAndPacked: return "ตรวจอุณหภูมิ & แพ็กปิดสนิท"
        case .readyAtCounter: return "พร้อมรับที่เคาน์เตอร์หน้าร้าน"
        case .handedOver: return "สแกน QR ส่งมอบอาหารสำเร็จ"
        }
    }

    public var shortBadgeTh: String {
        switch self {
        case .orderReceived: return "รับจองแล้ว"
        case .preparingInKitchen: return "กำลังจัดเตรียม"
        case .safetyCheckedAndPacked: return "แพ็กปลอดภัยแล้ว"
        case .readyAtCounter: return "พร้อมรับหน้าร้าน"
        case .handedOver: return "ส่งมอบสำเร็จ"
        }
    }

    public var merchantActionTitleTh: String {
        switch self {
        case .orderReceived: return "เริ่มจัดเตรียมในครัว"
        case .preparingInKitchen: return "ยืนยันตรวจอุณหภูมิ & แพ็ก"
        case .safetyCheckedAndPacked: return "วางจุดรับ · แจ้งลูกค้าพร้อมรับ"
        case .readyAtCounter: return "จำลองสแกน QR & ส่งมอบ"
        case .handedOver: return "ส่งมอบเรียบร้อย"
        }
    }

    public var detailTh: String {
        switch self {
        case .orderReceived:
            return "ร้านได้รับออร์เดอร์ของคุณแล้ว กำลังเริ่มจัดเตรียมให้เลย"
        case .preparingInKitchen:
            return "หน้าร้านกำลังแพ็กอาหารอุ่น ๆ ใส่กล่องสะอาดเตรียมไว้ให้คุณ"
        case .safetyCheckedAndPacked:
            return "เช็กความสดใหม่ อุณหภูมิ และติดป้ายข้อมูลส่วนผสมเรียบร้อยแล้ว"
        case .readyAtCounter:
            return "อาหารพร้อมรับที่เคาน์เตอร์แล้ว แวะมารับได้เลยนะ!"
        case .handedOver:
            return "สแกน QR รับอาหารเรียบร้อย ขอให้เอร็ดอร่อยกับมื้อนี้นะ!"
        }
    }

    public var systemImage: String {
        switch self {
        case .orderReceived: return "bell.badge.fill"
        case .preparingInKitchen: return "flame.fill"
        case .safetyCheckedAndPacked: return "thermometer.medium"
        case .readyAtCounter: return "takeoutbag.and.cup.and.straw.fill"
        case .handedOver: return "checkmark.seal.fill"
        }
    }

    public var nextStage: FoodPreparationStage? {
        FoodPreparationStage(rawValue: rawValue + 1)
    }
}

/// One-tap Bangkok pickup arrival/delay ping sent from a diner's Pickup Pass to the merchant KDS.
public enum DinerArrivalStatus: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case onMyWay5Min = "on_my_way_5m"
    case onMyWay15Min = "on_my_way_15m"
    case runningLate10Min = "running_late_10m"
    case arrivedAtCounter = "arrived_at_counter"

    public var id: String { rawValue }

    public var isRunningLate: Bool {
        self == .runningLate10Min
    }

    public var systemImage: String {
        switch self {
        case .onMyWay5Min: return "figure.walk"
        case .onMyWay15Min: return "scooter"
        case .runningLate10Min: return "clock.badge.exclamationmark"
        case .arrivedAtCounter: return "mappin.and.ellipse"
        }
    }

    @MainActor
    public var shortChipTitle: String {
        switch self {
        case .onMyWay5Min: return FL.t("กำลังไป ~5 น.", "On way ~5m")
        case .onMyWay15Min: return FL.t("กำลังไป ~15 น.", "On way ~15m")
        case .runningLate10Min: return FL.t("รถติด ช้า ~10 น.", "Late ~10m")
        case .arrivedAtCounter: return FL.t("ถึงหน้าร้านแล้ว", "At counter")
        }
    }

    @MainActor
    public var confirmationToastTitle: String {
        switch self {
        case .onMyWay5Min: return FL.t("กำลังไปถึง (~5 นาที)", "on your way (~5 min)")
        case .onMyWay15Min: return FL.t("กำลังเดินทาง (~15 นาที)", "on your way (~15 min)")
        case .runningLate10Min: return FL.t("รถติด ขอรับช้า ~10 นาที", "running ~10 min late")
        case .arrivedAtCounter: return FL.t("ถึงหน้าร้านแล้ว", "arrived at the counter")
        }
    }

    @MainActor
    public var merchantBannerTitle: String {
        switch self {
        case .onMyWay5Min: return FL.t("ลูกค้าแจ้งกำลังมาถึง (~5 นาที) · เตรียมส่งมอบ", "Diner ~5 min away · Prep for handover")
        case .onMyWay15Min: return FL.t("ลูกค้ากำลังเดินทางมา (~15 นาที)", "Diner on the way (~15 min)")
        case .runningLate10Min: return FL.t("ลูกค้าแจ้งรถติด ช้า ~10 นาที · ช่วยเก็บไว้ก่อน", "Diner stuck in traffic (~10m late) · Please hold")
        case .arrivedAtCounter: return FL.t("ลูกค้าถึงหน้าร้านแล้ว · พร้อมสแกน QR", "Diner at counter · Ready to scan QR")
        }
    }
}

// MARK: - Bangkok 50-District Geography Config (BMA 6 District Groups)

public enum BangkokDistrictGroup: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case central = "central"
    case south = "south"
    case north = "north"
    case east = "east"
    case northThonburi = "north_thonburi"
    case southThonburi = "south_thonburi"

    public var id: String { rawValue }

    public var displayNameTh: String {
        switch self {
        case .central: return "กรุงเทพกลาง"
        case .south: return "กรุงเทพใต้"
        case .north: return "กรุงเทพเหนือ"
        case .east: return "กรุงเทพตะวันออก"
        case .northThonburi: return "กรุงธนเหนือ"
        case .southThonburi: return "กรุงธนใต้"
        }
    }

    public var systemImage: String {
        switch self {
        case .central: return "building.2.fill"
        case .south: return "tram.fill"
        case .north: return "tree.fill"
        case .east: return "sun.horizon.fill"
        case .northThonburi: return "water.waves"
        case .southThonburi: return "leaf.fill"
        }
    }
}

public struct PilotZone: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let nameTh: String
    public let nameEn: String
    public let landmarkHintTh: String
    public let districtGroup: BangkokDistrictGroup
    public let latitude: Double
    public let longitude: Double

    public init(
        id: String,
        nameTh: String,
        nameEn: String,
        landmarkHintTh: String = "",
        districtGroup: BangkokDistrictGroup = .central,
        latitude: Double,
        longitude: Double
    ) {
        self.id = id
        self.nameTh = nameTh
        self.nameEn = nameEn
        self.landmarkHintTh = landmarkHintTh
        self.districtGroup = districtGroup
        self.latitude = latitude
        self.longitude = longitude
    }

    public var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

public struct PilotCity: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let nameTh: String
    public let nameEn: String
    public let zones: [PilotZone]

    /// All 50 official districts of Bangkok (50 เขต กรุงเทพมหานคร), organized into the 6 BMA groups.
    public static let bangkok = PilotCity(
        id: "bangkok",
        nameTh: "กรุงเทพมหานคร",
        nameEn: "Bangkok",
        zones: [
            // 1. กรุงเทพกลาง (Central Bangkok — 9 เขต)
            PilotZone(id: "phra_nakhon", nameTh: "เขตพระนคร", nameEn: "Phra Nakhon", landmarkHintTh: "ท่าพระจันทร์ · บางลำพู · เสาชิงช้า", districtGroup: .central, latitude: 13.7644, longitude: 100.4992),
            PilotZone(id: "dusit", nameTh: "เขตดุสิต", nameEn: "Dusit", landmarkHintTh: "ศรีย่าน · ราชวัตร · เกียกกาย", districtGroup: .central, latitude: 13.7769, longitude: 100.5206),
            PilotZone(id: "pom_prap_sattru_phai", nameTh: "เขตป้อมปราบศัตรูพ่าย", nameEn: "Pom Prap Sattru Phai", landmarkHintTh: "โบ๊เบ๊ · นางเลิ้ง · วรจักร", districtGroup: .central, latitude: 13.7580, longitude: 100.5131),
            PilotZone(id: "samphanthawong", nameTh: "เขตสัมพันธวงศ์", nameEn: "Samphanthawong", landmarkHintTh: "เยาวราช · ตลาดน้อย · สำเพ็ง", districtGroup: .central, latitude: 13.7398, longitude: 100.5140),
            PilotZone(id: "din_daeng", nameTh: "เขตดินแดง", nameEn: "Din Daeng", landmarkHintTh: "รัชดาฯ · หอการค้า · วิภาวดี", districtGroup: .central, latitude: 13.7697, longitude: 100.5528),
            PilotZone(id: "huai_khwang", nameTh: "เขตห้วยขวาง", nameEn: "Huai Khwang", landmarkHintTh: "พระราม 9 · รัชดาภิเษก · เหม่งจ๋าย", districtGroup: .central, latitude: 13.7767, longitude: 100.5794),
            PilotZone(id: "phayathai", nameTh: "เขตพญาไท", nameEn: "Phaya Thai", landmarkHintTh: "อารีย์ · สะพานควาย · สนามเป้า", districtGroup: .central, latitude: 13.7796, longitude: 100.5447),
            PilotZone(id: "ratchathewi", nameTh: "เขตราชเทวี", nameEn: "Ratchathewi", landmarkHintTh: "อนุสาวรีย์ชัยฯ · ประตูน้ำ · พญาไท", districtGroup: .central, latitude: 13.7588, longitude: 100.5345),
            PilotZone(id: "wang_thonglang", nameTh: "เขตวังทองหลาง", nameEn: "Wang Thonglang", landmarkHintTh: "ทาวน์อินทาวน์ · ลาดพร้าว 71", districtGroup: .central, latitude: 13.7864, longitude: 100.6087),

            // 2. กรุงเทพใต้ (South Bangkok — 10 เขต)
            PilotZone(id: "pathumwan", nameTh: "เขตปทุมวัน", nameEn: "Pathum Wan", landmarkHintTh: "สยาม · สามย่าน · ชิดลม", districtGroup: .south, latitude: 13.7465, longitude: 100.5347),
            PilotZone(id: "bang_rak", nameTh: "เขตบางรัก", nameEn: "Bang Rak", landmarkHintTh: "สีลม · สุรวงศ์ · เจริญกรุง", districtGroup: .south, latitude: 13.7308, longitude: 100.5241),
            PilotZone(id: "sathon", nameTh: "เขตสาทร", nameEn: "Sathon", landmarkHintTh: "ช่องนนทรี · เซนต์หลุยส์ · นางลิ้นจี่", districtGroup: .south, latitude: 13.7195, longitude: 100.5284),
            PilotZone(id: "bang_kho_laem", nameTh: "เขตบางคอแหลม", nameEn: "Bang Kho Laem", landmarkHintTh: "เจริญกรุง · ถนนตก · พระราม 3", districtGroup: .south, latitude: 13.6933, longitude: 100.5025),
            PilotZone(id: "yan_nawa", nameTh: "เขตยานนาวา", nameEn: "Yan Nawa", landmarkHintTh: "พระราม 3 · สาธุประดิษฐ์ · ช่องนนทรี", districtGroup: .south, latitude: 13.6969, longitude: 100.5431),
            PilotZone(id: "khlong_toei", nameTh: "เขตคลองเตย", nameEn: "Khlong Toei", landmarkHintTh: "อโศก · พร้อมพงษ์ · พระราม 4", districtGroup: .south, latitude: 13.7224, longitude: 100.5604),
            PilotZone(id: "watthana", nameTh: "เขตวัฒนา", nameEn: "Watthana", landmarkHintTh: "ทองหล่อ · เอกมัย · สุขุมวิท", districtGroup: .south, latitude: 13.7335, longitude: 100.5835),
            PilotZone(id: "phra_khanong", nameTh: "เขตพระโขนง", nameEn: "Phra Khanong", landmarkHintTh: "ปุณณวิถี · อ่อนนุช · บางจาก", districtGroup: .south, latitude: 13.7023, longitude: 100.6016),
            PilotZone(id: "suan_luang", nameTh: "เขตสวนหลวง", nameEn: "Suan Luang", landmarkHintTh: "พัฒนาการ · อ่อนนุช · ศรีนครินทร์", districtGroup: .south, latitude: 13.7302, longitude: 100.6514),
            PilotZone(id: "bang_na", nameTh: "เขตบางนา", nameEn: "Bang Na", landmarkHintTh: "อุดมสุข · แบริ่ง · ไบเทคบางนา", districtGroup: .south, latitude: 13.6801, longitude: 100.5918),

            // 3. กรุงเทพเหนือ (North Bangkok — 7 เขต)
            PilotZone(id: "chatuchak", nameTh: "เขตจตุจักร", nameEn: "Chatuchak", landmarkHintTh: "ห้าแยกลาดพร้าว · ม.เกษตร · หมอชิต", districtGroup: .north, latitude: 13.8286, longitude: 100.5597),
            PilotZone(id: "bang_sue", nameTh: "เขตบางซื่อ", nameEn: "Bang Sue", landmarkHintTh: "เตาปูน · วงศ์สว่าง · ประชาชื่น", districtGroup: .north, latitude: 13.8097, longitude: 100.5372),
            PilotZone(id: "lat_phrao", nameTh: "เขตลาดพร้าว", nameEn: "Lat Phrao", landmarkHintTh: "โชคชัย 4 · นาคนิวาส · เสนานิคม", districtGroup: .north, latitude: 13.8036, longitude: 100.6075),
            PilotZone(id: "lak_si", nameTh: "เขตหลักสี่", nameEn: "Lak Si", landmarkHintTh: "แจ้งวัฒนะ · ทุ่งสองห้อง · ไอทีสแควร์", districtGroup: .north, latitude: 13.8875, longitude: 100.5789),
            PilotZone(id: "don_mueang", nameTh: "เขตดอนเมือง", nameEn: "Don Mueang", landmarkHintTh: "สรงประภา · สนามบินดอนเมือง", districtGroup: .north, latitude: 13.9136, longitude: 100.5897),
            PilotZone(id: "sai_mai", nameTh: "เขตสายไหม", nameEn: "Sai Mai", landmarkHintTh: "สะพานใหม่ · เพิ่มสิน · วัชรพล", districtGroup: .north, latitude: 13.9192, longitude: 100.6458),
            PilotZone(id: "bang_khen", nameTh: "เขตบางเขน", nameEn: "Bang Khen", landmarkHintTh: "วัดพระศรีฯ · รามอินทรา · พหลโยธิน", districtGroup: .north, latitude: 13.8739, longitude: 100.5964),

            // 4. กรุงเทพตะวันออก (East Bangkok — 9 เขต)
            PilotZone(id: "bang_kapi", nameTh: "เขตบางกะปิ", nameEn: "Bang Kapi", landmarkHintTh: "รามคำแหง · แฮปปี้แลนด์ · หัวหมาก", districtGroup: .east, latitude: 13.7658, longitude: 100.6478),
            PilotZone(id: "saphan_sung", nameTh: "เขตสะพานสูง", nameEn: "Saphan Sung", landmarkHintTh: "สัมมากร · รามคำแหง 112 · กรุงเทพกรีฑา", districtGroup: .east, latitude: 13.7700, longitude: 100.6847),
            PilotZone(id: "bueng_kum", nameTh: "เขตบึงกุ่ม", nameEn: "Bueng Kum", landmarkHintTh: "นวลจันทร์ · เสรีไทย · นวมินทร์", districtGroup: .east, latitude: 13.7853, longitude: 100.6692),
            PilotZone(id: "khan_na_yao", nameTh: "เขตคันนายาว", nameEn: "Khan Na Yao", landmarkHintTh: "แฟชั่นไอส์แลนด์ · รามอินทรา กม.8", districtGroup: .east, latitude: 13.8271, longitude: 100.6743),
            PilotZone(id: "min_buri", nameTh: "เขตมีนบุรี", nameEn: "Min Buri", landmarkHintTh: "ตลาดมีนบุรี · สีหบุรานุกิจ · สุวินทวงศ์", districtGroup: .east, latitude: 13.8139, longitude: 100.7481),
            PilotZone(id: "khlong_sam_wa", nameTh: "เขตคลองสามวา", nameEn: "Khlong Sam Wa", landmarkHintTh: "หทัยราษฎร์ · นิมิตใหม่ · ปัญญาอินทรา", districtGroup: .east, latitude: 13.8597, longitude: 100.7042),
            PilotZone(id: "nong_chok", nameTh: "เขตหนองจอก", nameEn: "Nong Chok", landmarkHintTh: "ตลาดหนองจอก · เชื่อมสัมพันธ์ · ม.มหานคร", districtGroup: .east, latitude: 13.8556, longitude: 100.8625),
            PilotZone(id: "lat_krabang", nameTh: "เขตลาดกระบัง", nameEn: "Lat Krabang", landmarkHintTh: "สจล. · ถนนฉลองกรุง · หัวตะเข้", districtGroup: .east, latitude: 13.7224, longitude: 100.7597),
            PilotZone(id: "prawet", nameTh: "เขตประเวศ", nameEn: "Prawet", landmarkHintTh: "ซีคอนสแควร์ · สวนหลวง ร.9 · เฉลิมพระเกียรติ", districtGroup: .east, latitude: 13.7169, longitude: 100.6944),

            // 5. กรุงธนเหนือ (North Thonburi — 8 เขต)
            PilotZone(id: "thon_buri", nameTh: "เขตธนบุรี", nameEn: "Thon Buri", landmarkHintTh: "ตลาดพลู · วงเวียนใหญ่ · ตากสิน", districtGroup: .northThonburi, latitude: 13.7250, longitude: 100.4858),
            PilotZone(id: "khlong_san", nameTh: "เขตคลองสาน", nameEn: "Khlong San", landmarkHintTh: "เจริญนคร · ไอคอนสยาม · ท่าดินแดง", districtGroup: .northThonburi, latitude: 13.7303, longitude: 100.5097),
            PilotZone(id: "chom_thong", nameTh: "เขตจอมทอง", nameEn: "Chom Thong", landmarkHintTh: "พระราม 2 · ดาวคะนอง · วุฒากาศ", districtGroup: .northThonburi, latitude: 13.6772, longitude: 100.4847),
            PilotZone(id: "bangkok_yai", nameTh: "เขตบางกอกใหญ่", nameEn: "Bangkok Yai", landmarkHintTh: "ท่าพระ · วังเดิม · จรัญฯ 13", districtGroup: .northThonburi, latitude: 13.7228, longitude: 100.4764),
            PilotZone(id: "bangkok_noi", nameTh: "เขตบางกอกน้อย", nameEn: "Bangkok Noi", landmarkHintTh: "วังหลัง · ศิริราช · บางขุนนนท์", districtGroup: .northThonburi, latitude: 13.7708, longitude: 100.4678),
            PilotZone(id: "bang_phlat", nameTh: "เขตบางพลัด", nameEn: "Bang Phlat", landmarkHintTh: "ปิ่นเกล้า · จรัญสนิทวงศ์ · สะพานซังฮี้", districtGroup: .northThonburi, latitude: 13.7939, longitude: 100.5050),
            PilotZone(id: "taling_chan", nameTh: "เขตตลิ่งชัน", nameEn: "Taling Chan", landmarkHintTh: "ราชพฤกษ์ · บรมราชชนนี · ตลาดน้ำตลิ่งชัน", districtGroup: .northThonburi, latitude: 13.7769, longitude: 100.4567),
            PilotZone(id: "thawi_watthana", nameTh: "เขตทวีวัฒนา", nameEn: "Thawi Watthana", landmarkHintTh: "พุทธมณฑลสาย 2-3 · ตลาดธนบุรี", districtGroup: .northThonburi, latitude: 13.7878, longitude: 100.3639),

            // 6. กรุงธนใต้ (South Thonburi — 7 เขต)
            PilotZone(id: "phasi_charoen", nameTh: "เขตภาษีเจริญ", nameEn: "Phasi Charoen", landmarkHintTh: "บางหว้า · ซีคอนบางแค · เพชรเกษม", districtGroup: .southThonburi, latitude: 13.7147, longitude: 100.4372),
            PilotZone(id: "nong_khaem", nameTh: "เขตหนองแขม", nameEn: "Nong Khaem", landmarkHintTh: "เพชรเกษม 81 · ม.เอเชียอาคเนย์", districtGroup: .southThonburi, latitude: 13.7047, longitude: 100.3489),
            PilotZone(id: "bang_khae", nameTh: "เขตบางแค", nameEn: "Bang Khae", landmarkHintTh: "เดอะมอลล์บางแค · กาญจนาภิเษก", districtGroup: .southThonburi, latitude: 13.6961, longitude: 100.4094),
            PilotZone(id: "bang_bon", nameTh: "เขตบางบอน", nameEn: "Bang Bon", landmarkHintTh: "เอกชัย · กัลปพฤกษ์ · บางบอน 3", districtGroup: .southThonburi, latitude: 13.6592, longitude: 100.3992),
            PilotZone(id: "bang_khun_thian", nameTh: "เขตบางขุนเทียน", nameEn: "Bang Khun Thian", landmarkHintTh: "พระราม 2 · ท่าข้าม · ชายทะเลบางขุนเทียน", districtGroup: .southThonburi, latitude: 13.6608, longitude: 100.4358),
            PilotZone(id: "rat_burana", nameTh: "เขตราษฎร์บูรณะ", nameEn: "Rat Burana", landmarkHintTh: "สุขสวัสดิ์ · ราษฎร์บูรณะ · บิ๊กซีบางปะกอก", districtGroup: .southThonburi, latitude: 13.6822, longitude: 100.5056),
            PilotZone(id: "thung_khru", nameTh: "เขตทุ่งครุ", nameEn: "Thung Khru", landmarkHintTh: "ประชาอุทิศ · มจธ. บางมด · พุทธบูชา", districtGroup: .southThonburi, latitude: 13.6472, longitude: 100.4958)
        ]
    )

    public static let supportedCities: [PilotCity] = [.bangkok]

    /// Maps legacy early-pilot zone aliases to their canonical BMA 50-district IDs.
    public static func canonicalZoneId(_ zoneId: String) -> String {
        switch zoneId {
        case "silom": return "bang_rak"
        case "sukhumvit": return "khlong_toei"
        case "thonglor": return "watthana"
        default: return zoneId
        }
    }

    public static func zone(cityId: String = "bangkok", zoneId: String) -> PilotZone? {
        let canonical = canonicalZoneId(zoneId)
        return supportedCities
            .first(where: { $0.id == cityId })?
            .zones
            .first(where: { $0.id == canonical })
    }

    public static func zones(in group: BangkokDistrictGroup) -> [PilotZone] {
        bangkok.zones.filter { $0.districtGroup == group }
    }

    public static func zoneName(cityId: String, zoneId: String) -> String {
        zone(cityId: cityId, zoneId: zoneId)?.nameTh ?? zoneId
    }
}

public enum PilotPolicy {
    public static let maxUnitsPerListing = 50
    public static let maxUnitsPerReservation = 3
    public static let maxPickupHorizonHours = 24
    public static let pickupGraceMinutes = 15
    public static let consentVersion = "2026.11.v1"
    public static let commonAllergens: [String] = [
        "Eggs", "Dairy", "Peanuts", "Tree Nuts", "Soy",
        "Wheat / Gluten", "Shellfish / Shrimp", "Fish", "Sesame", "Coconut Milk"
    ]
    public static let commonFoodSensitivities: [String] = [
        "Pork", "Beef", "Spicy Food", "MSG", "Alcohol"
    ]
}

// MARK: - Domain Entities

public struct GeoCoordinate: Codable, Hashable, Sendable {
    public var latitude: Double
    public var longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }

    public var clLocation: CLLocation {
        CLLocation(latitude: latitude, longitude: longitude)
    }

    public var clCoordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    public func distanceMeters(to other: GeoCoordinate) -> Double {
        clLocation.distance(from: other.clLocation)
    }
}

public enum SeekerIdentityStatus: String, Codable, CaseIterable, Sendable {
    case unverified
    case pendingReview = "pending_review"
    case verified
    case rejected

    public var displayNameTh: String {
        switch self {
        case .unverified: return "ยังไม่ยืนยันตัวตน"
        case .pendingReview: return "รอตรวจสอบตัวตน"
        case .verified: return "ยืนยันตัวตนแล้ว"
        case .rejected: return "ไม่ผ่านการตรวจสอบ"
        }
    }
}

public enum IdentityDocumentType: String, Codable, CaseIterable, Identifiable, Sendable {
    case thaiNationalId = "thai_national_id"
    case studentOrStaffId = "student_or_staff_id"
    case communityMemberId = "community_member_id"

    public var id: String { rawValue }

    public var displayNameTh: String {
        switch self {
        case .thaiNationalId: return "บัตรประชาชนไทย"
        case .studentOrStaffId: return "บัตรนักศึกษา / บุคลากร"
        case .communityMemberId: return "บัตรสมาชิกชุมชน / พาสปอร์ต"
        }
    }

    public var subtitleTh: String {
        switch self {
        case .thaiNationalId: return "ยืนยันด้วยเลขท้าย 4 หลัก + ภาพถ่ายยืนยัน (PDPA)"
        case .studentOrStaffId: return "สำหรับนักเรียน นิสิต นักศึกษา หรือพนักงานองค์กร"
        case .communityMemberId: return "สำหรับสมาชิกเครือข่ายชุมชนหรือผู้พำนักในไทย"
        }
    }

    public var systemImage: String {
        switch self {
        case .thaiNationalId: return "person.text.rectangle.fill"
        case .studentOrStaffId: return "graduationcap.fill"
        case .communityMemberId: return "globe.asia.australia.fill"
        }
    }
}

public enum SeekerAvatarPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case leaf
    case bowl
    case heart
    case sprout
    case sun
    case sparkle

    public var id: String { rawValue }

    public var displayNameTh: String {
        switch self {
        case .leaf: return "ใบไม้รักษ์โลก"
        case .bowl: return "ชามแบ่งปัน"
        case .heart: return "หัวใจสีเขียว"
        case .sprout: return "ต้นกล้า"
        case .sun: return "แสงอุ่น"
        case .sparkle: return "ดาวประกาย"
        }
    }

    public var systemImage: String {
        switch self {
        case .leaf: return "leaf.fill"
        case .bowl: return "takeoutbag.and.cup.and.straw.fill"
        case .heart: return "heart.fill"
        case .sprout: return "camera.macro"
        case .sun: return "sun.max.fill"
        case .sparkle: return "sparkles"
        }
    }
}

public struct SeekerIdentityProfile: Codable, Hashable, Sendable {
    public var status: SeekerIdentityStatus
    public var verifiedFullName: String?
    public var documentType: IdentityDocumentType?
    /// Strictly masked reference (e.g. "•••• 4829") — full raw ID numbers are NEVER stored.
    public var maskedDocumentNumber: String?
    public var phoneVerified: Bool
    public var selfieSubmitted: Bool
    /// Non-PII FoodLoop Trust ID shown on the Digital Recipient Card (e.g. "FL-ID-8421").
    public var memberBadgeCode: String?
    public var submittedAt: Date?
    public var verifiedAt: Date?

    public static let unverified = SeekerIdentityProfile()

    public var isVerified: Bool { status == .verified }

    public init(
        status: SeekerIdentityStatus = .unverified,
        verifiedFullName: String? = nil,
        documentType: IdentityDocumentType? = nil,
        maskedDocumentNumber: String? = nil,
        phoneVerified: Bool = false,
        selfieSubmitted: Bool = false,
        memberBadgeCode: String? = nil,
        submittedAt: Date? = nil,
        verifiedAt: Date? = nil
    ) {
        self.status = status
        self.verifiedFullName = verifiedFullName
        self.documentType = documentType
        self.maskedDocumentNumber = maskedDocumentNumber
        self.phoneVerified = phoneVerified
        self.selfieSubmitted = selfieSubmitted
        self.memberBadgeCode = memberBadgeCode
        self.submittedAt = submittedAt
        self.verifiedAt = verifiedAt
    }
}

public struct UpdateSeekerProfileInput: Sendable {
    public var displayName: String
    public var phoneNumber: String?
    public var avatarPresetId: String
    public var pickupBio: String?
    public var personalAllergens: [String]
    public var selectedCityId: String
    public var selectedZoneId: String?

    public init(
        displayName: String,
        phoneNumber: String?,
        avatarPresetId: String,
        pickupBio: String?,
        personalAllergens: [String],
        selectedCityId: String,
        selectedZoneId: String?
    ) {
        self.displayName = displayName
        self.phoneNumber = phoneNumber
        self.avatarPresetId = avatarPresetId
        self.pickupBio = pickupBio
        self.personalAllergens = personalAllergens
        self.selectedCityId = selectedCityId
        self.selectedZoneId = selectedZoneId
    }
}

public struct SubmitIdentityVerificationInput: Sendable {
    public var legalFullName: String
    public var phoneNumber: String
    public var phoneOTPVerified: Bool
    public var documentType: IdentityDocumentType
    public var documentLastFourDigits: String
    public var selfieAttached: Bool
    public var acceptedPDPAConsent: Bool
    /// Optional personal allergens & food sensitivities captured during identity verification.
    /// When non-nil, replaces `UserProfile.personalAllergens` so Discover automatically shows only safe items.
    public var personalAllergens: [String]?

    public init(
        legalFullName: String,
        phoneNumber: String,
        phoneOTPVerified: Bool,
        documentType: IdentityDocumentType,
        documentLastFourDigits: String,
        selfieAttached: Bool,
        acceptedPDPAConsent: Bool,
        personalAllergens: [String]? = nil
    ) {
        self.legalFullName = legalFullName
        self.phoneNumber = phoneNumber
        self.phoneOTPVerified = phoneOTPVerified
        self.documentType = documentType
        self.documentLastFourDigits = documentLastFourDigits
        self.selfieAttached = selfieAttached
        self.acceptedPDPAConsent = acceptedPDPAConsent
        self.personalAllergens = personalAllergens
    }
}

public struct UserProfile: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public var displayName: String
    public var email: String
    public var role: UserRole
    public var providerId: String?
    public var consentVersion: String
    public var selectedCityId: String
    public var selectedZoneId: String?
    public var phoneNumber: String?
    public var avatarPresetId: String
    public var pickupBio: String?
    public var personalAllergens: [String]
    public var identity: SeekerIdentityProfile
    public var createdAt: Date

    public var avatarPreset: SeekerAvatarPreset {
        SeekerAvatarPreset(rawValue: avatarPresetId) ?? .leaf
    }

    public var maskedPhoneDisplay: String? {
        guard let raw = phoneNumber?.filter(\.isNumber), raw.count >= 6 else { return nil }
        let prefix = raw.prefix(3)
        let suffix = raw.suffix(4)
        return "\(prefix)-XXX-\(suffix)"
    }

    public var profileCompletionPercent: Int {
        var score = 20 // Authenticated account + email
        if !displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { score += 15 }
        if selectedZoneId != nil { score += 15 }
        if let p = phoneNumber?.filter(\.isNumber), p.count >= 9 { score += 15 }
        if identity.phoneVerified { score += 10 }
        if identity.isVerified { score += 25 }
        return min(100, score)
    }

    public init(
        id: String,
        displayName: String,
        email: String,
        role: UserRole = .seeker,
        providerId: String? = nil,
        consentVersion: String = PilotPolicy.consentVersion,
        selectedCityId: String = PilotCity.bangkok.id,
        selectedZoneId: String? = nil,
        phoneNumber: String? = nil,
        avatarPresetId: String = SeekerAvatarPreset.leaf.rawValue,
        pickupBio: String? = nil,
        personalAllergens: [String] = [],
        identity: SeekerIdentityProfile = .unverified,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.displayName = displayName
        self.email = email
        self.role = role
        self.providerId = providerId
        self.consentVersion = consentVersion
        self.selectedCityId = selectedCityId
        self.selectedZoneId = selectedZoneId
        self.phoneNumber = phoneNumber
        self.avatarPresetId = avatarPresetId
        self.pickupBio = pickupBio
        self.personalAllergens = personalAllergens
        self.identity = identity
        self.createdAt = createdAt
    }
}

public struct ProviderProfile: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let ownerUid: String
    public var name: String
    public var contactName: String
    public var phone: String
    public var cityId: String
    public var zoneId: String
    public var pickupAddress: String
    public var pickupInstructions: String
    public var openingHours: String
    public var coordinate: GeoCoordinate
    public var verificationStatus: VerificationStatus
    public var verificationNotes: String?
    public var approvedAt: Date?
    public var createdAt: Date
    /// Optional spatial geohash & server-aggregated store rollup metrics (eliminates redundant citywide reads).
    public var geohash: String?
    public var activeListingCount: Int?
    public var minOfferPriceSatang: Int?
    public var coverImagePath: String?

    public init(
        id: String,
        ownerUid: String,
        name: String,
        contactName: String,
        phone: String,
        cityId: String,
        zoneId: String,
        pickupAddress: String,
        pickupInstructions: String,
        openingHours: String,
        coordinate: GeoCoordinate,
        verificationStatus: VerificationStatus,
        verificationNotes: String?,
        approvedAt: Date?,
        createdAt: Date,
        geohash: String? = nil,
        activeListingCount: Int? = nil,
        minOfferPriceSatang: Int? = nil,
        coverImagePath: String? = nil
    ) {
        self.id = id
        self.ownerUid = ownerUid
        self.name = name
        self.contactName = contactName
        self.phone = phone
        self.cityId = cityId
        self.zoneId = zoneId
        self.pickupAddress = pickupAddress
        self.pickupInstructions = pickupInstructions
        self.openingHours = openingHours
        self.coordinate = coordinate
        self.verificationStatus = verificationStatus
        self.verificationNotes = verificationNotes
        self.approvedAt = approvedAt
        self.createdAt = createdAt
        self.geohash = geohash ?? GeohashEncoder.encode(coordinate, precision: 6)
        self.activeListingCount = activeListingCount
        self.minOfferPriceSatang = minOfferPriceSatang
        self.coverImagePath = coverImagePath
    }

    public var isApproved: Bool { verificationStatus == .approved }
    public var resolvedGeohash: String { geohash ?? GeohashEncoder.encode(coordinate, precision: 6) }
}

/// Cursor-paginated slice returned by `ListingRepository.fetchListingsPage`.
public struct ListingPage: Equatable, Sendable {
    public let items: [FoodListing]
    public let nextCursor: String?
    public let hasMore: Bool

    public init(items: [FoodListing], nextCursor: String?, hasMore: Bool) {
        self.items = items
        self.nextCursor = nextCursor
        self.hasMore = hasMore
    }
}

public struct FoodListing: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let providerId: String
    public let providerOwnerUid: String
    public var providerName: String
    public var cityId: String
    public var zoneId: String
    public var pickupAddress: String
    public var pickupInstructions: String
    public var coordinate: GeoCoordinate
    public var title: String
    public var description: String
    public var category: FoodCategory
    public var imagePaths: [String]
    public var priceMode: PriceMode
    public var originalPriceSatang: Int?
    public var offerPriceSatang: Int
    public var totalQuantity: Int
    public var availableQuantity: Int
    public var pickedUpQuantity: Int
    public var preparedAt: Date
    public var pickupStartAt: Date
    public var pickupEndAt: Date
    public var storageMethod: StorageMethod
    public var storageAttestation: Bool
    public var allergenDisclosure: [String]
    public var allergenUnknown: Bool
    public var status: ListingStatus
    public var createdAt: Date

    /// Derived server-time expiration check (Spec Section 5.3)
    public func isExpired(at referenceDate: Date = Date()) -> Bool {
        pickupEndAt <= referenceDate
    }

    public func derivedState(at referenceDate: Date = Date()) -> DerivedListingState {
        switch status {
        case .draft: return .draft
        case .paused: return .paused
        case .removed: return .removed
        case .soldOut: return isExpired(at: referenceDate) ? .expired : .soldOut
        case .published:
            if isExpired(at: referenceDate) { return .expired }
            if availableQuantity <= 0 { return .soldOut }
            return .available
        }
    }

    public func isBookable(at referenceDate: Date = Date()) -> Bool {
        derivedState(at: referenceDate) == .available
    }

    /// Discount % ONLY when DISCOUNTED and provider confirmed originalPriceSatang > offerPriceSatang (Spec 5.1)
    public var verifiedDiscountPercent: Int? {
        guard priceMode == .discounted,
              let original = originalPriceSatang,
              original > offerPriceSatang,
              offerPriceSatang > 0
        else { return nil }
        let diff = original - offerPriceSatang
        return Int((Double(diff) / Double(original) * 100.0).rounded())
    }

    /// Safe allergen disclosure string (T-12: NEVER defaults to "allergen-free")
    public var allergenDisplayText: String {
        if allergenUnknown {
            return "ไม่ทราบ / ไม่สามารถยืนยันสารก่อภูมิแพ้ได้ (โปรดสอบถามร้านก่อนบริโภค)"
        }
        if allergenDisclosure.isEmpty {
            return "ไม่ได้ระบุข้อมูลสารก่อภูมิแพ้ — โปรดสอบถามร้านก่อนบริโภค"
        }
        return "มีส่วนผสมที่อาจก่อให้เกิดภูมิแพ้: " + allergenDisclosure.joined(separator: ", ")
    }

    public var primaryImagePath: String? { imagePaths.first }

    public var approximateAreaText: String {
        if FoodLoopLanguageManager.currentLanguageThreadSafe == .english {
            let zoneEn = PilotCity.zone(cityId: cityId, zoneId: zoneId)?.nameEn ?? zoneId
            return "\(zoneEn), Bangkok"
        }
        return "\(PilotCity.zoneName(cityId: cityId, zoneId: zoneId)), กรุงเทพฯ"
    }

    public var resolvedGeohash: String {
        GeohashEncoder.encode(coordinate, precision: 6)
    }
}

public struct Reservation: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let referenceCode: String
    public let listingId: String
    public let listingTitle: String
    public let providerId: String
    public let providerOwnerUid: String
    public let providerName: String
    public let pickupAddress: String
    public let pickupInstructions: String
    public let seekerUid: String
    public let quantity: Int
    public var status: ReservationStatus
    public let priceMode: PriceMode
    public let amountDueSatang: Int
    public let pickupStartAt: Date
    public let pickupEndAt: Date
    public let requestId: String
    public var cancellationReason: String?
    public var stockReturned: Bool
    public let createdAt: Date
    public var pickedUpAt: Date?
    public var preparationStage: FoodPreparationStage?
    public var dinerArrivalStatus: DinerArrivalStatus?
    public var dinerArrivalUpdatedAt: Date?

    public init(
        id: String,
        referenceCode: String,
        listingId: String,
        listingTitle: String,
        providerId: String,
        providerOwnerUid: String,
        providerName: String,
        pickupAddress: String,
        pickupInstructions: String,
        seekerUid: String,
        quantity: Int,
        status: ReservationStatus,
        priceMode: PriceMode,
        amountDueSatang: Int,
        pickupStartAt: Date,
        pickupEndAt: Date,
        requestId: String,
        cancellationReason: String?,
        stockReturned: Bool,
        createdAt: Date,
        pickedUpAt: Date?,
        preparationStage: FoodPreparationStage? = nil,
        dinerArrivalStatus: DinerArrivalStatus? = nil,
        dinerArrivalUpdatedAt: Date? = nil
    ) {
        self.id = id
        self.referenceCode = referenceCode
        self.listingId = listingId
        self.listingTitle = listingTitle
        self.providerId = providerId
        self.providerOwnerUid = providerOwnerUid
        self.providerName = providerName
        self.pickupAddress = pickupAddress
        self.pickupInstructions = pickupInstructions
        self.seekerUid = seekerUid
        self.quantity = quantity
        self.status = status
        self.priceMode = priceMode
        self.amountDueSatang = amountDueSatang
        self.pickupStartAt = pickupStartAt
        self.pickupEndAt = pickupEndAt
        self.requestId = requestId
        self.cancellationReason = cancellationReason
        self.stockReturned = stockReturned
        self.createdAt = createdAt
        self.pickedUpAt = pickedUpAt
        self.preparationStage = preparationStage
        self.dinerArrivalStatus = dinerArrivalStatus
        self.dinerArrivalUpdatedAt = dinerArrivalUpdatedAt
    }

    public func canSeekerCancelWithStockReturn(at referenceDate: Date = Date()) -> Bool {
        status == .confirmed && referenceDate < pickupStartAt
    }
}

public struct PickupPass: Identifiable, Hashable, Sendable {
    public var id: String { reservation.id }
    public let reservation: Reservation
    /// Opaque 256-bit single-use token (contains ZERO PII; never persisted in Firestore plaintext)
    public let rawPickupToken: String
    public let isIdempotentReplay: Bool
}

public struct PickupReceipt: Hashable, Sendable {
    public let reservationId: String
    public let referenceCode: String
    public let listingTitle: String
    public let quantity: Int
    public let priceMode: PriceMode
    public let amountDueSatang: Int
    public let pickedUpAt: Date
}

public struct PickupVerificationResult: Hashable, Sendable {
    public let outcome: PickupVerificationOutcome
    public let message: String
    public let receipt: PickupReceipt?
}

public struct ImpactSummary: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let scope: String
    public var totalUnits: Int
    public var freeUnits: Int
    public var discountedUnits: Int
    public var completedPickups: Int
    public var activeProvidersCount: Int
    public var weeklyUnits: [WeeklyImpactPoint]

    public static let empty = ImpactSummary(
        id: "empty",
        scope: "city",
        totalUnits: 0,
        freeUnits: 0,
        discountedUnits: 0,
        completedPickups: 0,
        activeProvidersCount: 0,
        weeklyUnits: []
    )
}

public struct WeeklyImpactPoint: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let label: String
    public let units: Int
}

public struct SafetyReport: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let reporterUid: String
    public let targetType: String
    public let targetId: String
    public let reason: String
    public let description: String
    public var status: String
    public let createdAt: Date
}

// MARK: - Filter & Input Payloads

public struct ListingFilter: Hashable, Sendable {
    public var cityId: String = PilotCity.bangkok.id
    public var zoneId: String? = nil
    public var priceMode: PriceMode? = nil
    public var category: FoodCategory? = nil
    public var searchQuery: String = ""
    public var nearbyOnly: Bool = false

    public init(
        cityId: String = PilotCity.bangkok.id,
        zoneId: String? = nil,
        priceMode: PriceMode? = nil,
        category: FoodCategory? = nil,
        searchQuery: String = "",
        nearbyOnly: Bool = false
    ) {
        self.cityId = cityId
        self.zoneId = zoneId
        self.priceMode = priceMode
        self.category = category
        self.searchQuery = searchQuery
        self.nearbyOnly = nearbyOnly
    }
}

public struct CreateListingInput: Sendable {
    public var providerId: String
    public var title: String
    public var description: String
    public var category: FoodCategory
    public var imagePaths: [String]
    public var priceMode: PriceMode
    public var originalPriceSatang: Int?
    public var offerPriceSatang: Int
    public var totalQuantity: Int
    public var preparedAt: Date
    public var pickupStartAt: Date
    public var pickupEndAt: Date
    public var storageMethod: StorageMethod
    public var storageAttestation: Bool
    public var allergenDisclosure: [String]
    public var allergenUnknown: Bool

    public init(
        providerId: String,
        title: String,
        description: String,
        category: FoodCategory,
        imagePaths: [String],
        priceMode: PriceMode,
        originalPriceSatang: Int?,
        offerPriceSatang: Int,
        totalQuantity: Int,
        preparedAt: Date,
        pickupStartAt: Date,
        pickupEndAt: Date,
        storageMethod: StorageMethod,
        storageAttestation: Bool,
        allergenDisclosure: [String],
        allergenUnknown: Bool
    ) {
        self.providerId = providerId
        self.title = title
        self.description = description
        self.category = category
        self.imagePaths = imagePaths
        self.priceMode = priceMode
        self.originalPriceSatang = originalPriceSatang
        self.offerPriceSatang = offerPriceSatang
        self.totalQuantity = totalQuantity
        self.preparedAt = preparedAt
        self.pickupStartAt = pickupStartAt
        self.pickupEndAt = pickupEndAt
        self.storageMethod = storageMethod
        self.storageAttestation = storageAttestation
        self.allergenDisclosure = allergenDisclosure
        self.allergenUnknown = allergenUnknown
    }
}

public struct ProviderApplicationInput: Sendable {
    public var name: String
    public var contactName: String
    public var phone: String
    public var cityId: String
    public var zoneId: String
    public var pickupAddress: String
    public var pickupInstructions: String
    public var openingHours: String
    public var coordinate: GeoCoordinate
}

// MARK: - Unified Environmental Impact Estimator (Single Source of Truth)

/// Conservative urban retail food-rescue CO₂e estimation model (FAO / WRAP urban surplus baseline:
/// ~0.35 kg average rescued portion × ~2.3 kg CO₂e per kg food ≈ 0.8 kg CO₂e avoided per rescued meal).
/// Always surfaced clearly as an estimate (`~` / `ประมาณการ`) alongside verified meal counts.
public enum FoodLoopImpactMath {
    public static let estimatedKgCO2ePerMeal: Double = 0.8
    public static let estimatedFoodKgPerMeal: Double = 0.35

    public static func estimatedKgCO2e(forMeals meals: Int) -> Double {
        max(0, Double(meals)) * estimatedKgCO2ePerMeal
    }

    public static func estimatedFoodKg(forMeals meals: Int) -> Double {
        max(0, Double(meals)) * estimatedFoodKgPerMeal
    }

    public static func formattedEstimateValue(forMeals meals: Int) -> String {
        String(format: "%.1f", estimatedKgCO2e(forMeals: meals))
    }

    public static func shortCO2eBadge(forMeals meals: Int) -> String {
        "~\(formattedEstimateValue(forMeals: meals)) kg CO₂e"
    }

    public static func compactSavedBadge(forMeals meals: Int) -> String {
        "-\(formattedEstimateValue(forMeals: meals)) kg CO₂e"
    }
}
