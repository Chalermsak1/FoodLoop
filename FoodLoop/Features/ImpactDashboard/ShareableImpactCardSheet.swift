import SwiftUI
import UIKit

// MARK: - Shareable Verified Impact Card Payload, Themes & Export Engine

public struct ShareableImpactCardPayload: Equatable, Sendable {
    public let displayTitle: String
    public let scopeBadgeTh: String
    public let scopeBadgeEn: String
    public let totalUnits: Int
    public let freeUnits: Int
    public let discountedUnits: Int
    public let completedPickups: Int
    public let activeProvidersCount: Int
    public let generatedAt: Date

    public init(
        displayTitle: String,
        scopeBadgeTh: String,
        scopeBadgeEn: String,
        totalUnits: Int,
        freeUnits: Int,
        discountedUnits: Int,
        completedPickups: Int,
        activeProvidersCount: Int = 0,
        generatedAt: Date = Date()
    ) {
        self.displayTitle = displayTitle
        self.scopeBadgeTh = scopeBadgeTh
        self.scopeBadgeEn = scopeBadgeEn
        self.totalUnits = totalUnits
        self.freeUnits = freeUnits
        self.discountedUnits = discountedUnits
        self.completedPickups = completedPickups
        self.activeProvidersCount = activeProvidersCount
        self.generatedAt = generatedAt
    }

    public var growthTier: EcoHabitatGrowthTier {
        EcoHabitatGrowthTier.tier(for: totalUnits)
    }

    public var freeRatio: CGFloat {
        guard totalUnits > 0 else { return 0.5 }
        return min(1, max(0, CGFloat(freeUnits) / CGFloat(totalUnits)))
    }

    @MainActor
    public var shareCaptionText: String {
        let tierTitle = growthTier.localizedTitle
        return FL.t(
            "FoodLoop · \(displayTitle) ช่วยส่งต่ออาหารส่วนเกินสำเร็จแล้ว \(totalUnits) ชุด (แจกฟรี \(freeUnits) · ราคาพิเศษ \(discountedUnits)) ผ่านการยืนยัน QR จริง \(completedPickups) ครั้ง · ระดับ \(tierTitle) #FoodLoopBangkok",
            "FoodLoop · \(displayTitle) rescued \(totalUnits) QR-verified surplus meals (\(freeUnits) Free · \(discountedUnits) Deals) across \(completedPickups) handovers · \(tierTitle) tier #FoodLoopBangkok"
        )
    }
}

public enum ImpactCardTheme: String, CaseIterable, Identifiable, Sendable {
    case emeraldForest
    case sunlitCream
    case midnightCanopy

    public var id: String { rawValue }

    @MainActor
    public var localizedTitle: String {
        switch self {
        case .emeraldForest: return FL.t("ป่ามรกต", "Emerald")
        case .sunlitCream: return FL.t("ครีมอุ่น", "Warm Cream")
        case .midnightCanopy: return FL.t("มิดไนท์", "Midnight")
        }
    }

    var swatchColor: Color {
        switch self {
        case .emeraldForest: return FoodLoopColors.forest
        case .sunlitCream: return Color(hex: 0xF7EFE0)
        case .midnightCanopy: return Color(hex: 0x0B1E14)
        }
    }

    var backgroundGradient: [Color] {
        switch self {
        case .emeraldForest:
            return [Color(hex: 0x0B3D20), FoodLoopColors.forest, Color(hex: 0x248948)]
        case .sunlitCream:
            return [Color(hex: 0xFCF8EF), Color(hex: 0xF3F9EF), Color(hex: 0xE5F4E8)]
        case .midnightCanopy:
            return [Color(hex: 0x07140D), Color(hex: 0x0E2B1B), Color(hex: 0x16422A)]
        }
    }

    var isLight: Bool {
        self == .sunlitCream
    }

    var primaryInk: Color {
        isLight ? FoodLoopColors.forest : .white
    }

    var secondaryInk: Color {
        isLight ? FoodLoopColors.inkSecondary : Color.white.opacity(0.84)
    }

    var pillBackground: Color {
        isLight ? FoodLoopColors.mint.opacity(0.9) : Color.white.opacity(0.14)
    }

    var pillForeground: Color {
        isLight ? FoodLoopColors.forest : Color(hex: 0xD8FDE4)
    }

    var tileBackground: Color {
        isLight ? Color.white.opacity(0.88) : Color.white.opacity(0.11)
    }

    var borderStroke: Color {
        isLight ? FoodLoopColors.forest.opacity(0.14) : Color.white.opacity(0.18)
    }

    var freeBarColor: Color {
        isLight ? FoodLoopColors.leaf : Color(hex: 0x7CFF9E)
    }

    var dealsBarColor: Color {
        isLight ? FoodLoopColors.accent : Color(hex: 0xFFD97D)
    }
}

public enum ImpactCardAspect: String, CaseIterable, Identifiable, Sendable {
    case feed4x5
    case story9x16

    public var id: String { rawValue }

    @MainActor
    public var localizedTitle: String {
        switch self {
        case .feed4x5: return FL.t("โพสต์ 4:5", "Feed 4:5")
        case .story9x16: return FL.t("สตอรี่ 9:16", "Story 9:16")
        }
    }

    public var canvasSize: CGSize {
        switch self {
        case .feed4x5: return CGSize(width: 340, height: 425)
        case .story9x16: return CGSize(width: 300, height: 533)
        }
    }
}

/// Renders the editorial verified impact poster into a crisp high-resolution `UIImage` via SwiftUI `ImageRenderer`.
@MainActor
public enum ImpactCardImageRenderer {
    public static func render(
        payload: ShareableImpactCardPayload,
        theme: ImpactCardTheme,
        aspect: ImpactCardAspect,
        scale: CGFloat = 3.0
    ) -> UIImage? {
        let poster = VerifiedImpactPosterCanvas(
            payload: payload,
            theme: theme,
            aspect: aspect
        )
        let renderer = ImageRenderer(content: poster)
        renderer.scale = scale
        renderer.proposedSize = ProposedViewSize(aspect.canvasSize)
        return renderer.uiImage
    }
}

// MARK: - Editorial Poster View (Rendered Live & Exported at 3x Retina)

public struct VerifiedImpactPosterCanvas: View {
    let payload: ShareableImpactCardPayload
    let theme: ImpactCardTheme
    let aspect: ImpactCardAspect

    public init(
        payload: ShareableImpactCardPayload,
        theme: ImpactCardTheme,
        aspect: ImpactCardAspect
    ) {
        self.payload = payload
        self.theme = theme
        self.aspect = aspect
    }

    private var isStory: Bool {
        aspect == .story9x16
    }

    private var milestone: EcoHabitatGrowthTier.MilestoneProgress {
        EcoHabitatGrowthTier.milestoneProgress(for: payload.totalUnits)
    }

    public var body: some View {
        ZStack {
            LinearGradient(
                colors: theme.backgroundGradient,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Soft botanical aurora glows
            Circle()
                .fill(theme.freeBarColor.opacity(theme.isLight ? 0.16 : 0.20))
                .frame(width: 210, height: 210)
                .blur(radius: 36)
                .offset(x: -115, y: -140)

            Circle()
                .fill(theme.dealsBarColor.opacity(theme.isLight ? 0.18 : 0.18))
                .frame(width: 190, height: 190)
                .blur(radius: 34)
                .offset(x: 120, y: 150)

            VStack(spacing: isStory ? 18 : 13) {
                // Top Brand Lockup + Verified Trust Seal
                HStack(alignment: .center) {
                    HStack(spacing: 7) {
                        ZStack {
                            Circle()
                                .fill(theme.isLight ? FoodLoopColors.forest : Color.white.opacity(0.16))
                                .frame(width: 28, height: 28)
                            Image(systemName: "leaf.fill")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(theme.isLight ? .white : Color(hex: 0x8CF7AE))
                        }
                        Text("FoodLoop")
                            .font(.system(size: 16, weight: .heavy, design: .rounded))
                            .foregroundStyle(theme.primaryInk)
                    }

                    Spacer()

                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 10, weight: .bold))
                        Text(FL.t("ยืนยัน QR จริง", "QR-VERIFIED"))
                            .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                            .tracking(0.4)
                    }
                    .foregroundStyle(theme.pillForeground)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(theme.pillBackground)
                    .clipShape(Capsule())
                }

                // Scope Badge & Public Name (Zero PII)
                VStack(spacing: 4) {
                    Text(FL.t(payload.scopeBadgeTh, payload.scopeBadgeEn).uppercased())
                        .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                        .tracking(0.8)
                        .foregroundStyle(theme.pillForeground)
                    Text(payload.displayTitle)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(theme.primaryInk)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }

                // Stylized 2D Botanical Habitat Emblem echoing the RealityKit 3D Globe
                habitatEmblemGraphic

                // Big Verified Meal Counter
                VStack(spacing: 3) {
                    Text(FL.t("\(payload.totalUnits) ชุด", "\(payload.totalUnits) meals"))
                        .font(.system(size: isStory ? 44 : 38, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(theme.primaryInk)
                    Text(FL.t("อาหารส่วนเกินที่ส่งต่อสำเร็จด้วย QR", "QR-Verified Surplus Meals Rescued"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(theme.secondaryInk)
                }

                // Free vs. Discounted Split Bar
                VStack(spacing: 6) {
                    GeometryReader { geo in
                        HStack(spacing: 3) {
                            Capsule()
                                .fill(theme.freeBarColor)
                                .frame(width: max(10, (geo.size.width - 3) * payload.freeRatio))
                            Capsule()
                                .fill(theme.dealsBarColor)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .frame(height: 7)

                    HStack {
                        HStack(spacing: 4) {
                            Circle().fill(theme.freeBarColor).frame(width: 6, height: 6)
                            Text(FL.t("แจกฟรี \(payload.freeUnits) ชุด", "Free \(payload.freeUnits)"))
                        }
                        Spacer()
                        HStack(spacing: 4) {
                            Circle().fill(theme.dealsBarColor).frame(width: 6, height: 6)
                            Text(FL.t("ลดราคา \(payload.discountedUnits) ชุด", "Deals \(payload.discountedUnits)"))
                        }
                    }
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(theme.primaryInk)
                }

                // Clean Metric Strip
                HStack(spacing: 8) {
                    posterStatBox(
                        label: FL.t("ระดับระบบนิเวศ", "Habitat Tier"),
                        value: milestone.current.localizedShortLabel
                    )
                    posterStatBox(
                        label: FL.t("ส่งมอบสำเร็จ", "QR Handovers"),
                        value: "\(payload.completedPickups)"
                    )
                    if payload.activeProvidersCount > 0 {
                        posterStatBox(
                            label: FL.t("ร้านพันธมิตร", "Partners"),
                            value: "\(payload.activeProvidersCount)"
                        )
                    }
                }

                if isStory {
                    Spacer(minLength: 4)
                }

                // Honest Evidence-Based Footer
                VStack(spacing: 4) {
                    Divider()
                        .overlay(theme.borderStroke)
                    HStack {
                        Text(FL.t("Bangkok 50 เขต · นับเฉพาะ PICKED_UP จริง", "Bangkok 50 Districts · PICKED_UP Only"))
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(theme.secondaryInk)
                        Spacer()
                        Text("foodloop.app")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .foregroundStyle(theme.pillForeground)
                    }
                    .padding(.top, 2)
                }
            }
            .padding(isStory ? 22 : 18)
        }
        .frame(width: aspect.canvasSize.width, height: aspect.canvasSize.height)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(theme.borderStroke, lineWidth: 1.2)
        )
    }

    private var habitatEmblemGraphic: some View {
        let tier = payload.growthTier
        let orbCount = max(6, min(12, 4 + tier.rawValue * 2))
        let freeOrbs = max(1, Int((Double(orbCount) * Double(payload.freeRatio)).rounded()))

        return ZStack {
            // Outer Emerald Halo (Tier 3+)
            if tier.rawValue >= EcoHabitatGrowthTier.thrivingCanopy.rawValue {
                Circle()
                    .stroke(
                        theme.freeBarColor.opacity(theme.isLight ? 0.35 : 0.40),
                        style: StrokeStyle(lineWidth: 1.2, dash: [4, 5])
                    )
                    .frame(width: isStory ? 124 : 104, height: isStory ? 124 : 104)
            }

            // Golden FoodLoop Orbital Ring
            Ellipse()
                .stroke(
                    LinearGradient(
                        colors: [theme.dealsBarColor, theme.freeBarColor, theme.dealsBarColor],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    style: StrokeStyle(lineWidth: 2.2, dash: [8, 5])
                )
                .frame(width: isStory ? 114 : 96, height: isStory ? 54 : 44)
                .rotationEffect(.degrees(-16))

            // Core Botanical Sphere
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(hex: 0x35B562), FoodLoopColors.forest, Color(hex: 0x0A3D1F)],
                            center: .topLeading,
                            startRadius: 6,
                            endRadius: 46
                        )
                    )
                    .frame(width: isStory ? 74 : 62, height: isStory ? 74 : 62)
                    .shadow(color: FoodLoopColors.forest.opacity(0.35), radius: 10, y: 4)

                Image(systemName: tier.symbolName)
                    .font(.system(size: isStory ? 28 : 24, weight: .bold))
                    .foregroundStyle(Color(hex: 0xC8FFE0))
            }

            // Orbiting Vitality Orbs around the emblem
            ForEach(0..<orbCount, id: \.self) { idx in
                let angle = (Double(idx) / Double(orbCount)) * Double.pi * 2.0
                let radiusX: Double = isStory ? 54 : 46
                let radiusY: Double = isStory ? 34 : 28
                let isFree = idx < freeOrbs
                Circle()
                    .fill(isFree ? theme.freeBarColor : theme.dealsBarColor)
                    .frame(width: isFree ? 8 : 7, height: isFree ? 8 : 7)
                    .offset(x: cos(angle) * radiusX, y: sin(angle) * radiusY)
            }
        }
        .frame(height: isStory ? 126 : 104)
    }

    private func posterStatBox(label: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 12.5, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(theme.primaryInk)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(label)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(theme.secondaryInk)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity)
        .background(theme.tileBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

// MARK: - Interactive Shareable Impact Card Sheet

public struct ShareableImpactCardSheet: View {
    @Environment(\.dismiss) private var dismiss

    let payload: ShareableImpactCardPayload

    @State private var selectedTheme: ImpactCardTheme = .emeraldForest
    @State private var selectedAspect: ImpactCardAspect = .feed4x5
    @State private var renderedImage: UIImage?
    @State private var copiedCaption: Bool = false

    public init(payload: ShareableImpactCardPayload) {
        self.payload = payload
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    // Live High-Fidelity Card Preview
                    VerifiedImpactPosterCanvas(
                        payload: payload,
                        theme: selectedTheme,
                        aspect: selectedAspect
                    )
                    .scaleEffect(selectedAspect == .story9x16 ? 0.86 : 0.96)
                    .frame(height: selectedAspect == .story9x16 ? 464 : 412)
                    .shadow(color: FoodLoopColors.forest.opacity(0.18), radius: 18, y: 10)
                    .animation(FoodLoopSpring.snappy, value: selectedTheme)
                    .animation(FoodLoopSpring.snappy, value: selectedAspect)

                    // Style Controls: Theme + Aspect Ratio
                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(FL.t("ธีมการ์ด", "Card Theme"))
                                .font(.caption.weight(.bold))
                                .foregroundStyle(FoodLoopColors.inkSecondary)

                            HStack(spacing: 8) {
                                ForEach(ImpactCardTheme.allCases) { theme in
                                    let isSelected = selectedTheme == theme
                                    Button {
                                        FoodLoopHaptics.selectionTick()
                                        withAnimation(FoodLoopSpring.snappy) {
                                            selectedTheme = theme
                                        }
                                    } label: {
                                        HStack(spacing: 6) {
                                            Circle()
                                                .fill(theme.swatchColor)
                                                .frame(width: 14, height: 14)
                                                .overlay(Circle().stroke(FoodLoopColors.border, lineWidth: 1))
                                            Text(theme.localizedTitle)
                                                .font(.caption.weight(isSelected ? .bold : .medium))
                                                .lineLimit(1)
                                        }
                                        .foregroundStyle(isSelected ? FoodLoopColors.forest : FoodLoopColors.inkPrimary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 9)
                                        .background(isSelected ? FoodLoopColors.mint : FoodLoopColors.canvas)
                                        .clipShape(Capsule())
                                        .overlay(
                                            Capsule()
                                                .stroke(isSelected ? FoodLoopColors.forest : FoodLoopColors.border, lineWidth: isSelected ? 1.4 : 1)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            Text(FL.t("ขนาดภาพ", "Card Format"))
                                .font(.caption.weight(.bold))
                                .foregroundStyle(FoodLoopColors.inkSecondary)

                            HStack(spacing: 8) {
                                ForEach(ImpactCardAspect.allCases) { aspect in
                                    let isSelected = selectedAspect == aspect
                                    Button {
                                        FoodLoopHaptics.selectionTick()
                                        withAnimation(FoodLoopSpring.snappy) {
                                            selectedAspect = aspect
                                        }
                                    } label: {
                                        Text(aspect.localizedTitle)
                                            .font(.caption.weight(isSelected ? .bold : .medium))
                                            .foregroundStyle(isSelected ? .white : FoodLoopColors.inkPrimary)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 9)
                                            .background(isSelected ? FoodLoopColors.forest : FoodLoopColors.canvas)
                                            .clipShape(Capsule())
                                            .overlay(
                                                Capsule()
                                                    .stroke(isSelected ? FoodLoopColors.forest : FoodLoopColors.border, lineWidth: 1)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(16)
                    .foodLoopCard()

                    // Native ShareLink (3x Retina Image) + Copy Caption CTA
                    VStack(spacing: 10) {
                        if let uiImage = renderedImage {
                            let shareImg = Image(uiImage: uiImage)
                            let previewTitle = FL.t("การ์ดผลกระทบ FoodLoop · \(payload.totalUnits) ชุด", "FoodLoop Impact · \(payload.totalUnits) meals")
                            let caption = payload.shareCaptionText

                            ShareLink(
                                item: shareImg,
                                subject: Text(previewTitle),
                                message: Text(caption),
                                preview: SharePreview(previewTitle, image: shareImg)
                            ) {
                                HStack(spacing: 8) {
                                    Image(systemName: "square.and.arrow.up")
                                        .font(.body.weight(.semibold))
                                    Text(FL.t("แชร์หรือบันทึกรูปภาพความละเอียดสูง", "Share or Save High-Res Card"))
                                        .font(.headline)
                                }
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: FoodLoopLayout.buttonHeight)
                                .padding(.horizontal, 16)
                                .background(FoodLoopColors.forest)
                                .clipShape(RoundedRectangle(cornerRadius: FoodLoopLayout.controlCornerRadius, style: .continuous))
                            }
                        }

                        Button {
                            FoodLoopHaptics.selectionTick()
                            UIPasteboard.general.string = payload.shareCaptionText
                            withAnimation(FoodLoopSpring.snappy) {
                                copiedCaption = true
                            }
                            Task {
                                try? await Task.sleep(for: .seconds(1.8))
                                withAnimation(FoodLoopSpring.snappy) {
                                    copiedCaption = false
                                }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: copiedCaption ? "checkmark.circle.fill" : "doc.on.doc")
                                Text(
                                    copiedCaption
                                        ? FL.t("คัดลอกข้อความแชร์แล้ว ✓", "Share Caption Copied ✓")
                                        : FL.t("คัดลอกข้อความสำหรับโพสต์", "Copy Share Caption")
                                )
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(FoodLoopColors.forest)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(FoodLoopColors.forest.opacity(0.28), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
            .background(FoodLoopColors.canvas)
            .navigationTitle(FL.t("แชร์การ์ดผลกระทบ", "Share Impact Card"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(FL.t("ปิด", "Close")) { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .onAppear { refreshRenderedImage() }
            .onChange(of: selectedTheme) { _, _ in refreshRenderedImage() }
            .onChange(of: selectedAspect) { _, _ in refreshRenderedImage() }
        }
    }

    private func refreshRenderedImage() {
        renderedImage = ImpactCardImageRenderer.render(
            payload: payload,
            theme: selectedTheme,
            aspect: selectedAspect,
            scale: 3.0
        )
    }
}
