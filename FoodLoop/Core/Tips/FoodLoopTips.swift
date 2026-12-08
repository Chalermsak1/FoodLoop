import SwiftUI
import TipKit

// MARK: - FoodLoop Native TipKit Guidance (iOS 17.0+)

/// Central TipKit bootstrap & replay helper so judges can smoothly experience FoodLoop's
/// signature safety, offline QR, and merchant workflows within their 3-minute evaluation.
@MainActor
public enum FoodLoopTipKitManager {
    private static var isConfigured = false

    public static func configureIfNeeded() {
        guard !isConfigured else { return }
        isConfigured = true
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--reset-tips") {
            try? Tips.resetDatastore()
        }
        #endif
        do {
            try Tips.configure([
                .displayFrequency(.immediate),
                .datastoreLocation(.applicationDefault)
            ])
        } catch {
            // Gracefully ignore repeated datastore setup in unit test hosts.
        }
    }

    public static func resetAllTips() {
        try? Tips.resetDatastore()
        isConfigured = false
        configureIfNeeded()
    }
}

/// 1. Welcome screen 3-minute quick-start tip (role switch + bilingual TH/EN).
public struct WelcomeQuickStartTip: Tip {
    public let language: AppLanguage

    public init(language: AppLanguage = FoodLoopLanguageManager.currentLanguageThreadSafe) {
        self.language = language
    }

    public var id: String { "foodloop.tip.welcome_quickstart" }

    public var title: Text {
        Text(
            language == .english
                ? "Try Both Sides in 3 Minutes"
                : "สัมผัส FoodLoop ครบ 2 มุมมองใน 3 นาที"
        )
    }

    public var message: Text? {
        Text(
            language == .english
                ? "Switch Diner/Merchant below or tap Instant Demo—and toggle TH/EN anytime at the top."
                : "สลับโหมดผู้รับอาหาร/ร้านค้า หรือแตะทดลองใช้ทันทีด้านล่าง และเปลี่ยนภาษา ไทย/EN ได้ทุกหน้า"
        )
    }

    public var image: Image? {
        Image(systemName: "sparkles")
    }
}

/// 2. Identity Verification allergen step tip explaining automatic safe filtering & T-12 unknown protection.
public struct SmartAllergenShieldTip: Tip {
    public let language: AppLanguage

    public init(language: AppLanguage = FoodLoopLanguageManager.currentLanguageThreadSafe) {
        self.language = language
    }

    public var id: String { "foodloop.tip.allergen_shield" }

    public var title: Text {
        Text(
            language == .english
                ? "Automatic Personal Allergen Filtering (T-12)"
                : "คัดกรองอาหารที่แพ้อัตโนมัติ (T-12)"
        )
    }

    public var message: Text? {
        Text(
            language == .english
                ? "Select your food allergies or sensitivities once here — Discover will automatically show only items safe for you to eat."
                : "ระบุสารก่อภูมิแพ้หรืออาหารที่หลีกเลี่ยงไว้ที่นี่ ระบบจะคัดกรองหน้าค้นหาให้อัตโนมัติ แสดงเฉพาะเมนูที่คุณรับประทานได้อย่างปลอดภัย"
        )
    }

    public var image: Image? {
        Image(systemName: "shield.checkered")
    }
}

/// 3. Seeker Pickup Pass tip explaining Zero-PII single-use offline QR code.
public struct OfflinePickupQRTip: Tip {
    public let language: AppLanguage

    public init(language: AppLanguage = FoodLoopLanguageManager.currentLanguageThreadSafe) {
        self.language = language
    }

    public var id: String { "foodloop.tip.offline_qr" }

    public var title: Text {
        Text(
            language == .english
                ? "Offline Zero-PII Pickup QR"
                : "QR รับอาหารใช้ออฟไลน์ · ปลอดภัย PDPA"
        )
    }

    public var message: Text? {
        Text(
            language == .english
                ? "Cached on-device for weak-signal counters. No personal data is embedded—switch to Merchant to scan it live!"
                : "บันทึกในเครื่องอัตโนมัติ ใช้แสดงหน้าร้านได้แม้ไม่มีเน็ต และไม่ฝังข้อมูลส่วนตัว—สลับเป็นร้านค้าเพื่อลองสแกนได้ทันที"
        )
    }

    public var image: Image? {
        Image(systemName: "qrcode")
    }
}

/// 4. Merchant Dashboard tip showcasing 10-second Repeat Yesterday & Surprise Bag posting.
public struct MerchantQuickPostTip: Tip {
    public let language: AppLanguage

    public init(language: AppLanguage = FoodLoopLanguageManager.currentLanguageThreadSafe) {
        self.language = language
    }

    public var id: String { "foodloop.tip.merchant_quickpost" }

    public var title: Text {
        Text(
            language == .english
                ? "10-Second Closing-Time Surplus Post"
                : "ลงอาหารส่วนเกินท้ายวันใน 10 วินาที"
        )
    }

    public var message: Text? {
        Text(
            language == .english
                ? "Reuse yesterday's template or publish a Mystery Surplus Bag with mandatory food-safety verification."
                : "ใช้เมนูซ้ำเมื่อวาน หรือเปิด \"ถุงสุ่มอาหารดี\" พร้อมยืนยันมาตรฐานความปลอดภัยอาหารก่อนลงขาย"
        )
    }

    public var image: Image? {
        Image(systemName: "bolt.fill")
    }
}

/// 5. Merchant Counter Scanner / KDS tip for atomic single-use handover & live CO₂ tracking.
public struct MerchantKDSHandoverTip: Tip {
    public let language: AppLanguage

    public init(language: AppLanguage = FoodLoopLanguageManager.currentLanguageThreadSafe) {
        self.language = language
    }

    public var id: String { "foodloop.tip.merchant_handover" }

    public var title: Text {
        Text(
            language == .english
                ? "Atomic Single-Use QR Handover"
                : "สแกน QR ส่งมอบ & บันทึกผลกระทบจริง"
        )
    }

    public var message: Text? {
        Text(
            language == .english
                ? "Scan a diner's QR or tap a live queue reference below to prevent replay and update CO₂ impact instantly."
                : "สแกน QR จากหน้าจอผู้รับหรือแตะรหัสคิวด้านล่าง ระบบป้องกันสแกนซ้ำและอัปเดตสถิติลดขยะอาหารทันที"
        )
    }

    public var image: Image? {
        Image(systemName: "qrcode.viewfinder")
    }
}

/// 6. Merchant Listing Editor tip highlighting on-device Vision + NaturalLanguage allergen label scan.
public struct VisionAllergenScanTip: Tip {
    public let language: AppLanguage

    public init(language: AppLanguage = FoodLoopLanguageManager.currentLanguageThreadSafe) {
        self.language = language
    }

    public var id: String { "foodloop.tip.vision_allergen_scan" }

    public var title: Text {
        Text(
            language == .english
                ? "On-Device Vision AI Allergen Scan"
                : "สแกนสารก่อภูมิแพ้ด้วย Vision AI บนเครื่อง"
        )
    }

    public var message: Text? {
        Text(
            language == .english
                ? "Pick a food or label photo (or tap Sample Label) to detect allergens & dish category offline using Apple Vision + NaturalLanguage."
                : "เลือกรูปอาหาร/ฉลากส่วนผสม (หรือลองสแกนฉลากตัวอย่าง) เพื่อให้ Apple Vision + NaturalLanguage ช่วยตรวจสารก่อภูมิแพ้อัตโนมัติ"
        )
    }

    public var image: Image? {
        Image(systemName: "text.viewfinder")
    }
}

/// Calm, minimalist TipViewStyle aligned with FoodLoop's sunlit botanical design system.
public struct FoodLoopMinimalTipViewStyle: TipViewStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .top, spacing: 11) {
            if let image = configuration.image {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(FoodLoopColors.mint)
                        .frame(width: 34, height: 34)
                    image
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FoodLoopColors.forest)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                if let title = configuration.title {
                    title
                        .font(.caption.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let message = configuration.message {
                    message
                        .font(.caption2)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 4)

            Button {
                FoodLoopHaptics.lightTap()
                configuration.tip.invalidate(reason: .tipClosed)
            } label: {
                Image(systemName: "xmark")
                    .flScaledFont(size: 10, weight: .bold)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                    .frame(width: 24, height: 24)
                    .background(FoodLoopColors.canvas)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(FL.t("ปิดคำแนะนำ", "Dismiss tip"))
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .background(FoodLoopColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(FoodLoopColors.forest.opacity(0.18), lineWidth: 1)
        )
        .shadow(color: FoodLoopColors.forestDeep.opacity(0.08), radius: 8, y: 3)
    }
}

/// 6. Contextual Discover Tip highlighting Rescue Club daily check-in & Lucky Box vouchers.
public struct RescueClubDiscoveryTip: Tip {
    public let language: AppLanguage

    public init(language: AppLanguage = FoodLoopLanguageManager.currentLanguageThreadSafe) {
        self.language = language
    }

    public var id: String { "foodloop.tip.rescue_club_discovery" }

    public var title: Text {
        Text(
            language == .english
                ? "Daily Lucky Box & Eco-Streak"
                : "เปิดกล่องสุ่มรับโค้ดลดฟรีทุกวัน"
        )
    }

    public var message: Text? {
        Text(
            language == .english
                ? "Tap Open Box once a day for bonus vouchers up to ฿35 off and climb Bangkok Eco-Ranks!"
                : "แตะเปิดกล่องสุ่มวันละครั้งเพื่อรับโค้ดลดสูงสุด ฿35 และสะสมสตรีครักษ์โลกได้เลย"
        )
    }

    public var image: Image? {
        Image(systemName: "gift.fill")
    }
}
