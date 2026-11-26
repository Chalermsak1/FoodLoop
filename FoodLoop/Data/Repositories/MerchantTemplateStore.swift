import Foundation
import Observation

// MARK: - Merchant Quick-Post Templates & Surprise Bag ("ถุงสุ่มอาหารดี") Engine

public struct MerchantListingTemplate: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let providerId: String
    public var title: String
    public var description: String
    public var category: FoodCategory
    public var imagePath: String
    public var priceMode: PriceMode
    public var originalPriceSatang: Int?
    public var offerPriceSatang: Int
    public var defaultQuantity: Int
    public var storageMethod: StorageMethod
    public var allergenDisclosure: [String]
    public var allergenUnknown: Bool
    public var pickupWindowMinutes: Int
    public var isSurpriseBag: Bool
    public var lastUsedAt: Date?
    public var useCount: Int

    public init(
        id: String = UUID().uuidString,
        providerId: String,
        title: String,
        description: String,
        category: FoodCategory,
        imagePath: String,
        priceMode: PriceMode,
        originalPriceSatang: Int?,
        offerPriceSatang: Int,
        defaultQuantity: Int = 5,
        storageMethod: StorageMethod,
        allergenDisclosure: [String],
        allergenUnknown: Bool,
        pickupWindowMinutes: Int = 120,
        isSurpriseBag: Bool = false,
        lastUsedAt: Date? = nil,
        useCount: Int = 1
    ) {
        self.id = id
        self.providerId = providerId
        self.title = title
        self.description = description
        self.category = category
        self.imagePath = imagePath
        self.priceMode = priceMode
        self.originalPriceSatang = originalPriceSatang
        self.offerPriceSatang = offerPriceSatang
        self.defaultQuantity = max(1, min(PilotPolicy.maxUnitsPerListing, defaultQuantity))
        self.storageMethod = storageMethod
        self.allergenDisclosure = allergenDisclosure
        self.allergenUnknown = allergenUnknown
        self.pickupWindowMinutes = max(30, min(360, pickupWindowMinutes))
        self.isSurpriseBag = isSurpriseBag
        self.lastUsedAt = lastUsedAt
        self.useCount = useCount
    }

    public var verifiedDiscountPercent: Int? {
        guard priceMode == .discounted,
              let orig = originalPriceSatang,
              orig > offerPriceSatang,
              offerPriceSatang > 0
        else { return nil }
        return Int((Double(orig - offerPriceSatang) / Double(orig) * 100.0).rounded())
    }

    /// Produces a fresh, spec-validated `CreateListingInput` with updated pickup timestamps.
    /// Strictly requires explicit merchant `storageAttestation` before publishing (Spec Section 5.2).
    public func makeFreshPublishInput(
        providerId: String,
        quantityOverride: Int? = nil,
        pickupWindowMinutesOverride: Int? = nil,
        storageAttestation: Bool,
        now: Date = Date()
    ) -> CreateListingInput {
        let qty = max(1, min(PilotPolicy.maxUnitsPerListing, quantityOverride ?? defaultQuantity))
        let duration = max(30, min(360, pickupWindowMinutesOverride ?? pickupWindowMinutes))
        return CreateListingInput(
            providerId: providerId,
            title: title,
            description: description,
            category: category,
            imagePaths: [imagePath],
            priceMode: priceMode,
            originalPriceSatang: priceMode == .free ? nil : originalPriceSatang,
            offerPriceSatang: priceMode == .free ? 0 : offerPriceSatang,
            totalQuantity: qty,
            preparedAt: now.addingTimeInterval(-20 * 60),
            pickupStartAt: now.addingTimeInterval(10 * 60),
            pickupEndAt: now.addingTimeInterval(TimeInterval(duration * 60)),
            storageMethod: storageMethod,
            storageAttestation: storageAttestation,
            allergenDisclosure: allergenUnknown ? [] : allergenDisclosure,
            allergenUnknown: allergenUnknown
        )
    }
}

public enum SurpriseBagPreset: String, CaseIterable, Identifiable, Sendable {
    case bakerySurprise = "surprise_bakery"
    case cookedMealSurprise = "surprise_meal"
    case freeCommunitySurprise = "surprise_free_community"

    public var id: String { rawValue }

    public var badgeLabelTh: String {
        switch self {
        case .bakerySurprise: return "ขายดี · ลด 65%"
        case .cookedMealSurprise: return "ยอดนิยม · ลด 65%"
        case .freeCommunitySurprise: return "แบ่งปันฟรี · ฿0"
        }
    }

    public var taglineTh: String {
        switch self {
        case .bakerySurprise: return "รวมขนมอบและครัวซองต์อบใหม่ประจำวัน 3–4 ชิ้น"
        case .cookedMealSurprise: return "ชุดอาหารปรุงสุกใหม่คัดพิเศษจากครัวประจำวัน"
        case .freeCommunitySurprise: return "ชุดอาหารดีส่งต่อให้ชุมชนโดยไม่มีค่าใช้จ่าย"
        }
    }

    public func makeTemplate(providerId: String) -> MerchantListingTemplate {
        switch self {
        case .bakerySurprise:
            return MerchantListingTemplate(
                id: "\(rawValue)_\(providerId)",
                providerId: providerId,
                title: "ถุงสุ่มเบเกอรี่อาหารดี (Surprise Bag)",
                description: "รวมเบเกอรี่อบสดใหม่วันนี้ 3–4 ชิ้น คัดคุณภาพดีก่อนปิดร้าน (ไม่สามารถเลือกชนิดล่วงหน้าได้)",
                category: .bakery,
                imagePath: "demo/bakery_box.jpg",
                priceMode: .discounted,
                originalPriceSatang: 14_000,
                offerPriceSatang: 4_900,
                defaultQuantity: 5,
                storageMethod: .ambientSealed,
                allergenDisclosure: ["แป้งสาลี / กลูเตน", "นม", "ไข่"],
                allergenUnknown: false,
                pickupWindowMinutes: 120,
                isSurpriseBag: true,
                lastUsedAt: nil,
                useCount: 0
            )
        case .cookedMealSurprise:
            return MerchantListingTemplate(
                id: "\(rawValue)_\(providerId)",
                providerId: providerId,
                title: "ถุงสุ่มอาหารปรุงสดประจำวัน (Surprise Bag)",
                description: "เมนูปรุงสุกใหม่ประจำวัน 1–2 กล่อง บรรจุสะอาดพร้อมอุ่นรับประทาน (รายการเปลี่ยนตามวัตถุดิบคงเหลือ)",
                category: .cookedMeal,
                imagePath: "demo/krapow.jpg",
                priceMode: .discounted,
                originalPriceSatang: 11_000,
                offerPriceSatang: 3_900,
                defaultQuantity: 6,
                storageMethod: .hotAbove63C,
                // Strictly T-12 compliant: daily surprise meal contents vary, so never claim allergen-free
                allergenDisclosure: [],
                allergenUnknown: true,
                pickupWindowMinutes: 120,
                isSurpriseBag: true,
                lastUsedAt: nil,
                useCount: 0
            )
        case .freeCommunitySurprise:
            return MerchantListingTemplate(
                id: "\(rawValue)_\(providerId)",
                providerId: providerId,
                title: "ถุงสุ่มแบ่งปันอาหารดี (แจกฟรีชุมชน)",
                description: "อาหารคุณภาพดีปรุงสุกวันนี้ แบ่งปันให้ผู้รับอาหารใกล้ร้านโดยไม่มีค่าใช้จ่าย",
                category: .cookedMeal,
                imagePath: "demo/salad_bowl.jpg",
                priceMode: .free,
                originalPriceSatang: nil,
                offerPriceSatang: 0,
                defaultQuantity: 4,
                storageMethod: .chilledBelow5C,
                allergenDisclosure: [],
                allergenUnknown: true,
                pickupWindowMinutes: 90,
                isSurpriseBag: true,
                lastUsedAt: nil,
                useCount: 0
            )
        }
    }
}

@MainActor
@Observable
public final class MerchantTemplateStore {
    public static let shared = MerchantTemplateStore()

    public private(set) var savedTemplates: [MerchantListingTemplate] = []

    private let defaults: UserDefaults
    private let storageKey = "foodloop.merchant.templates.v1"

    public init(defaults: UserDefaults = .standard, seedPilotDefaults: Bool = true) {
        self.defaults = defaults
        loadFromDisk()
        if seedPilotDefaults && savedTemplates.isEmpty {
            seedYesterdayPilotTemplates()
        }
    }

    /// Returns "Repeat Yesterday" & saved custom templates for a store, merging persisted templates
    /// with any recently published listings from `existingListings` (deduplicated by title).
    public func repeatYesterdayTemplates(
        for providerId: String,
        existingListings: [FoodListing]
    ) -> [MerchantListingTemplate] {
        var result = savedTemplates.filter { $0.providerId == providerId && !$0.isSurpriseBag }
        var seenTitles = Set(result.map { $0.title.lowercased() })

        for listing in existingListings where listing.providerId == providerId {
            let key = listing.title.lowercased()
            guard !seenTitles.contains(key) else { continue }
            seenTitles.insert(key)
            result.append(
                MerchantListingTemplate(
                    id: "from_listing_\(listing.id)",
                    providerId: providerId,
                    title: listing.title,
                    description: listing.description,
                    category: listing.category,
                    imagePath: listing.primaryImagePath ?? "demo/krapow.jpg",
                    priceMode: listing.priceMode,
                    originalPriceSatang: listing.originalPriceSatang,
                    offerPriceSatang: listing.offerPriceSatang,
                    defaultQuantity: max(1, min(10, listing.totalQuantity)),
                    storageMethod: listing.storageMethod,
                    allergenDisclosure: listing.allergenDisclosure,
                    allergenUnknown: listing.allergenUnknown,
                    pickupWindowMinutes: max(60, Int(listing.pickupEndAt.timeIntervalSince(listing.pickupStartAt) / 60)),
                    isSurpriseBag: false,
                    lastUsedAt: listing.createdAt,
                    useCount: 1
                )
            )
        }

        return result.sorted { lhs, rhs in
            if lhs.useCount != rhs.useCount { return lhs.useCount > rhs.useCount }
            return (lhs.lastUsedAt ?? .distantPast) > (rhs.lastUsedAt ?? .distantPast)
        }
    }

    public func surpriseBagTemplates(for providerId: String) -> [MerchantListingTemplate] {
        SurpriseBagPreset.allCases.map { $0.makeTemplate(providerId: providerId) }
    }

    /// Saves or refreshes a template automatically whenever a merchant publishes a listing.
    @discardableResult
    public func saveTemplate(
        from input: CreateListingInput,
        isSurpriseBag: Bool = false
    ) -> MerchantListingTemplate {
        let now = Date()
        let normalizedTitle = input.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if let idx = savedTemplates.firstIndex(where: {
            $0.providerId == input.providerId &&
            $0.title.caseInsensitiveCompare(normalizedTitle) == .orderedSame
        }) {
            savedTemplates[idx].description = input.description
            savedTemplates[idx].category = input.category
            savedTemplates[idx].priceMode = input.priceMode
            savedTemplates[idx].originalPriceSatang = input.originalPriceSatang
            savedTemplates[idx].offerPriceSatang = input.offerPriceSatang
            savedTemplates[idx].defaultQuantity = input.totalQuantity
            savedTemplates[idx].storageMethod = input.storageMethod
            savedTemplates[idx].allergenDisclosure = input.allergenDisclosure
            savedTemplates[idx].allergenUnknown = input.allergenUnknown
            savedTemplates[idx].lastUsedAt = now
            savedTemplates[idx].useCount += 1
            persistToDisk()
            return savedTemplates[idx]
        }

        let durationMins = max(30, Int(input.pickupEndAt.timeIntervalSince(input.pickupStartAt) / 60))
        let created = MerchantListingTemplate(
            providerId: input.providerId,
            title: normalizedTitle,
            description: input.description,
            category: input.category,
            imagePath: input.imagePaths.first ?? "demo/krapow.jpg",
            priceMode: input.priceMode,
            originalPriceSatang: input.originalPriceSatang,
            offerPriceSatang: input.offerPriceSatang,
            defaultQuantity: input.totalQuantity,
            storageMethod: input.storageMethod,
            allergenDisclosure: input.allergenDisclosure,
            allergenUnknown: input.allergenUnknown,
            pickupWindowMinutes: durationMins,
            isSurpriseBag: isSurpriseBag,
            lastUsedAt: now,
            useCount: 1
        )
        savedTemplates.insert(created, at: 0)
        persistToDisk()
        return created
    }

    public func recordPublished(template: MerchantListingTemplate) {
        let now = Date()
        if let idx = savedTemplates.firstIndex(where: { $0.id == template.id }) {
            savedTemplates[idx].useCount += 1
            savedTemplates[idx].lastUsedAt = now
        } else {
            var copy = template
            copy.useCount = max(1, template.useCount + 1)
            copy.lastUsedAt = now
            savedTemplates.insert(copy, at: 0)
        }
        persistToDisk()
    }

    public func deleteTemplate(id: String) {
        savedTemplates.removeAll { $0.id == id }
        persistToDisk()
    }

    private func seedYesterdayPilotTemplates() {
        let yesterday = Date().addingTimeInterval(-24 * 3600)
        savedTemplates = [
            MerchantListingTemplate(
                id: "tpl_yesterday_krapow",
                providerId: "prov_kruajaidee",
                title: "ข้าวกะเพราไก่ไข่ดาว (ชุดยอดนิยมเมื่อวาน)",
                description: "ผัดกะเพราไก่สับปรุงสดใหม่พร้อมไข่ดาว เหลือจากรอบเย็น บรรจุกล่องสะอาด",
                category: .cookedMeal,
                imagePath: "demo/krapow.jpg",
                priceMode: .discounted,
                originalPriceSatang: 7_500,
                offerPriceSatang: 3_500,
                defaultQuantity: 5,
                storageMethod: .hotAbove63C,
                allergenDisclosure: ["ไข่", "ถั่วเหลือง"],
                allergenUnknown: false,
                pickupWindowMinutes: 120,
                isSurpriseBag: false,
                lastUsedAt: yesterday,
                useCount: 6
            ),
            MerchantListingTemplate(
                id: "tpl_yesterday_mango_free",
                providerId: "prov_kruajaidee",
                title: "ข้าวเหนียวมะม่วงน้ำดอกไม้ (แบ่งปันฟรี)",
                description: "มะม่วงน้ำดอกไม้สุกหวานและข้าวเหนียวมูนสดใหม่ประจำวัน แบ่งปันฟรีให้ชุมชนใกล้ร้าน",
                category: .bakery,
                imagePath: "demo/mango_sticky_rice.jpg",
                priceMode: .free,
                originalPriceSatang: nil,
                offerPriceSatang: 0,
                defaultQuantity: 4,
                storageMethod: .chilledBelow5C,
                allergenDisclosure: ["กะทิ"],
                allergenUnknown: false,
                pickupWindowMinutes: 120,
                isSurpriseBag: false,
                lastUsedAt: yesterday,
                useCount: 4
            )
        ]
    }

    private func loadFromDisk() {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([MerchantListingTemplate].self, from: data)
        else { return }
        savedTemplates = decoded
    }

    private func persistToDisk() {
        guard let data = try? JSONEncoder().encode(savedTemplates) else { return }
        defaults.set(data, forKey: storageKey)
    }
}
