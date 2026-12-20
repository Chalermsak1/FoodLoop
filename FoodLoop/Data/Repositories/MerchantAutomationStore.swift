import Foundation
import Observation

// MARK: - Scheduled Recurring Daily Surplus Drops & Last-Hour Auto-Markdown Models

public struct RecurringDropSchedule: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public var providerId: String
    public var title: String
    public var category: FoodCategory
    public var storageMethod: StorageMethod
    public var priceMode: PriceMode
    public var originalPriceSatang: Int?
    public var offerPriceSatang: Int
    public var quantity: Int
    public var dropHour: Int
    public var dropMinute: Int
    public var pickupWindowMinutes: Int
    /// 1 = Sun, 2 = Mon, ..., 7 = Sat (Calendar weekday convention)
    public var weekdays: [Int]
    public var isEnabled: Bool
    public var lastTriggeredAt: Date?

    public init(
        id: String = UUID().uuidString,
        providerId: String,
        title: String,
        category: FoodCategory,
        storageMethod: StorageMethod,
        priceMode: PriceMode,
        originalPriceSatang: Int? = nil,
        offerPriceSatang: Int,
        quantity: Int,
        dropHour: Int,
        dropMinute: Int,
        pickupWindowMinutes: Int = 90,
        weekdays: [Int] = [2, 3, 4, 5, 6],
        isEnabled: Bool = true,
        lastTriggeredAt: Date? = nil
    ) {
        self.id = id
        self.providerId = providerId
        self.title = title
        self.category = category
        self.storageMethod = storageMethod
        self.priceMode = priceMode
        self.originalPriceSatang = originalPriceSatang
        self.offerPriceSatang = offerPriceSatang
        self.quantity = quantity
        self.dropHour = dropHour
        self.dropMinute = dropMinute
        self.pickupWindowMinutes = pickupWindowMinutes
        self.weekdays = weekdays
        self.isEnabled = isEnabled
        self.lastTriggeredAt = lastTriggeredAt
    }

    public var formattedDropTime: String {
        String(format: "%02d:%02d", dropHour, dropMinute)
    }

    @MainActor
    public var localizedTitle: String {
        guard FL.isEnglish else { return title }
        switch title {
        case "กล่องสุ่มอาหารส่วนเกินรอบปิดร้าน":
            return "Closing-Hour Surplus Surprise Box"
        case "ข้าวผัดกะเพราไก่ไข่ดาว (รอบบ่าย)":
            return "Basil Stir-Fry Chicken & Egg (Afternoon Drop)"
        default:
            return FL.listingTitle(title)
        }
    }

    @MainActor
    public var localizedWeekdaySummary: String {
        let sorted = Set(weekdays).sorted()
        if sorted == [1, 2, 3, 4, 5, 6, 7] {
            return FL.t("ทุกวัน", "Every day")
        }
        if sorted == [2, 3, 4, 5, 6] {
            return FL.t("จ.–ศ.", "Mon–Fri")
        }
        if sorted == [1, 7] {
            return FL.t("ส.–อา.", "Sat–Sun")
        }
        let thNames = [1: "อา.", 2: "จ.", 3: "อ.", 4: "พ.", 5: "พฤ.", 6: "ศ.", 7: "ส."]
        let enNames = [1: "Sun", 2: "Mon", 3: "Tue", 4: "Wed", 5: "Thu", 6: "Fri", 7: "Sat"]
        return sorted.compactMap { FL.isEnglish ? enNames[$0] : thNames[$0] }.joined(separator: ", ")
    }

    public func makeTemplate() -> MerchantListingTemplate {
        MerchantListingTemplate(
            id: "sched_tpl_\(id)",
            providerId: providerId,
            title: title,
            description: "Daily scheduled surplus drop from our FoodLoop partner kitchen, freshly prepared today.",
            category: category,
            imagePath: category == .mixedBox ? "demo/bakerybox.jpg" : "demo/krapow.jpg",
            priceMode: priceMode,
            originalPriceSatang: originalPriceSatang,
            offerPriceSatang: offerPriceSatang,
            defaultQuantity: quantity,
            storageMethod: storageMethod,
            allergenDisclosure: [],
            allergenUnknown: category == .mixedBox,
            pickupWindowMinutes: pickupWindowMinutes,
            isSurpriseBag: category == .mixedBox
        )
    }
}

public struct AutoMarkdownConfig: Codable, Equatable, Hashable, Sendable {
    public var isEnabled: Bool
    public var triggerMinutesBeforeClose: Int
    public var targetDiscountPercent: Int
    public var minimumFloorSatang: Int
    public var switchToFreeInFinal15Min: Bool

    public init(
        isEnabled: Bool = true,
        triggerMinutesBeforeClose: Int = 30,
        targetDiscountPercent: Int = 60,
        minimumFloorSatang: Int = 1500,
        switchToFreeInFinal15Min: Bool = false
    ) {
        self.isEnabled = isEnabled
        self.triggerMinutesBeforeClose = triggerMinutesBeforeClose
        self.targetDiscountPercent = targetDiscountPercent
        self.minimumFloorSatang = minimumFloorSatang
        self.switchToFreeInFinal15Min = switchToFreeInFinal15Min
    }
}

public struct ClearanceMarkdownOffer: Equatable, Hashable, Sendable {
    public let originalOfferSatang: Int
    public let clearanceOfferSatang: Int
    public let isFreeClearance: Bool
    public let discountPercent: Int
    public let minutesRemaining: Int

    @MainActor
    public var badgeText: String {
        if isFreeClearance {
            return FL.t("โค้งสุดท้าย · ฟรี ฿0", "Final Call · Free ฿0")
        }
        return FL.t("ลดโค้งสุดท้าย -\(discountPercent)%", "Last-Hour -\(discountPercent)%")
    }
}

// MARK: - Merchant Automation & ESG Export Store

@MainActor
@Observable
public final class MerchantAutomationStore {
    public static let shared = MerchantAutomationStore()

    private let defaults: UserDefaults
    private let storageKey = "com.foodloop.merchant.automation.v1"

    public private(set) var schedulesByProviderId: [String: [RecurringDropSchedule]] = [:]
    public private(set) var markdownByProviderId: [String: AutoMarkdownConfig] = [:]

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        load()
    }

    public func schedules(for providerId: String) -> [RecurringDropSchedule] {
        if let existing = schedulesByProviderId[providerId] {
            return existing
        }
        let defaultsList = Self.defaultSchedules(for: providerId)
        schedulesByProviderId[providerId] = defaultsList
        return defaultsList
    }

    public func markdownConfig(for providerId: String) -> AutoMarkdownConfig {
        markdownByProviderId[providerId] ?? AutoMarkdownConfig()
    }

    public func updateMarkdownConfig(_ config: AutoMarkdownConfig, for providerId: String) {
        markdownByProviderId[providerId] = config
        persist()
    }

    public func addSchedule(_ schedule: RecurringDropSchedule) {
        var list = schedules(for: schedule.providerId)
        list.insert(schedule, at: 0)
        schedulesByProviderId[schedule.providerId] = list
        persist()
    }

    public func toggleSchedule(id: String, providerId: String) {
        var list = schedules(for: providerId)
        guard let idx = list.firstIndex(where: { $0.id == id }) else { return }
        list[idx].isEnabled.toggle()
        schedulesByProviderId[providerId] = list
        persist()
    }

    public func markScheduleTriggered(id: String, providerId: String, at date: Date = Date()) {
        var list = schedules(for: providerId)
        guard let idx = list.firstIndex(where: { $0.id == id }) else { return }
        list[idx].lastTriggeredAt = date
        schedulesByProviderId[providerId] = list
        persist()
    }

    public func deleteSchedule(id: String, providerId: String) {
        var list = schedules(for: providerId)
        list.removeAll { $0.id == id }
        schedulesByProviderId[providerId] = list
        persist()
    }

    /// Evaluates whether an unsold discounted listing qualifies for last-hour smart auto-markdown.
    public func clearanceOffer(
        for listing: FoodListing,
        now: Date = Date()
    ) -> ClearanceMarkdownOffer? {
        let config = markdownConfig(for: listing.providerId)
        guard config.isEnabled,
              listing.isBookable(at: now),
              listing.priceMode == .discounted,
              listing.offerPriceSatang > 0
        else {
            return nil
        }

        let minutesRemaining = Int(ceil(listing.pickupEndAt.timeIntervalSince(now) / 60.0))
        guard minutesRemaining > 0 && minutesRemaining <= config.triggerMinutesBeforeClose else {
            return nil
        }

        if config.switchToFreeInFinal15Min && minutesRemaining <= 15 {
            return ClearanceMarkdownOffer(
                originalOfferSatang: listing.offerPriceSatang,
                clearanceOfferSatang: 0,
                isFreeClearance: true,
                discountPercent: 100,
                minutesRemaining: minutesRemaining
            )
        }

        let basePrice = listing.originalPriceSatang ?? listing.offerPriceSatang
        let targetRate = Double(max(10, min(90, 100 - config.targetDiscountPercent))) / 100.0
        let rawSatang = Int((Double(basePrice) * targetRate / 100.0).rounded()) * 100
        let flooredSatang = max(config.minimumFloorSatang, rawSatang)

        guard flooredSatang < listing.offerPriceSatang else { return nil }
        let effectiveDiscount = basePrice > 0
            ? Int(((Double(basePrice - flooredSatang) / Double(basePrice)) * 100.0).rounded())
            : config.targetDiscountPercent

        return ClearanceMarkdownOffer(
            originalOfferSatang: listing.offerPriceSatang,
            clearanceOfferSatang: flooredSatang,
            isFreeClearance: false,
            discountPercent: max(1, min(99, effectiveDiscount)),
            minutesRemaining: minutesRemaining
        )
    }

    /// Generates an authentic UTF-8 BOM Business & ESG Food-Rescue CSV report for partner stores
    /// (verified rescued units only — zero invented kg/CO2 claims, plus PromptPay & BYOC stats).
    public static func makeBusinessAndESGReportCSV(
        providerName: String,
        listings: [FoodListing],
        reservations: [Reservation],
        impact: ImpactSummary,
        simStore: FoodPreparationSimulationStore,
        engagementStore: DinerEngagementStore,
        generatedAt: Date = Date()
    ) -> String {
        let iso = ISO8601DateFormatter()
        let pickedUp = reservations.filter { $0.status == .pickedUp || simStore.stage(for: $0) == .handedOver }
        let noShows = reservations.filter { $0.status == .noShow || $0.cancellationReason?.contains("No-Show") == true }
        let totalUnitsPosted = listings.reduce(0) { $0 + $1.totalQuantity }
        let totalUnitsClaimed = listings.reduce(0) { $0 + max(0, $1.totalQuantity - $1.availableQuantity) }
        let sellThroughPct = totalUnitsPosted > 0
            ? Int((Double(totalUnitsClaimed) / Double(totalUnitsPosted) * 100.0).rounded())
            : 0
        let visionVerifiedCount = reservations.filter { simStore.safetyCheck(for: $0.id)?.overallPassed == true }.count
        let byocCount = reservations.filter { engagementStore.isBYOC(reservationId: $0.id) }.count
        let revenueSatang = pickedUp.reduce(0) { $0 + $1.amountDueSatang }
        let revenueTHB = String(format: "%.2f", Double(revenueSatang) / 100.0)

        func csvEscape(_ value: String) -> String {
            let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(escaped)\""
        }

        var lines: [String] = [
            "FoodLoop Partner ESG & Operations Summary",
            "Store,\(csvEscape(providerName))",
            "Generated At,\(iso.string(from: generatedAt))",
            "",
            "Metric,Value",
            "Verified Rescued Units (Total),\(impact.totalUnits)",
            "Verified Free Meals Shared,\(impact.freeUnits)",
            "Verified Discounted Meals Rescued,\(impact.discountedUnits)",
            "Completed Pickups,\(impact.completedPickups)",
            "Today Sell-Through Rate (%),\(sellThroughPct)%",
            "Recovered Revenue (THB),\(revenueTHB)",
            "Vision OCR Safety Verified Orders,\(visionVerifiedCount)",
            "BYOC Zero-Plastic Containers Saved,\(byocCount)",
            "No-Show Orders Relisted,\(noShows.count)",
            "",
            "Reference Code,Dish,Quantity,Status,Price Mode,Amount (THB),BYOC,Vision OCR Temp"
        ]

        for res in reservations.sorted(by: { $0.createdAt > $1.createdAt }) {
            let thb = String(format: "%.2f", Double(res.amountDueSatang) / 100.0)
            let byocFlag = engagementStore.isBYOC(reservationId: res.id) ? "Yes" : "No"
            let ocrTemp = simStore.safetyCheck(for: res.id)?.formattedTemperature ?? "-"
            lines.append([
                csvEscape(res.referenceCode),
                csvEscape(res.listingTitle),
                "\(res.quantity)",
                csvEscape(res.status.rawValue),
                csvEscape(res.priceMode.rawValue),
                thb,
                byocFlag,
                csvEscape(ocrTemp)
            ].joined(separator: ","))
        }

        // UTF-8 BOM ensures Excel / Numbers render Thai characters cleanly without garbling
        return "\u{FEFF}" + lines.joined(separator: "\n")
    }

    public static func writeReportCSVToTempFile(
        csv: String,
        providerName: String
    ) -> URL? {
        let safeName = providerName
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .prefix(3)
            .joined(separator: "_")
        let filename = "FoodLoop_ESG_\(safeName.isEmpty ? "Partner" : safeName).csv"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
        do {
            try csv.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }

    // MARK: Defaults & Persistence

    private static func defaultSchedules(for providerId: String) -> [RecurringDropSchedule] {
        [
            RecurringDropSchedule(
                id: "sched_\(providerId)_evening_box",
                providerId: providerId,
                title: "Closing-Hour Surplus Surprise Box",
                category: .mixedBox,
                storageMethod: .ambientSealed,
                priceMode: .discounted,
                originalPriceSatang: 12000,
                offerPriceSatang: 5900,
                quantity: 5,
                dropHour: 19,
                dropMinute: 0,
                pickupWindowMinutes: 90,
                weekdays: [2, 3, 4, 5, 6],
                isEnabled: true
            ),
            RecurringDropSchedule(
                id: "sched_\(providerId)_lunch_krapow",
                providerId: providerId,
                title: "Basil Stir-Fry Chicken & Egg (Afternoon Drop)",
                category: .cookedMeal,
                storageMethod: .hotAbove63C,
                priceMode: .discounted,
                originalPriceSatang: 6000,
                offerPriceSatang: 3500,
                quantity: 4,
                dropHour: 14,
                dropMinute: 30,
                pickupWindowMinutes: 90,
                weekdays: [1, 2, 3, 4, 5, 6, 7],
                isEnabled: true
            )
        ]
    }

    private struct Blob: Codable {
        var schedulesByProviderId: [String: [RecurringDropSchedule]]
        var markdownByProviderId: [String: AutoMarkdownConfig]
    }

    private func load() {
        guard let data = defaults.data(forKey: storageKey),
              let blob = try? JSONDecoder().decode(Blob.self, from: data)
        else { return }
        schedulesByProviderId = blob.schedulesByProviderId
        markdownByProviderId = blob.markdownByProviderId
    }

    private func persist() {
        let blob = Blob(
            schedulesByProviderId: schedulesByProviderId,
            markdownByProviderId: markdownByProviderId
        )
        if let data = try? JSONEncoder().encode(blob) {
            defaults.set(data, forKey: storageKey)
        }
    }
}
