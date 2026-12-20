import Foundation
import Observation

/// Supported in-app display languages with live reactive switching (no app restart required).
public enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case thai = "th"
    case english = "en"

    public var id: String { rawValue }

    public var shortCode: String {
        switch self {
        case .thai: return "ไทย"
        case .english: return "EN"
        }
    }

    public var fullLabel: String {
        switch self {
        case .thai: return "ไทย (TH)"
        case .english: return "English (EN)"
        }
    }

    public var locale: Locale {
        switch self {
        case .thai: return Locale(identifier: "th_TH")
        case .english: return Locale(identifier: "en_US")
        }
    }
}

/// Reactive @Observable language manager enabling instant TH ↔ EN switching across every
/// SwiftUI view, TipKit guidance banner, and Bangkok pilot listing for bilingual judging & inclusivity.
@MainActor
@Observable
public final class FoodLoopLanguageManager {
    public static let shared = FoodLoopLanguageManager()

    private nonisolated static let storageKey = "foodloop.appLanguage.v1"

    /// Thread-safe snapshot for nonisolated contexts (such as `TipKit` `Tip` conformances).
    public nonisolated static var currentLanguageThreadSafe: AppLanguage {
        if let saved = UserDefaults.standard.string(forKey: storageKey),
           let parsed = AppLanguage(rawValue: saved)
        {
            return parsed
        }
        return .english
    }

    public var language: AppLanguage {
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: Self.storageKey)
            if oldValue != language {
                Task { @MainActor in
                    await PickupLiveActivityManager.shared.refreshLanguageForActiveTrackers()
                }
            }
        }
    }

    public init(initialLanguage: AppLanguage? = nil) {
        if let initialLanguage {
            self.language = initialLanguage
            UserDefaults.standard.set(initialLanguage.rawValue, forKey: Self.storageKey)
            return
        }
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("--lang=en") {
            self.language = .english
            UserDefaults.standard.set(AppLanguage.english.rawValue, forKey: Self.storageKey)
            return
        } else if args.contains("--lang=th") {
            self.language = .thai
            UserDefaults.standard.set(AppLanguage.thai.rawValue, forKey: Self.storageKey)
            return
        }
        #endif
        if let saved = UserDefaults.standard.string(forKey: Self.storageKey),
           let parsed = AppLanguage(rawValue: saved),
           ProcessInfo.processInfo.environment.keys.contains("XCTestConfigurationFilePath")
        {
            self.language = parsed
        } else {
            self.language = .english
            UserDefaults.standard.set(AppLanguage.english.rawValue, forKey: Self.storageKey)
        }
    }

    public var isEnglish: Bool {
        language == .english
    }

    public func toggle() {
        language = (language == .thai) ? .english : .thai
    }

    public func set(_ newLanguage: AppLanguage) {
        guard language != newLanguage else { return }
        language = newLanguage
    }

    public func text(_ thai: String, _ english: String) -> String {
        language == .english ? english : thai
    }
}

/// Ergonomic `@MainActor` bilingual lookup helpers that automatically subscribe SwiftUI views
/// to `FoodLoopLanguageManager.shared.language` via Swift Observation.
@MainActor
public enum FL {
    public static var language: AppLanguage {
        FoodLoopLanguageManager.shared.language
    }

    public static var isEnglish: Bool {
        FoodLoopLanguageManager.shared.isEnglish
    }

    public static var locale: Locale {
        FoodLoopLanguageManager.shared.language.locale
    }

    public static func t(_ thai: String, _ english: String) -> String {
        FoodLoopLanguageManager.shared.text(thai, english)
    }

    // MARK: - Domain Enum & Geography Localization

    public static func zoneName(_ zone: PilotZone?) -> String {
        guard let zone else {
            return t("กรุงเทพมหานคร (50 เขต)", "Bangkok (50 Districts)")
        }
        return isEnglish ? "\(zone.nameEn) District" : zone.nameTh
    }

    public static func zoneShortName(_ zone: PilotZone?) -> String {
        guard let zone else {
            return t("กรุงเทพฯ · 50 เขต", "Bangkok · 50 Districts")
        }
        return isEnglish ? zone.nameEn : zone.nameTh
    }

    public static func zoneLandmark(_ zone: PilotZone?) -> String {
        guard let zone else {
            return t("แตะเลือกเขต · ครบ 6 กลุ่มเขต", "Tap to choose from 50 Bangkok districts")
        }
        if isEnglish {
            return "\(districtGroup(zone.districtGroup)) · Bangkok"
        }
        return zone.landmarkHintTh.isEmpty ? "กรุงเทพมหานคร" : zone.landmarkHintTh
    }

    public static func districtGroup(_ group: BangkokDistrictGroup) -> String {
        switch group {
        case .central: return t("กรุงเทพกลาง", "Central Bangkok")
        case .south: return t("กรุงเทพใต้", "South Bangkok")
        case .north: return t("กรุงเทพเหนือ", "North Bangkok")
        case .east: return t("กรุงเทพตะวันออก", "East Bangkok")
        case .northThonburi: return t("กรุงธนเหนือ", "North Thonburi")
        case .southThonburi: return t("กรุงธนใต้", "South Thonburi")
        }
    }

    public static func category(_ category: FoodCategory) -> String {
        switch category {
        case .cookedMeal: return t("อาหารปรุงสำเร็จ", "Prepared Meals")
        case .bakery: return t("เบเกอรี่ / ของหวาน", "Bakery & Sweets")
        case .beverage: return t("เครื่องดื่ม", "Beverages")
        case .freshProduce: return t("ผัก / ผลไม้", "Fresh Produce")
        case .mixedBox: return t("ชุดอาหารรวม", "Meal Bundles")
        }
    }

    public static func priceMode(_ mode: PriceMode) -> String {
        switch mode {
        case .free: return t("แจกฟรี", "Free ฿0")
        case .discounted: return t("ราคาพิเศษ", "Discounted")
        }
    }

    public static func paymentMethod(_ method: PaymentMethod) -> String {
        switch method {
        case .free: return t("แจกฟรี", "Free")
        case .promptPayQR: return t("พร้อมเพย์ QR (PromptPay)", "PromptPay QR")
        case .payAtPickup: return t("ชำระ ณ จุดรับอาหาร", "Pay at Pickup")
        }
    }

    public static func paymentStatus(_ status: PaymentStatus) -> String {
        switch status {
        case .notRequired: return t("ไม่มีค่าใช้จ่าย", "No Payment Needed")
        case .pending: return t("รอชำระเงิน", "Awaiting Payment")
        case .paid: return t("ชำระผ่านพร้อมเพย์แล้ว", "Paid via PromptPay")
        case .refunded: return t("คืนเงินพร้อมเพย์แล้ว", "PromptPay Refunded")
        case .expired: return t("QR หมดอายุ", "QR Expired")
        }
    }

    public static func reservationStatus(_ status: ReservationStatus) -> String {
        switch status {
        case .confirmed: return t("รอรับ", "Ready / Active")
        case .pickedUp: return t("รับแล้ว", "Picked Up")
        case .cancelledBySeeker: return t("ยกเลิกโดยผู้รับ", "Cancelled by Diner")
        case .cancelledByProvider: return t("ยกเลิกโดยร้านค้า", "Cancelled by Merchant")
        case .expired: return t("หมดเวลา", "Expired")
        case .noShow: return t("ไม่มารับตามเวลา", "No-Show")
        }
    }

    public static func storageMethod(_ method: StorageMethod) -> String {
        switch method {
        case .chilledBelow5C: return t("เก็บในตู้เย็น (ต่ำกว่า 5°C)", "Chilled (< 5°C)")
        case .hotAbove63C: return t("ควบคุมความร้อน (มากกว่า 63°C)", "Hot-Held (> 63°C)")
        case .ambientSealed: return t("อุณหภูมิห้องในภาชนะปิดสนิท", "Sealed Ambient Container")
        case .frozen: return t("แช่แข็ง (ต่ำกว่า -18°C)", "Frozen (< -18°C)")
        }
    }

    public static func prepStageTitle(_ stage: FoodPreparationStage) -> String {
        switch stage {
        case .orderReceived: return t(stage.titleTh, "Order Received by Kitchen")
        case .preparingInKitchen: return t(stage.titleTh, "Preparing Surplus Meal")
        case .safetyCheckedAndPacked: return t(stage.titleTh, "Temp Checked & Sealed Safely")
        case .readyAtCounter: return t(stage.titleTh, "Ready at Pickup Counter")
        case .handedOver: return t(stage.titleTh, "QR Scanned · Handed Over")
        }
    }

    public static func prepStageBadge(_ stage: FoodPreparationStage) -> String {
        switch stage {
        case .orderReceived: return t(stage.shortBadgeTh, "Incoming")
        case .preparingInKitchen: return t(stage.shortBadgeTh, "Preparing")
        case .safetyCheckedAndPacked: return t(stage.shortBadgeTh, "Sealed")
        case .readyAtCounter: return t(stage.shortBadgeTh, "Ready")
        case .handedOver: return t(stage.shortBadgeTh, "Completed")
        }
    }

    public static func prepStageAction(_ stage: FoodPreparationStage) -> String {
        switch stage {
        case .orderReceived: return t(stage.merchantActionTitleTh, "Start Kitchen Prep")
        case .preparingInKitchen: return t(stage.merchantActionTitleTh, "Verify Temp & Seal")
        case .safetyCheckedAndPacked: return t(stage.merchantActionTitleTh, "Stage & Notify Diner")
        case .readyAtCounter: return t(stage.merchantActionTitleTh, "Scan QR & Hand Over")
        case .handedOver: return t(stage.merchantActionTitleTh, "Handover Complete")
        }
    }

    public static func prepStageDetail(_ stage: FoodPreparationStage) -> String {
        switch stage {
        case .orderReceived:
            return t(stage.detailTh, "Stock is atomically reserved and sent straight to the store counter KDS.")
        case .preparingInKitchen:
            return t(stage.detailTh, "Staff are packing quality surplus portions into clean food-grade containers.")
        case .safetyCheckedAndPacked:
            return t(stage.detailTh, "Storage temperature verified and allergen disclosure label applied.")
        case .readyAtCounter:
            return t(stage.detailTh, "Sealed FoodLoop bag is staged at the pickup counter—walk in anytime before cutoff.")
        case .handedOver:
            return t(stage.detailTh, "Single-use QR verified on counter. Meal rescued and CO₂ savings recorded.")
        }
    }

    // MARK: - Bilingual Allergen & Bangkok Pilot Content Translation

    public static func allergen(_ raw: String) -> String {
        guard isEnglish else { return raw }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let mapping: [String: String] = [
            "ถั่วลิสง": "Peanuts",
            "ถั่วเปลือกแข็ง": "Tree Nuts",
            "นม": "Dairy",
            "นมวัว": "Dairy",
            "ไข่": "Eggs",
            "กะทิ": "Coconut Milk",
            "กุ้ง / สัตว์มีเปลือก": "Shellfish / Shrimp",
            "อาหารทะเล": "Seafood",
            "กุ้ง": "Shrimp",
            "ปลา": "Fish",
            "แป้งสาลี / กลูเตน": "Wheat / Gluten",
            "กลูเตน": "Gluten",
            "ถั่วเหลือง": "Soy",
            "งา": "Sesame",
            "เนื้อหมู": "Pork",
            "เนื้อวัว": "Beef",
            "อาหารเผ็ด": "Spicy Food",
            "ผงชูรส": "MSG",
            "แอลกอฮอล์": "Alcohol",
            "ไม่ทราบส่วนผสมแน่ชัด": "Undisclosed Allergens"
        ]
        return mapping[trimmed] ?? trimmed
    }

    public static func userDisplayName(_ raw: String) -> String {
        guard isEnglish else { return raw }
        switch raw {
        case "คุณพลอย (ผู้รับอาหาร)": return "Ploy (Diner)"
        case "ร้านครัวใจดี (สาขากรุงเทพฯ)": return "Krua Jai Dee Kitchen (Bangkok)"
        case "ร้านอร่อยย่านสยาม": return "Siam Tasty Kitchen"
        case "ผู้ดูแลระบบ FoodLoop": return "FoodLoop Admin"
        default: return raw
        }
    }

    public static func providerName(_ raw: String, in language: AppLanguage? = nil) -> String {
        let targetIsEnglish = (language ?? FoodLoopLanguageManager.shared.language) == .english
        guard targetIsEnglish else { return raw }
        let mapping: [String: String] = [
            "ร้านครัวใจดี (สาขากรุงเทพฯ)": "Krua Jai Dee Kitchen (Bangkok)",
            "ร้านอร่อยย่านสยาม": "Siam Tasty Kitchen",
            "ครัวบ้านเรา อารีย์": "Baan Rao Kitchen · Ari",
            "อารีย์เบเกอรี่เฮาส์": "Ari Bakery House",
            "กรีนบ็อกซ์ คาเฟ่ สีลม": "GreenBox Café · Silom",
            "สามย่าน บัตเตอร์เบค": "Samyan ButterBake",
            "อารีย์ โรสต์ คอฟฟี่ & ที": "Ari Roast Coffee & Tea",
            "ครัวคอนแวนต์ ข้าวแกงอิ่มสุข": "Convent Rice & Curry",
            "สาทร บรูว์ & มัทฉะ บาร์": "Sathon Brew & Matcha Bar",
            "อโศก เบนโตะ & คัตสึ เฮาส์": "Asok Bento & Katsu House",
            "พร้อมพงษ์ ปาติสเซอรี": "Phrom Phong Patisserie",
            "สุขุมวิท ออร์แกนิก ฟาร์มมาร์เก็ต": "Sukhumvit Organic Farm Market",
            "ทองหล่อ เส้นสด & ผัดซีอิ๊ว": "Thonglor Fresh Noodles",
            "เอกมัย บรันช์ & โรสเตอรี": "Ekkamai Brunch & Roastery",
            "โรงอาหารสีเขียว จตุจักร – เกษตร": "Green Canteen · Chatuchak",
            "ปันสุขผลไม้สด & ของหวาน ลาดพร้าว": "Pansuk Fresh Fruits · Lat Phrao",
            "เบเกอรี่อุ่นใจ สีลม": "Unjai Bakery · Silom",
            "คาเฟ่ใบตอง ทองหล่อ": "Bai Tong Café · Thonglor",
            "ครัวอโศกรักษ์โลก": "Eco Asok Kitchen"
        ]
        return mapping[raw] ?? raw
    }

    public static func listingTitle(_ raw: String, in language: AppLanguage? = nil) -> String {
        let targetIsEnglish = (language ?? FoodLoopLanguageManager.shared.language) == .english
        guard targetIsEnglish else { return raw }
        let mapping: [String: String] = [
            "ข้าวมันไก่ (เหลือวันนี้)": "Hainanese Chicken Rice (Today's Surplus)",
            "ข้าวเหนียวมะม่วง": "Mango Sticky Rice",
            "ข้าวผัดกะเพราไก่ไข่ดาว": "Basil Stir-Fry Chicken & Fried Egg",
            "ชาไทยเย็น (บรรจุขวด)": "Iced Thai Milk Tea (Bottled)",
            "ผัดไทยกุ้งสด": "Fresh Prawn Pad Thai",
            "ครัวซองต์เนยสดอบใหม่ (ชุด 2 ชิ้น)": "Fresh Butter Croissants (2 pcs)",
            "แกงเขียวหวานไก่ + ข้าวหอมมะลิ": "Green Curry Chicken & Jasmine Rice",
            "สลัดหมูย่างงาขาวผักสด (พร้อมน้ำสลัด)": "Grilled Pork Sesame Garden Salad",
            "กล่องสุ่มเบเกอรี่รักษ์โลก (Surplus Box)": "Zero-Waste Bakery Surprise Box",
            "ชุดผลไม้สดหั่นพร้อมทาน (รวม 4 ชนิด)": "Fresh Cut Tropical Fruit Box (4 Kinds)",
            "ลาเต้เย็นคั่วกลาง (บรรจุขวดพร้อมดื่ม)": "Medium-Roast Iced Latte (Bottled)",
            "ชอร์ตเค้กสตรอว์เบอร์รีครีมสดญี่ปุ่น": "Japanese Strawberry Shortcake",
            "เซ็ตเบเกอรี่อบเช้ารวม 2 ชิ้น (แจกฟรี)": "Morning Artisan Bakery Duo (Free)",
            "มัทฉะลาเต้อุจิพรีเมียม (พร้อมรับ)": "Uji Matcha Iced Latte",
            "ข้าวราดแกงเขียวหวานไก่ + ไข่ต้ม (แจกฟรี)": "Green Curry Rice & Boiled Egg (Free)",
            "เซ็ตมัทฉะลาเต้ + ครัวซองต์เนยสด": "Uji Matcha Latte + Butter Croissant Set",
            "ข้าวหน้าหมูทอดคัตสึด้ง (เบนโตะอุ่นร้อน)": "Crispy Pork Katsudon Bento",
            "ข้าวหน้าไก่เทอริยากิ (กล่องปันอิ่มฟรี)": "Teriyaki Chicken Rice (Community Free Box)",
            "สตรอว์เบอร์รีชอร์ตเค้กฝรั่งเศส (ชุด 2 ชิ้น)": "French Strawberry Shortcake (2 Slices)",
            "ถุงผักสลัดและผลไม้ออร์แกนิกคัดสด": "Organic Salad Greens & Fruit Bag",
            "ผัดซีอิ๊วเส้นใหญ่ไก่คะน้าเตาถ่าน": "Wok-Fired Chicken Pad See Ew",
            "ผัดไทยกุ้งสดซอสมะขาม (กล่องพิเศษ)": "Tamarind Prawn Pad Thai (Chef Box)",
            "อาโวคาโดโทสต์ซาวร์โดวจ์ + สลัดผักออร์แกนิก": "Sourdough Avocado Toast & Organic Salad",
            "โคลด์บรูว์ลาเต้คั่วกลาง (ขวดแบ่งปันฟรี)": "Medium-Roast Cold Brew Latte (Free)",
            "ข้าวผัดกะเพราไก่ + ไข่ดาว (โครงการปันอิ่มนิสิตฟรี)": "Chicken Basil Rice & Egg (Student Free Meal)",
            "กล่องผลไม้รวมพร้อมทาน 4 ชนิด (แจกฟรี)": "Assorted Fresh Fruit Cup (Free)",
            "ถุงสุ่มอาหารดีประจำวัน (Surprise Bag)": "Daily Mystery Surplus Bag",
            "โรลเค้กมัทฉะครีมสดอุจิ": "Uji Matcha Fresh Cream Roll Cake",
            "ชาไทยเย็นชงสดประจำวัน (ขวดปันสุขฟรี)": "Fresh Brewed Iced Thai Tea (Community Free)",
            "ข้าวเหนียวมะม่วงกะทิสด (กล่องแบ่งปัน)": "Fresh Coconut Mango Sticky Rice Box",
            "กาแฟลาเต้เย็นคั่วกลาง (ขวดแบ่งปันฟรี)": "Medium-Roast Iced Latte (Community Free)",
            "แซนด์วิชโฮลวีตผักสดไข่ข้น": "Whole-Wheat Creamy Egg & Greens Sandwich",
            "ครัวซองต์เนยสดอบเช้ารอบปันอิ่ม (แจกฟรี)": "Morning Butter Croissant (Community Free)",
            "ชุดเบเกอรี่คู่เครื่องดื่ม (2 ชิ้น)": "Artisan Bakery Pairing Duo (2 pcs)",
            "มัทฉะเย็นสูตรหวานน้อย (ขวดปันสุขฟรี)": "Lightly Sweetened Iced Matcha (Free)",
            "สลัดผักไฮโดรโปนิกส์งาคั่วสด": "Roasted Sesame Hydroponic Garden Salad"
        ]
        if let exact = mapping[raw] {
            return exact
        }
        if raw.contains("ถุงสุ่ม") {
            return "Daily Mystery Surplus Bag"
        }
        return raw
    }

    public static func timeString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = BangkokDateFormatter.bangkokTimeZone
        formatter.dateFormat = isEnglish ? "HH:mm" : "HH:mm 'น.'"
        return formatter.string(from: date)
    }

    public static func verificationStatus(_ status: VerificationStatus) -> String {
        switch status {
        case .pending: return t(status.displayNameTh, "Pending Review")
        case .approved: return t(status.displayNameTh, "Approved")
        case .rejected: return t(status.displayNameTh, "Rejected")
        case .suspended: return t(status.displayNameTh, "Suspended")
        }
    }

    public static func seekerIdentityStatus(_ status: SeekerIdentityStatus) -> String {
        switch status {
        case .unverified: return t(status.displayNameTh, "Not Verified")
        case .pendingReview: return t(status.displayNameTh, "Under Review")
        case .verified: return t(status.displayNameTh, "Verified")
        case .rejected: return t(status.displayNameTh, "Needs Re-Verification")
        }
    }

    public static func identityDocName(_ doc: IdentityDocumentType) -> String {
        switch doc {
        case .thaiNationalId: return t(doc.displayNameTh, "Thai National ID")
        case .studentOrStaffId: return t(doc.displayNameTh, "Student / Staff ID")
        case .communityMemberId: return t(doc.displayNameTh, "Community ID / Passport")
        }
    }

    public static func identityDocSubtitle(_ doc: IdentityDocumentType) -> String {
        switch doc {
        case .thaiNationalId: return t(doc.subtitleTh, "Verified with masked last 4 digits + photo (PDPA)")
        case .studentOrStaffId: return t(doc.subtitleTh, "For students, university staff, or organization members")
        case .communityMemberId: return t(doc.subtitleTh, "For international residents or community members")
        }
    }

    public static func storage(_ method: StorageMethod) -> String {
        storageMethod(method)
    }

    public static func zoneDisplayName(cityId: String, zoneId: String?) -> String {
        guard let zoneId, let zone = PilotCity.zone(cityId: cityId, zoneId: zoneId) else {
            return t("กรุงเทพมหานคร", "Bangkok")
        }
        return isEnglish ? zone.nameEn : zone.nameTh
    }

    public static func cityName(_ cityId: String) -> String {
        if cityId == PilotCity.bangkok.id {
            return t("กรุงเทพมหานคร", "Bangkok")
        }
        return cityId
    }
}
