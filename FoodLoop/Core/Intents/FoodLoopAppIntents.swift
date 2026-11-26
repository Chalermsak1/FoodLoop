import AppIntents
import Foundation

// MARK: - Native Siri & Spotlight Shortcuts via Apple AppIntents

/// Siri / Spotlight Action 1: Find free surplus food nearby in FoodLoop.
public struct FindFreeFoodNearbyIntent: AppIntent {
    public static let title: LocalizedStringResource = "Find Free Surplus Food"
    public static let description = IntentDescription("Discover available free surplus meals from verified partner stores across Bangkok's 50 districts.")
    public static let openAppWhenRun: Bool = true

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true)
        var filter = ListingFilter()
        filter.priceMode = .free

        var freeCount = 0
        var sampleTitles: [String] = []
        for try await batch in engine.observeListings(filter: filter) {
            freeCount = batch.count
            sampleTitles = batch.prefix(2).map { FL.listingTitle($0.title) }
            break
        }

        let summary: String
        if freeCount > 0 {
            let names = sampleTitles.joined(separator: ", ")
            summary = FL.t(
                "พบอาหารแจกฟรี \(freeCount) รายการในกรุงเทพฯ เช่น \(names) — กำลังเปิด FoodLoop ให้คุณแล้ว",
                "Found \(freeCount) free surplus meals across Bangkok including \(names). Opening FoodLoop."
            )
        } else {
            summary = FL.t(
                "กำลังเปิด FoodLoop เพื่อค้นหาอาหารส่วนเกินคุณภาพดีใกล้คุณ",
                "Opening FoodLoop to check nearby surplus meals."
            )
        }
        return .result(dialog: IntentDialog(stringLiteral: summary))
    }
}

/// Siri / Spotlight Action 2: Read out active Offline Pickup QR pass details hands-free.
public struct ShowFoodLoopPickupPassIntent: AppIntent {
    public static let title: LocalizedStringResource = "Show My FoodLoop Pickup Pass"
    public static let description = IntentDescription("Checks your offline-cached Zero-PII FoodLoop Pickup QR pass and opens it for counter handover.")
    public static let openAppWhenRun: Bool = true

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let activePasses = OfflinePickupPassCache.shared.activePasses()
        if let pass = activePasses.first {
            let dish = FL.listingTitle(pass.listingTitle)
            let store = FL.providerName(pass.providerName)
            let until = FL.timeString(pass.pickupEndAt)
            let message = FL.t(
                "บัตรรับอาหาร \(pass.referenceCode) พร้อมใช้ออฟไลน์แล้ว: \(dish) จาก \(store) รับได้ถึง \(until)",
                "Your offline pickup pass \(pass.referenceCode) is ready: \(dish) from \(store), pickup by \(until)."
            )
            return .result(dialog: IntentDialog(stringLiteral: message))
        }
        let emptyMessage = FL.t(
            "ยังไม่มีบัตรรับอาหารที่รอรับในขณะนี้ กำลังเปิด FoodLoop เพื่อดูเมนูใกล้คุณ",
            "No active pickup pass cached right now. Opening FoodLoop to browse nearby meals."
        )
        return .result(dialog: IntentDialog(stringLiteral: emptyMessage))
    }
}

/// Siri / Spotlight Action 3: Check QR-verified Bangkok food-rescue impact without opening the app.
public struct CheckFoodLoopImpactIntent: AppIntent {
    public static let title: LocalizedStringResource = "Check FoodLoop Rescue Impact"
    public static let description = IntentDescription("Reports QR-verified surplus meals rescued across Bangkok.")
    public static let openAppWhenRun: Bool = false

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true)
        let summary = try await engine.fetchCityImpact(cityId: PilotCity.bangkok.id)
        let message = FL.t(
            "ชุมชน FoodLoop กรุงเทพฯ ช่วยส่งต่ออาหารส่วนเกินสำเร็จแล้ว \(summary.totalUnits) ชุด (แจกฟรี \(summary.freeUnits) ชุด · ราคาพิเศษ \(summary.discountedUnits) ชุด)",
            "FoodLoop Bangkok has rescued \(summary.totalUnits) QR-verified surplus meals (\(summary.freeUnits) free, \(summary.discountedUnits) discounted)."
        )
        return .result(dialog: IntentDialog(stringLiteral: message))
    }
}

/// Registers FoodLoop's Siri & Shortcuts phrases automatically with Spotlight & the Shortcuts app.
public struct FoodLoopAppShortcuts: AppShortcutsProvider {
    public static var shortcutTileColor: ShortcutTileColor { .lime }

    public static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: FindFreeFoodNearbyIntent(),
            phrases: [
                "Find free food in \(.applicationName)",
                "Browse surplus meals in \(.applicationName)"
            ],
            shortTitle: "Free Food Nearby",
            systemImageName: "leaf.fill"
        )
        AppShortcut(
            intent: ShowFoodLoopPickupPassIntent(),
            phrases: [
                "Show my pickup QR in \(.applicationName)",
                "Open pickup pass in \(.applicationName)"
            ],
            shortTitle: "Pickup QR Pass",
            systemImageName: "qrcode"
        )
        AppShortcut(
            intent: CheckFoodLoopImpactIntent(),
            phrases: [
                "Check rescue impact in \(.applicationName)",
                "How many meals rescued in \(.applicationName)"
            ],
            shortTitle: "Rescue Impact",
            systemImageName: "chart.bar.fill"
        )
    }
}
