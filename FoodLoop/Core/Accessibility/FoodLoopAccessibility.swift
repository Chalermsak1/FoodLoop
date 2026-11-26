import AVFoundation
import Observation
import SwiftUI
import UIKit

// MARK: - 1. Dynamic Type Scalable Font System (@ScaledMetric)

/// Dynamic Type-aware font modifier using Apple's `@ScaledMetric` so custom-proportioned
/// display headings, micro-badges, and monospaced numeric gauges scale smoothly under
/// iOS Larger Accessibility Text Sizes instead of staying frozen at fixed point sizes.
public struct FoodLoopScaledFontModifier: ViewModifier {
    @ScaledMetric private var scaledSize: CGFloat
    private let weight: Font.Weight
    private let design: Font.Design
    private let maxSize: CGFloat?
    private let isMonospacedDigit: Bool

    public init(
        size: CGFloat,
        weight: Font.Weight = .regular,
        design: Font.Design = .default,
        relativeTo textStyle: Font.TextStyle? = nil,
        maxSize: CGFloat? = nil,
        monospacedDigit: Bool = false
    ) {
        let inferredStyle: Font.TextStyle = textStyle ?? Self.defaultTextStyle(for: size)
        _scaledSize = ScaledMetric(wrappedValue: size, relativeTo: inferredStyle)
        self.weight = weight
        self.design = design
        // Cap extreme scaling gracefully on small pill/badge text while still giving generous enlargement.
        self.maxSize = maxSize ?? max(size * 1.55, size + 6)
        self.isMonospacedDigit = monospacedDigit
    }

    public func body(content: Content) -> some View {
        let effectiveSize = maxSize.map { min(scaledSize, $0) } ?? scaledSize
        let baseFont = Font.system(size: effectiveSize, weight: weight, design: design)
        content.font(isMonospacedDigit ? baseFont.monospacedDigit() : baseFont)
    }

    private static func defaultTextStyle(for size: CGFloat) -> Font.TextStyle {
        switch size {
        case ..<11.5: return .caption2
        case ..<13.5: return .caption
        case ..<15.5: return .subheadline
        case ..<18.5: return .body
        case ..<22.5: return .title3
        case ..<28.5: return .title2
        case ..<35.0: return .title
        default: return .largeTitle
        }
    }
}

/// High-contrast & Differentiate-Without-Color adaptive stroke helper.
public struct FoodLoopAccessibleBorderModifier<S: InsettableShape>: ViewModifier {
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    let shape: S
    let color: Color
    let baseWidth: CGFloat

    public func body(content: Content) -> some View {
        let isHighContrast = differentiateWithoutColor || colorSchemeContrast == .increased
        content.overlay(
            shape.stroke(
                isHighContrast ? color.opacity(min(1.0, 0.85)) : color,
                lineWidth: isHighContrast ? max(1.6, baseWidth * 1.5) : baseWidth
            )
        )
    }
}

public extension View {
    /// Dynamic Type-scaling replacement for fixed `.font(.system(size: ...))` typography.
    func flScaledFont(
        size: CGFloat,
        weight: Font.Weight = .regular,
        design: Font.Design = .default,
        relativeTo textStyle: Font.TextStyle? = nil,
        maxSize: CGFloat? = nil,
        monospacedDigit: Bool = false
    ) -> some View {
        modifier(
            FoodLoopScaledFontModifier(
                size: size,
                weight: weight,
                design: design,
                relativeTo: textStyle,
                maxSize: maxSize,
                monospacedDigit: monospacedDigit
            )
        )
    }

    /// Adaptive accessible border that thickens and deepens under High Contrast or
    /// Differentiate Without Color accessibility settings.
    func flAccessibleBorder<S: InsettableShape>(
        _ shape: S,
        color: Color = FoodLoopColors.border,
        lineWidth: CGFloat = 1
    ) -> some View {
        modifier(FoodLoopAccessibleBorderModifier(shape: shape, color: color, baseWidth: lineWidth))
    }
}

// MARK: - 2. On-Device Bilingual Speech Read-Aloud & VoiceOver Announcements

/// Native `AVSpeechSynthesizer` & VoiceOver live announcement manager designed for low-vision,
/// elderly, and screen-reader users to hear allergen alerts, dish details, and pickup instructions
/// aloud in Thai (`th-TH`) or English (`en-US`).
@MainActor
@Observable
public final class FoodLoopSpeechAccessibilityManager: NSObject, AVSpeechSynthesizerDelegate {
    public static let shared = FoodLoopSpeechAccessibilityManager()

    public private(set) var activeSpeechId: String?

    private let synthesizer = AVSpeechSynthesizer()

    public override init() {
        super.init()
        synthesizer.delegate = self
    }

    public var isSpeakingAny: Bool {
        activeSpeechId != nil
    }

    public func isSpeaking(id: String) -> Bool {
        activeSpeechId == id
    }

    /// Speaks the provided text in the active app language, or stops if the same `id` is already playing.
    public func toggleSpeak(text: String, id: String, language: AppLanguage? = nil) {
        if activeSpeechId == id {
            stop()
            return
        }
        speak(text: text, id: id, language: language)
    }

    public func speak(text: String, id: String, language: AppLanguage? = nil) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }

        let resolvedLang = language ?? FoodLoopLanguageManager.shared.language
        let utterance = AVSpeechUtterance(string: trimmed)
        utterance.voice = AVSpeechSynthesisVoice(language: resolvedLang == .english ? "en-US" : "th-TH")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.94
        utterance.pitchMultiplier = 1.0
        activeSpeechId = id
        synthesizer.speak(utterance)
    }

    public func stop() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        activeSpeechId = nil
    }

    /// Posts an immediate polite VoiceOver announcement for dynamic state changes (allergen alerts,
    /// filter toggles, QR scan verification outcomes).
    public static func announce(_ message: String) {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        UIAccessibility.post(notification: .announcement, argument: trimmed)
    }

    public nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.activeSpeechId = nil
        }
    }

    public nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.activeSpeechId = nil
        }
    }
}

/// Calm, minimalist Audio Read-Aloud button for Dish Detail & Pickup Pass screens.
public struct FoodLoopReadAloudButton: View {
    let speechId: String
    let spokenText: () -> String
    var compact: Bool = false

    @State private var speechManager = FoodLoopSpeechAccessibilityManager.shared

    public init(speechId: String, compact: Bool = false, spokenText: @escaping () -> String) {
        self.speechId = speechId
        self.compact = compact
        self.spokenText = spokenText
    }

    public var body: some View {
        let speaking = speechManager.isSpeaking(id: speechId)
        Button {
            FoodLoopHaptics.lightTap()
            speechManager.toggleSpeak(text: spokenText(), id: speechId)
        } label: {
            HStack(spacing: 4.5) {
                Image(systemName: speaking ? "stop.circle.fill" : "speaker.wave.2")
                    .font(.system(size: 11.5, weight: .semibold))
                Text(
                    speaking
                        ? FL.t("หยุดอ่าน", "Stop")
                        : (compact ? FL.t("ฟังเสียง", "Listen") : FL.t("อ่านออกเสียง", "Read Aloud"))
                )
                .flSingleLineMeta(size: 12.5, weight: .semibold)
            }
            .foregroundStyle(speaking ? .white : FoodLoopColors.forest)
            .padding(.horizontal, speaking || !compact ? 11 : 2)
            .padding(.vertical, speaking || !compact ? 6 : 2)
            .background(speaking ? FoodLoopColors.forest : (compact ? Color.clear : FoodLoopColors.mint))
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .stroke(
                        (!speaking && !compact) ? FoodLoopColors.forest.opacity(0.18) : Color.clear,
                        lineWidth: 1
                    )
            )
            .fixedSize()
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
        .accessibilityLabel(
            speaking
                ? FL.t("หยุดอ่านออกเสียง", "Stop reading aloud")
                : FL.t("อ่านรายละเอียดและข้อมูลสารก่อภูมิแพ้ออกเสียง", "Read details and allergen warnings aloud")
        )
        .accessibilityHint(
            FL.t("ช่วยอ่านข้อมูลสำคัญและคำเตือนภูมิแพ้ด้วยเสียงภาษาไทยหรืออังกฤษ", "Reads key meal, allergen, and pickup details aloud")
        )
    }
}

// MARK: - 3. Rich Semantic VoiceOver Summary Builders

@MainActor
public enum FoodLoopAccessibilityText {
    /// Builds a single clear, natural VoiceOver sentence summarizing a surplus food listing card.
    public static func listingCardSummary(
        listing: FoodListing,
        travelEstimate: PickupTravelEstimate?,
        allergenAssessment: AllergenSafetyAssessment
    ) -> String {
        let title = FL.listingTitle(listing.title)
        let store = FL.providerName(listing.providerName)
        let pricePart: String
        if listing.priceMode == .free {
            pricePart = FL.t("แจกฟรี ไม่มีค่าใช้จ่าย", "Free, zero baht")
        } else {
            let offer = THBFormatter.format(satang: listing.offerPriceSatang)
            if let pct = listing.verifiedDiscountPercent {
                pricePart = FL.t("ราคาพิเศษ \(offer) ลด \(pct) เปอร์เซ็นต์", "Discounted \(offer), \(pct) percent off")
            } else {
                pricePart = FL.t("ราคาพิเศษ \(offer)", "Special price \(offer)")
            }
        }
        let stockPart = FL.t("เหลือ \(listing.availableQuantity) ชุด", "\(listing.availableQuantity) remaining")
        let pickupPart = FL.t("รับได้ถึง \(BangkokDateFormatter.timeString(listing.pickupEndAt)) นาฬิกา", "Pickup until \(FL.timeString(listing.pickupEndAt))")
        let distancePart = travelEstimate.map { ", \($0.localizedCompactBadgeText)" } ?? ""

        let allergenPart: String
        switch allergenAssessment {
        case .directConflict(let matched):
            let list = matched.map(FL.allergen).joined(separator: ", ")
            allergenPart = FL.t(". คำเตือนสารก่อภูมิแพ้ของคุณ: มี \(list)", ". Allergen warning: contains \(list)")
        case .unverifiedListing:
            allergenPart = FL.t(". ร้านยังไม่ระบุสารก่อภูมิแพ้ โปรดสอบถามหน้าร้าน", ". Allergens undisclosed, please verify at counter")
        case .compatible:
            allergenPart = FL.t(". ไม่พบสารก่อภูมิแพ้ตามโปรไฟล์ของคุณ", ". No conflicts with your allergy profile")
        case .noProfileConfigured:
            allergenPart = ""
        }

        return "\(title), \(store), \(pricePart), \(stockPart), \(pickupPart)\(distancePart)\(allergenPart)"
    }

    /// Builds a natural spoken read-aloud script for Dish Detail including T-12 allergen safety.
    public static func listingDetailReadAloud(
        listing: FoodListing,
        travelEstimate: PickupTravelEstimate?,
        allergenAssessment: AllergenSafetyAssessment
    ) -> String {
        let summary = listingCardSummary(listing: listing, travelEstimate: travelEstimate, allergenAssessment: allergenAssessment)
        let storage = FL.storageMethod(listing.storageMethod)
        let disclosed: String
        if listing.allergenUnknown || listing.allergenDisclosure.isEmpty {
            disclosed = FL.t("สารก่อภูมิแพ้: ร้านไม่ได้ระบุ กรุณาสอบถามพนักงานก่อนรับประทาน", "Allergens: not disclosed by store. Please ask staff before eating.")
        } else {
            let names = listing.allergenDisclosure.map(FL.allergen).joined(separator: ", ")
            disclosed = FL.t("สารก่อภูมิแพ้ที่ร้านระบุ: \(names)", "Store-disclosed allergens: \(names).")
        }
        return "\(summary). \(FL.t("วิธีจัดเก็บ: \(storage)", "Storage method: \(storage)")). \(disclosed)"
    }

    /// Builds a spoken read-aloud script for Pickup Pass (booking ref, store, address, instructions).
    public static func pickupPassReadAloud(
        reservation: Reservation,
        travelEstimate: PickupTravelEstimate?
    ) -> String {
        let title = FL.listingTitle(reservation.listingTitle)
        let store = FL.providerName(reservation.providerName)
        let until = FL.isEnglish ? FL.timeString(reservation.pickupEndAt) : "\(BangkokDateFormatter.timeString(reservation.pickupEndAt)) นาฬิกา"
        let eta = travelEstimate.map { FL.t("ระยะทาง \($0.compactBadgeText)", "Travel \($0.localizedCompactBadgeText)") } ?? ""
        let instructions = reservation.pickupInstructions.isEmpty
            ? ""
            : FL.t("คำแนะนำจุดรับ: \(reservation.pickupInstructions)", "Pickup instructions: \(reservation.pickupInstructions)")
        return FL.t(
            "บัตรรับอาหาร หมายเลข \(reservation.referenceCode), เมนู \(title) จำนวน \(reservation.quantity) ชุด จาก \(store), รับได้ถึง \(until), ที่อยู่ \(reservation.pickupAddress). \(eta). \(instructions)",
            "Pickup Pass \(reservation.referenceCode). \(title), quantity \(reservation.quantity), from \(store). Pick up by \(until). Address: \(reservation.pickupAddress). \(eta). \(instructions)"
        )
    }
}
