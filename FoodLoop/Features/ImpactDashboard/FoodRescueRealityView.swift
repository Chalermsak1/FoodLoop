import RealityKit
import SwiftUI
import UIKit

// MARK: - Evidence-Based Eco-Habitat Growth Tiers (Purely From Verified PICKED_UP Units)

/// Growth stage of the 3D Food-Rescue Eco-Habitat derived strictly from backend-verified
/// `PICKED_UP` surplus meal handovers (never unverified CO₂ or kg estimates).
public enum EcoHabitatGrowthTier: Int, CaseIterable, Identifiable, Hashable, Sendable {
    case sproutingSeed = 1
    case communityGrove = 2
    case thrivingCanopy = 3
    case bangkokSanctuary = 4

    public var id: Int { rawValue }

    public var minUnits: Int {
        switch self {
        case .sproutingSeed: return 0
        case .communityGrove: return 10
        case .thrivingCanopy: return 40
        case .bangkokSanctuary: return 200
        }
    }

    public var nextTier: EcoHabitatGrowthTier? {
        switch self {
        case .sproutingSeed: return .communityGrove
        case .communityGrove: return .thrivingCanopy
        case .thrivingCanopy: return .bangkokSanctuary
        case .bangkokSanctuary: return nil
        }
    }

    /// Representative meal count used when previewing a growth stage in the interactive story explorer.
    public var storyPreviewUnits: Int {
        switch self {
        case .sproutingSeed: return 4
        case .communityGrove: return 22
        case .thrivingCanopy: return 68
        case .bangkokSanctuary: return 320
        }
    }

    public var symbolName: String {
        switch self {
        case .sproutingSeed: return "leaf.fill"
        case .communityGrove: return "tree.fill"
        case .thrivingCanopy: return "sparkles"
        case .bangkokSanctuary: return "globe.asia.australia.fill"
        }
    }

    public static func tier(for totalUnits: Int) -> EcoHabitatGrowthTier {
        let clamped = max(0, totalUnits)
        if clamped >= 200 { return .bangkokSanctuary }
        if clamped >= 40 { return .thrivingCanopy }
        if clamped >= 10 { return .communityGrove }
        return .sproutingSeed
    }

    public struct MilestoneProgress: Equatable, Sendable {
        public let current: EcoHabitatGrowthTier
        public let next: EcoHabitatGrowthTier?
        public let progress: Double
        public let remainingToNext: Int
    }

    public static func milestoneProgress(for totalUnits: Int) -> MilestoneProgress {
        let safeUnits = max(0, totalUnits)
        let current = tier(for: safeUnits)
        guard let next = current.nextTier else {
            return MilestoneProgress(current: current, next: nil, progress: 1.0, remainingToNext: 0)
        }
        let span = max(1, next.minUnits - current.minUnits)
        let intoSpan = max(0, safeUnits - current.minUnits)
        let progress = min(1.0, max(0.0, Double(intoSpan) / Double(span)))
        let remaining = max(0, next.minUnits - safeUnits)
        return MilestoneProgress(current: current, next: next, progress: progress, remainingToNext: remaining)
    }

    @MainActor
    public var localizedTitle: String {
        switch self {
        case .sproutingSeed: return FL.t("ต้นกล้าแรกเริ่ม", "Sprouting Seed")
        case .communityGrove: return FL.t("สวนอาหารชุมชน", "Community Grove")
        case .thrivingCanopy: return FL.t("ป่าอาหารยั่งยืน", "Thriving Canopy")
        case .bangkokSanctuary: return FL.t("ระบบนิเวศกรุงเทพฯ 50 เขต", "Bangkok Eco-Sanctuary")
        }
    }

    @MainActor
    public var localizedShortLabel: String {
        switch self {
        case .sproutingSeed: return FL.t("ต้นกล้า", "Seed")
        case .communityGrove: return FL.t("สวนชุมชน", "Grove")
        case .thrivingCanopy: return FL.t("ป่าอาหาร", "Canopy")
        case .bangkokSanctuary: return FL.t("ระบบนิเวศ", "Sanctuary")
        }
    }

    @MainActor
    public var localizedStoryline: String {
        switch self {
        case .sproutingSeed:
            return FL.t(
                "ทุกมื้อแรกที่สแกน QR สำเร็จคือจุดเริ่มต้นของวงจรส่งต่ออาหารดีที่ลดการสูญเสียจริง",
                "Every first QR-verified handover plants a sprout in Bangkok's circular food-rescue loop."
            )
        case .communityGrove:
            return FL.t(
                "ครบ 10+ ชุดยืนยันจริง — พุ่มใบและวงโคจรอาหารฟรี–ราคาพิเศษเริ่มผลิบานทั่วละแวกชุมชน",
                "10+ verified meals rescued — botanical trees and Free/Deals vitality orbs begin thriving across neighborhoods."
            )
        case .thrivingCanopy:
            return FL.t(
                "ครบ 40+ ชุดยืนยันจริง — วงแหวนมรกตชั้นที่สองและยอดดอกสีทองเปิดออก สะท้อนพลังร้านค้าและผู้รับ",
                "40+ verified meals rescued — a second emerald orbital ring and sunlit golden blossoms unlock."
            )
        case .bangkokSanctuary:
            return FL.t(
                "ครบ 200+ ชุดยืนยันจริง — ระบบนิเวศส่งต่ออาหารส่วนเกินเติบโตเต็มพิกัด ครอบคลุมชุมชนทั่วกรุงเทพฯ",
                "200+ verified meals rescued — a radiant full biosphere celebrating verified surplus rescues citywide."
            )
        }
    }
}

public enum RealityHabitatFocusFilter: String, CaseIterable, Identifiable, Sendable {
    case all
    case free
    case deals

    public var id: String { rawValue }

    @MainActor
    public var localizedTitle: String {
        switch self {
        case .all: return FL.t("ทั้งหมด", "All")
        case .free: return FL.t("แจกฟรี", "Free")
        case .deals: return FL.t("ลดราคา", "Deals")
        }
    }
}

// MARK: - Interactive RealityKit 3D Growth Card (Embedded in ImpactDashboardView)

/// Interactive Apple `RealityKit` 3D growth visualization embedded in `ImpactDashboardView`.
/// - Scales trees, golden blossom buds, dual orbital FoodLoop rings, and Free/Deals vitality orbs
///   directly from verified `PICKED_UP` rescued meal counts.
/// - Supports drag-to-orbit, pinch-to-zoom, double-tap camera reset, `All / Free / Deals` 3D orb focus,
///   an honest non-destructive `+1 Rescue Bloom` live growth preview, and a full-screen 3D Story Explorer.
public struct FoodRescueRealityCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    let totalUnits: Int
    let freeUnits: Int
    let discountedUnits: Int
    var scopeTitle: String = ""
    var onOpenShareCard: (() -> Void)? = nil

    @State private var yawRadians: Float = 0.42
    @State private var pitchRadians: Float = 0.24
    @State private var dragStartYaw: Float = 0.42
    @State private var dragStartPitch: Float = 0.24
    @State private var isDragging: Bool = false
    @State private var zoomScale: Float = 1.0
    @State private var pinchStartZoom: Float = 1.0

    @State private var focusFilter: RealityHabitatFocusFilter = .all
    @State private var previewAddedFree: Int = 0
    @State private var previewAddedDeals: Int = 0
    @State private var bloomPulseNonce: Int = 0
    @State private var showFullScreenExplorer: Bool = false

    public init(
        totalUnits: Int,
        freeUnits: Int,
        discountedUnits: Int,
        scopeTitle: String = "",
        onOpenShareCard: (() -> Void)? = nil
    ) {
        self.totalUnits = totalUnits
        self.freeUnits = freeUnits
        self.discountedUnits = discountedUnits
        self.scopeTitle = scopeTitle
        self.onOpenShareCard = onOpenShareCard
    }

    private var previewBonusUnits: Int {
        previewAddedFree + previewAddedDeals
    }

    private var displayedTotal: Int {
        totalUnits + previewBonusUnits
    }

    private var displayedFree: Int {
        freeUnits + previewAddedFree
    }

    private var displayedDeals: Int {
        discountedUnits + previewAddedDeals
    }

    private var milestone: EcoHabitatGrowthTier.MilestoneProgress {
        EcoHabitatGrowthTier.milestoneProgress(for: displayedTotal)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Card Header with Growth Stage Badge
            HStack(alignment: .center, spacing: 8) {
                HStack(spacing: 7) {
                    Image(systemName: "cube.transparent.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FoodLoopColors.forest)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(FL.t("ระบบนิเวศ 3 มิติ (RealityKit)", "3D Growth Habitat (RealityKit)"))
                            .font(.headline)
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                        Text(
                            FL.t(
                                "ระดับ \(milestone.current.rawValue)/4 · \(milestone.current.localizedTitle)",
                                "Stage \(milestone.current.rawValue)/4 · \(milestone.current.localizedTitle)"
                            )
                        )
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(FoodLoopColors.forest)
                        .lineLimit(1)
                    }
                }
                Spacer(minLength: 4)

                Button {
                    FoodLoopHaptics.lightTap()
                    showFullScreenExplorer = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .flScaledFont(size: 10, weight: .bold)
                        Text(FL.t("ขยาย 3D", "Explore"))
                            .flScaledFont(size: 10.5, weight: .bold)
                    }
                    .foregroundStyle(FoodLoopColors.forest)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(FoodLoopColors.mint)
                    .clipShape(Capsule())
                }
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
                .accessibilityLabel(FL.t("เปิดมุมมอง 3 มิติเต็มหน้าจอ", "Open full-screen 3D growth explorer"))
            }

            // Interactive 3D Viewport
            ZStack {
                LinearGradient(
                    colors: [Color(hex: 0x09351C), Color(hex: 0x11532D), Color(hex: 0x1C7542)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                FoodRescueRealityViewport(
                    totalUnits: displayedTotal,
                    freeUnits: displayedFree,
                    discountedUnits: displayedDeals,
                    tier: milestone.current,
                    focusFilter: focusFilter,
                    yawRadians: yawRadians,
                    pitchRadians: pitchRadians,
                    zoomScale: zoomScale,
                    bloomPulseNonce: bloomPulseNonce,
                    reduceMotion: reduceMotion
                )
                .gesture(
                    DragGesture(minimumDistance: 2)
                        .onChanged { value in
                            if !isDragging {
                                isDragging = true
                                dragStartYaw = yawRadians
                                dragStartPitch = pitchRadians
                            }
                            yawRadians = dragStartYaw + Float(value.translation.width) * 0.012
                            let rawPitch = dragStartPitch + Float(value.translation.height) * 0.008
                            pitchRadians = min(0.85, max(-0.65, rawPitch))
                        }
                        .onEnded { _ in
                            isDragging = false
                        }
                )
                .simultaneousGesture(
                    MagnificationGesture()
                        .onChanged { value in
                            let candidate = pinchStartZoom * Float(value)
                            zoomScale = min(1.38, max(0.80, candidate))
                        }
                        .onEnded { _ in
                            pinchStartZoom = zoomScale
                        }
                )
                .onTapGesture(count: 2) {
                    FoodLoopHaptics.selectionTick()
                    withAnimation(FoodLoopSpring.snappy) {
                        yawRadians = 0.42
                        pitchRadians = 0.24
                        zoomScale = 1.0
                        pinchStartZoom = 1.0
                    }
                }

                // Top-left live stage & verified/preview status pill
                VStack {
                    HStack {
                        HStack(spacing: 5) {
                            Image(systemName: milestone.current.symbolName)
                                .flScaledFont(size: 10, weight: .bold)
                                .foregroundStyle(Color(hex: 0x8CF7AE))
                            if previewBonusUnits > 0 {
                                Text(FL.t("จำลอง +\(previewBonusUnits) · รวม \(displayedTotal) ชุด", "Preview +\(previewBonusUnits) · \(displayedTotal) meals"))
                                    .flScaledFont(size: 10, weight: .bold, monospacedDigit: true)
                            } else {
                                Text(FL.t("ยืนยัน QR จริง · \(totalUnits) ชุด", "QR-Verified · \(totalUnits) meals"))
                                    .flScaledFont(size: 10, weight: .bold, monospacedDigit: true)
                            }
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.black.opacity(0.34))
                        .clipShape(Capsule())

                        Spacer()

                        if previewBonusUnits > 0 {
                            Button {
                                FoodLoopHaptics.selectionTick()
                                withAnimation(FoodLoopSpring.snappy) {
                                    previewAddedFree = 0
                                    previewAddedDeals = 0
                                }
                            } label: {
                                Label(FL.t("รีเซ็ต", "Reset"), systemImage: "arrow.counterclockwise")
                                    .flScaledFont(size: 10, weight: .bold)
                                    .foregroundStyle(Color(hex: 0xFFF3D1))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .background(Color.black.opacity(0.42))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Spacer()

                    // Bottom Interactive Orb Focus Filter + Gesture Hint
                    HStack(spacing: 6) {
                        HStack(spacing: 3) {
                            ForEach(RealityHabitatFocusFilter.allCases) { option in
                                let isSelected = focusFilter == option
                                Button {
                                    FoodLoopHaptics.selectionTick()
                                    withAnimation(FoodLoopSpring.snappy) {
                                        focusFilter = option
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        if option == .free {
                                            Circle().fill(Color(hex: 0x7CFF9E)).frame(width: 6, height: 6)
                                        } else if option == .deals {
                                            Circle().fill(Color(hex: 0xFFD97D)).frame(width: 6, height: 6)
                                        }
                                        Text(option.localizedTitle)
                                            .flScaledFont(size: 10, weight: .bold)
                                    }
                                    .foregroundStyle(isSelected ? FoodLoopColors.forest : .white.opacity(0.9))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4.5)
                                    .background(isSelected ? Color.white : Color.clear)
                                    .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(2.5)
                        .background(Color.black.opacity(0.36))
                        .clipShape(Capsule())

                        Spacer(minLength: 4)

                        HStack(spacing: 4) {
                            Image(systemName: "hand.draw.fill")
                                .flScaledFont(size: 9.5, weight: .bold)
                            Text(FL.t("หมุน · ซูม", "Orbit · Zoom"))
                                .flScaledFont(size: 10, weight: .semibold)
                        }
                        .foregroundStyle(Color(hex: 0xE6FDEE))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Color.black.opacity(0.34))
                        .clipShape(Capsule())
                        .allowsHitTesting(false)
                    }
                }
                .padding(11)
            }
            .frame(height: 236)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(FoodLoopColors.forest.opacity(0.18), lineWidth: 1)
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                FL.t(
                    "แบบจำลองการเติบโต 3 มิติ RealityKit ระดับ \(milestone.current.localizedTitle) จากยอดรับมอบอาหารสำเร็จ \(totalUnits) ชุด แจกฟรี \(freeUnits) ชุด ราคาพิเศษ \(discountedUnits) ชุด",
                    "Interactive 3D RealityKit growth habitat at \(milestone.current.localizedTitle) stage for \(totalUnits) verified rescued meals: \(freeUnits) free and \(discountedUnits) discounted."
                )
            )
            .accessibilityHint(FL.t("ลากเพื่อหมุน บีบนิ้วเพื่อซูม หรือแตะสองครั้งเพื่อรีเซ็ตมุมกล้อง", "Drag to orbit, pinch to zoom, or double tap to reset camera"))

            // Growth Milestone Progress Bar + Interactive "+1 Rescue Bloom" & "Share Card" Actions
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    if let next = milestone.next {
                        Text(
                            FL.t(
                                "อีก \(milestone.remainingToNext) ชุด สู่อัปเกรด \"\(next.localizedTitle)\"",
                                "\(milestone.remainingToNext) more meal(s) to reach \(next.localizedTitle)"
                            )
                        )
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    } else {
                        Label(
                            FL.t("เติบโตถึงระดับสูงสุดแล้ว · กรุงเทพฯ 50 เขต", "Maximum Eco-Sanctuary tier unlocked!"),
                            systemImage: "checkmark.seal.fill"
                        )
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(FoodLoopColors.forest)
                    }
                    Spacer()
                    Text("\(Int((milestone.progress * 100).rounded()))%")
                        .font(.caption2.weight(.heavy).monospacedDigit())
                        .foregroundStyle(FoodLoopColors.forest)
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(FoodLoopColors.mint)
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [FoodLoopColors.leaf, FoodLoopColors.forest],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(12, geo.size.width * milestone.progress))
                            .animation(FoodLoopSpring.gentle, value: milestone.progress)
                    }
                }
                .frame(height: 6)

                HStack(spacing: 8) {
                    Button {
                        triggerGrowthBloomPreview()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "sparkles")
                                .flScaledFont(size: 11, weight: .bold)
                            Text(FL.t("จำลองเติบโต +1 ชุด", "Preview +1 Bloom"))
                                .font(.caption.weight(.bold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        .foregroundStyle(FoodLoopColors.forest)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9.5)
                        .background(FoodLoopColors.mint)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))

                    if let onOpenShareCard {
                        Button {
                            FoodLoopHaptics.mediumTap()
                            onOpenShareCard()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "square.and.arrow.up")
                                    .flScaledFont(size: 11, weight: .bold)
                                Text(FL.t("แชร์การ์ดผลกระทบ", "Share Impact Card"))
                                    .font(.caption.weight(.bold))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9.5)
                            .background(FoodLoopColors.forest)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))
                    }
                }
            }
        }
        .padding(16)
        .foodLoopCard()
        .sheet(isPresented: $showFullScreenExplorer) {
            FoodRescueHabitatFullScreenSheet(
                verifiedTotalUnits: totalUnits,
                verifiedFreeUnits: freeUnits,
                verifiedDiscountedUnits: discountedUnits,
                scopeTitle: scopeTitle,
                onOpenShareCard: {
                    showFullScreenExplorer = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        onOpenShareCard?()
                    }
                }
            )
        }
        .onAppear {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--preview-impact-3d-fullscreen") && !showFullScreenExplorer {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                    showFullScreenExplorer = true
                }
            }
            #endif
        }
        .task(id: scenePhase) {
            guard FoodLoopMotionBudget.shouldAnimate(scenePhase: scenePhase, reduceMotion: reduceMotion) else { return }
            while !Task.isCancelled {
                let stepMs = Int(FoodLoopMotionBudget.frameInterval(standardFPS: 30, lowPowerFPS: 15) * 1000)
                try? await Task.sleep(for: .milliseconds(stepMs))
                if !isDragging {
                    yawRadians += 0.010
                }
            }
        }
    }

    private func triggerGrowthBloomPreview() {
        FoodLoopHaptics.successBurst()
        withAnimation(FoodLoopSpring.bouncy) {
            if previewBonusUnits % 2 == 0 {
                previewAddedFree += 1
            } else {
                previewAddedDeals += 1
            }
            bloomPulseNonce += 1
        }
    }
}

// MARK: - Full-Screen Interactive 3D Growth Storytelling Explorer Sheet

public struct FoodRescueHabitatFullScreenSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    let verifiedTotalUnits: Int
    let verifiedFreeUnits: Int
    let verifiedDiscountedUnits: Int
    let scopeTitle: String
    let onOpenShareCard: () -> Void

    @State private var selectedPreviewTier: EcoHabitatGrowthTier? = nil
    @State private var focusFilter: RealityHabitatFocusFilter = .all
    @State private var yawRadians: Float = 0.48
    @State private var pitchRadians: Float = 0.22
    @State private var dragStartYaw: Float = 0.48
    @State private var dragStartPitch: Float = 0.22
    @State private var isDragging: Bool = false
    @State private var zoomScale: Float = 1.05
    @State private var pinchStartZoom: Float = 1.05
    @State private var bloomPulseNonce: Int = 0

    private var activeUnits: Int {
        selectedPreviewTier?.storyPreviewUnits ?? verifiedTotalUnits
    }

    private var activeFree: Int {
        guard let tier = selectedPreviewTier else { return verifiedFreeUnits }
        let ratio = verifiedTotalUnits > 0 ? Double(verifiedFreeUnits) / Double(verifiedTotalUnits) : 0.45
        return max(1, Int((Double(tier.storyPreviewUnits) * ratio).rounded()))
    }

    private var activeDeals: Int {
        max(0, activeUnits - activeFree)
    }

    private var activeTier: EcoHabitatGrowthTier {
        selectedPreviewTier ?? EcoHabitatGrowthTier.tier(for: verifiedTotalUnits)
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Expansive 3D RealityKit Stage
                    ZStack {
                        LinearGradient(
                            colors: [Color(hex: 0x072B17), Color(hex: 0x0F4B28), Color(hex: 0x1D7743)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )

                        FoodRescueRealityViewport(
                            totalUnits: activeUnits,
                            freeUnits: activeFree,
                            discountedUnits: activeDeals,
                            tier: activeTier,
                            focusFilter: focusFilter,
                            yawRadians: yawRadians,
                            pitchRadians: pitchRadians,
                            zoomScale: zoomScale,
                            bloomPulseNonce: bloomPulseNonce,
                            reduceMotion: reduceMotion
                        )
                        .gesture(
                            DragGesture(minimumDistance: 2)
                                .onChanged { value in
                                    if !isDragging {
                                        isDragging = true
                                        dragStartYaw = yawRadians
                                        dragStartPitch = pitchRadians
                                    }
                                    yawRadians = dragStartYaw + Float(value.translation.width) * 0.012
                                    pitchRadians = min(0.88, max(-0.68, dragStartPitch + Float(value.translation.height) * 0.008))
                                }
                                .onEnded { _ in isDragging = false }
                        )
                        .simultaneousGesture(
                            MagnificationGesture()
                                .onChanged { val in
                                    zoomScale = min(1.45, max(0.75, pinchStartZoom * Float(val)))
                                }
                                .onEnded { _ in pinchStartZoom = zoomScale }
                        )

                        VStack {
                            HStack {
                                Label(
                                    selectedPreviewTier == nil
                                        ? FL.t("ยอดยืนยัน QR จริง · \(verifiedTotalUnits) ชุด", "Live Verified · \(verifiedTotalUnits) meals")
                                        : FL.t("โหมดสำรวจระดับ · \(activeTier.localizedShortLabel)", "Stage Story · \(activeTier.localizedShortLabel)"),
                                    systemImage: activeTier.symbolName
                                )
                                .flScaledFont(size: 11, weight: .bold)
                                .foregroundStyle(.white)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .background(Color.black.opacity(0.38))
                                .clipShape(Capsule())

                                Spacer()

                                if selectedPreviewTier != nil {
                                    Button {
                                        FoodLoopHaptics.selectionTick()
                                        withAnimation(FoodLoopSpring.snappy) {
                                            selectedPreviewTier = nil
                                            bloomPulseNonce += 1
                                        }
                                    } label: {
                                        Text(FL.t("กลับสู่ยอดจริง", "Back to Live"))
                                            .flScaledFont(size: 10.5, weight: .bold)
                                            .foregroundStyle(Color(hex: 0xFFF2C6))
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(Color.black.opacity(0.42))
                                            .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            Spacer()

                            HStack {
                                HStack(spacing: 4) {
                                    ForEach(RealityHabitatFocusFilter.allCases) { option in
                                        let selected = focusFilter == option
                                        Button {
                                            FoodLoopHaptics.selectionTick()
                                            withAnimation(FoodLoopSpring.snappy) {
                                                focusFilter = option
                                            }
                                        } label: {
                                            Text(option.localizedTitle)
                                                .flScaledFont(size: 10.5, weight: .bold)
                                                .foregroundStyle(selected ? FoodLoopColors.forest : .white)
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 5)
                                                .background(selected ? Color.white : Color.clear)
                                                .clipShape(Capsule())
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(3)
                                .background(Color.black.opacity(0.38))
                                .clipShape(Capsule())

                                Spacer()

                                Button {
                                    FoodLoopHaptics.selectionTick()
                                    withAnimation(FoodLoopSpring.snappy) {
                                        yawRadians = 0.48
                                        pitchRadians = 0.22
                                        zoomScale = 1.05
                                        pinchStartZoom = 1.05
                                    }
                                } label: {
                                    Image(systemName: "scope")
                                        .font(.caption.bold())
                                        .foregroundStyle(.white)
                                        .frame(width: 30, height: 30)
                                        .background(Color.black.opacity(0.38))
                                        .clipShape(Circle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(FL.t("รีเซ็ตมุมกล้อง 3 มิติ", "Reset 3D camera"))
                            }
                        }
                        .padding(14)
                    }
                    .frame(height: 320)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .shadow(color: FoodLoopColors.forest.opacity(0.24), radius: 16, y: 8)

                    // 4-Stage Interactive Growth Story Scrubber
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text(FL.t("เส้นทางการเติบโตของระบบนิเวศ", "Eco-Habitat Growth Journey"))
                                .font(.subheadline.bold())
                                .foregroundStyle(FoodLoopColors.inkPrimary)
                            Spacer()
                            Text(FL.t("แตะเพื่อดูแต่ละระดับ", "Tap any stage"))
                                .font(.caption2)
                                .foregroundStyle(FoodLoopColors.inkSecondary)
                        }

                        HStack(spacing: 6) {
                            ForEach(EcoHabitatGrowthTier.allCases) { tier in
                                let isCurrent = activeTier == tier
                                let isUnlocked = verifiedTotalUnits >= tier.minUnits
                                Button {
                                    FoodLoopHaptics.selectionTick()
                                    withAnimation(FoodLoopSpring.bouncy) {
                                        selectedPreviewTier = tier
                                        bloomPulseNonce += 1
                                    }
                                } label: {
                                    VStack(spacing: 4) {
                                        Image(systemName: tier.symbolName)
                                            .font(.caption.bold())
                                        Text(tier.localizedShortLabel)
                                            .flScaledFont(size: 10.5, weight: .bold)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.8)
                                        Text("\(tier.minUnits)+")
                                            .flScaledFont(size: 9.5, weight: .semibold, monospacedDigit: true)
                                            .opacity(0.82)
                                    }
                                    .foregroundStyle(isCurrent ? .white : (isUnlocked ? FoodLoopColors.forest : FoodLoopColors.inkSecondary))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(isCurrent ? FoodLoopColors.forest : (isUnlocked ? FoodLoopColors.mint : FoodLoopColors.canvas))
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .stroke(isCurrent ? FoodLoopColors.forest : FoodLoopColors.border, lineWidth: 1)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Image(systemName: activeTier.symbolName)
                                    .foregroundStyle(FoodLoopColors.forest)
                                Text(activeTier.localizedTitle)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(FoodLoopColors.forest)
                            }
                            Text(activeTier.localizedStoryline)
                                .font(.caption)
                                .foregroundStyle(FoodLoopColors.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(FoodLoopColors.mint.opacity(0.45))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .padding(16)
                    .foodLoopCard()

                    // Direct CTA to Share Verified Impact Card
                    FoodLoopPrimaryButton(
                        FL.t("สร้าง & แชร์การ์ดผลกระทบยืนยันจริง", "Create & Share Verified Impact Card"),
                        icon: "square.and.arrow.up",
                        tone: FoodLoopColors.forest
                    ) {
                        FoodLoopHaptics.mediumTap()
                        onOpenShareCard()
                    }
                }
                .padding(16)
            }
            .background(FoodLoopColors.canvas)
            .navigationTitle(FL.t("สำรวจระบบนิเวศ 3 มิติ", "3D Growth Explorer"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(FL.t("ปิด", "Close")) { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .task(id: scenePhase) {
                guard FoodLoopMotionBudget.shouldAnimate(scenePhase: scenePhase, reduceMotion: reduceMotion) else { return }
                while !Task.isCancelled {
                    let stepMs = Int(FoodLoopMotionBudget.frameInterval(standardFPS: 30, lowPowerFPS: 15) * 1000)
                    try? await Task.sleep(for: .milliseconds(stepMs))
                    if !isDragging {
                        yawRadians += 0.009
                    }
                }
            }
        }
    }
}

// MARK: - Unified RealityKit Viewport Wrapper (iOS 18+ RealityView & iOS 17 ARView)

private struct FoodRescueRealityViewport: View {
    let totalUnits: Int
    let freeUnits: Int
    let discountedUnits: Int
    let tier: EcoHabitatGrowthTier
    let focusFilter: RealityHabitatFocusFilter
    let yawRadians: Float
    let pitchRadians: Float
    let zoomScale: Float
    let bloomPulseNonce: Int
    let reduceMotion: Bool

    var body: some View {
        if #available(iOS 18.0, *) {
            FoodRescueRealitySceneView18(
                totalUnits: totalUnits,
                freeUnits: freeUnits,
                discountedUnits: discountedUnits,
                tier: tier,
                focusFilter: focusFilter,
                yawRadians: yawRadians,
                pitchRadians: pitchRadians,
                zoomScale: zoomScale,
                bloomPulseNonce: bloomPulseNonce,
                reduceMotion: reduceMotion
            )
        } else {
            FoodRescueRealityARView17(
                totalUnits: totalUnits,
                freeUnits: freeUnits,
                discountedUnits: discountedUnits,
                tier: tier,
                focusFilter: focusFilter,
                yawRadians: yawRadians,
                pitchRadians: pitchRadians,
                zoomScale: zoomScale
            )
        }
    }
}

// MARK: - Procedural 3D Entity Builder (Tiered Botanical Trees, Dual Rings & Vitality Orbs)

@MainActor
private enum SharedHabitatMeshLibrary {
    static let trunkSeed: MeshResource = .generateBox(size: SIMD3<Float>(0.014, 0.028, 0.014), cornerRadius: 0.005)
    static let trunkShort: MeshResource = .generateBox(size: SIMD3<Float>(0.014, 0.034, 0.014), cornerRadius: 0.005)
    static let trunkTall: MeshResource = .generateBox(size: SIMD3<Float>(0.014, 0.044, 0.014), cornerRadius: 0.005)

    static let crownSeed: MeshResource = .generateSphere(radius: 0.028)
    static let crownSmall: MeshResource = .generateSphere(radius: 0.036)
    static let crownLarge: MeshResource = .generateSphere(radius: 0.046)
    static let sidePuffLarge: MeshResource = .generateSphere(radius: 0.046 * 0.62)
    static let sidePuffSmall: MeshResource = .generateSphere(radius: 0.036 * 0.62)
    static let blossom: MeshResource = .generateSphere(radius: 0.013)

    static let goldRingSegment: MeshResource = .generateBox(size: SIMD3<Float>(0.055, 0.011, 0.014), cornerRadius: 0.004)
    static let emeraldRingSegment: MeshResource = .generateBox(size: SIMD3<Float>(0.044, 0.007, 0.009), cornerRadius: 0.003)
    static let freeOrb: MeshResource = .generateSphere(radius: 0.026)
    static let dealOrb: MeshResource = .generateSphere(radius: 0.023)

    static let coreGlobeByTier: [EcoHabitatGrowthTier: MeshResource] = [
        .sproutingSeed: .generateSphere(radius: 0.215),
        .communityGrove: .generateSphere(radius: 0.23),
        .thrivingCanopy: .generateSphere(radius: 0.242),
        .bangkokSanctuary: .generateSphere(radius: 0.252)
    ]
}

@MainActor
private enum FoodRescueSceneBuilder {
    struct SceneDescriptor: Equatable {
        let totalUnits: Int
        let freeUnits: Int
        let discountedUnits: Int
        let tier: EcoHabitatGrowthTier
    }

    static func buildHabitatRoot(descriptor: SceneDescriptor) -> Entity {
        FoodLoopPerfMonitor.measure("RealitySceneBuild") {
            buildHabitatRootImpl(descriptor: descriptor)
        }
    }

    private static func buildHabitatRootImpl(descriptor: SceneDescriptor) -> Entity {
        let root = Entity()
        root.name = "foodloop_habitat_root"

        let totalUnits = descriptor.totalUnits
        let freeUnits = descriptor.freeUnits
        let tier = descriptor.tier

        // 1. Satin Botanical Emerald Core Sphere (reuses cached MeshResource per tier)
        let coreRadius: Float = {
            switch tier {
            case .sproutingSeed: return 0.215
            case .communityGrove: return 0.23
            case .thrivingCanopy: return 0.242
            case .bangkokSanctuary: return 0.252
            }
        }()
        var coreMat = PhysicallyBasedMaterial()
        coreMat.baseColor = .init(tint: UIColor(red: 0.08, green: 0.46, blue: 0.24, alpha: 1.0))
        coreMat.roughness = .init(floatLiteral: 0.34)
        coreMat.metallic = .init(floatLiteral: 0.08)
        let coreMesh = SharedHabitatMeshLibrary.coreGlobeByTier[tier] ?? .generateSphere(radius: coreRadius)
        let coreEntity = ModelEntity(mesh: coreMesh, materials: [coreMat])
        coreEntity.name = "core_globe"
        root.addChild(coreEntity)

        // 2. Sculptural Botanical Trees (Warm Bark Trunks + Layered Emerald/Mint Canopy + Golden Blossoms)
        let canopyGroup = Entity()
        canopyGroup.name = "canopy_cluster"

        var barkMat = PhysicallyBasedMaterial()
        barkMat.baseColor = .init(tint: UIColor(red: 0.45, green: 0.30, blue: 0.16, alpha: 1.0))
        barkMat.roughness = .init(floatLiteral: 0.65)

        var leafMatPrimary = PhysicallyBasedMaterial()
        leafMatPrimary.baseColor = .init(tint: UIColor(red: 0.30, green: 0.84, blue: 0.47, alpha: 1.0))
        leafMatPrimary.roughness = .init(floatLiteral: 0.38)
        leafMatPrimary.metallic = .init(floatLiteral: 0.05)

        var leafMatMint = PhysicallyBasedMaterial()
        leafMatMint.baseColor = .init(tint: UIColor(red: 0.54, green: 0.96, blue: 0.68, alpha: 1.0))
        leafMatMint.roughness = .init(floatLiteral: 0.32)

        var blossomMat = PhysicallyBasedMaterial()
        blossomMat.baseColor = .init(tint: UIColor(red: 1.0, green: 0.87, blue: 0.46, alpha: 1.0))
        blossomMat.emissiveColor = .init(color: UIColor(red: 0.95, green: 0.72, blue: 0.22, alpha: 1.0))
        blossomMat.emissiveIntensity = 0.55
        blossomMat.roughness = .init(floatLiteral: 0.22)

        let treeCount: Int = {
            switch tier {
            case .sproutingSeed: return 4
            case .communityGrove: return 8
            case .thrivingCanopy: return 13
            case .bangkokSanctuary: return 18
            }
        }()

        for idx in 0..<treeCount {
            let goldenAngle = Float(idx) * 2.39996
            let y = 1.0 - (Float(idx) / Float(max(1, treeCount - 1))) * 1.50
            let radiusAtY = sqrt(max(0.03, 1.0 - y * y))
            let dir = simd_normalize(SIMD3<Float>(cos(goldenAngle) * radiusAtY, y * 0.78, sin(goldenAngle) * radiusAtY))

            let treePivot = Entity()
            treePivot.position = dir * (coreRadius - 0.008)
            treePivot.orientation = quaternionAligningUp(to: dir)

            // Shared trunk MeshResource (zero per-tree GPU mesh reallocation)
            let isSeed = (tier == .sproutingSeed)
            let isTall = (idx % 2 == 0)
            let trunkHeight: Float = isSeed ? 0.028 : (isTall ? 0.044 : 0.034)
            let trunkMesh = isSeed ? SharedHabitatMeshLibrary.trunkSeed : (isTall ? SharedHabitatMeshLibrary.trunkTall : SharedHabitatMeshLibrary.trunkShort)
            let trunk = ModelEntity(mesh: trunkMesh, materials: [barkMat])
            trunk.position = SIMD3<Float>(0, trunkHeight * 0.5, 0)
            treePivot.addChild(trunk)

            // Shared botanical crown MeshResource
            let crownRadius: Float = isSeed ? 0.028 : (isTall ? 0.046 : 0.036)
            let crownMesh = isSeed ? SharedHabitatMeshLibrary.crownSeed : (isTall ? SharedHabitatMeshLibrary.crownLarge : SharedHabitatMeshLibrary.crownSmall)
            let crown = ModelEntity(
                mesh: crownMesh,
                materials: [idx % 3 == 0 ? leafMatMint : leafMatPrimary]
            )
            crown.position = SIMD3<Float>(0, trunkHeight + crownRadius * 0.65, 0)
            treePivot.addChild(crown)

            // Secondary side leaf puff for Tier 2+ lushness
            if tier.rawValue >= EcoHabitatGrowthTier.communityGrove.rawValue && isTall {
                let sidePuff = ModelEntity(mesh: SharedHabitatMeshLibrary.sidePuffLarge, materials: [leafMatMint])
                sidePuff.position = SIMD3<Float>(crownRadius * 0.55, trunkHeight + crownRadius * 0.35, 0.008)
                treePivot.addChild(sidePuff)
            }

            // Radiant golden blossom bud on top of select trees at Tier 3+
            if tier.rawValue >= EcoHabitatGrowthTier.thrivingCanopy.rawValue && idx % 3 == 0 {
                let blossom = ModelEntity(mesh: SharedHabitatMeshLibrary.blossom, materials: [blossomMat])
                blossom.position = SIMD3<Float>(0, trunkHeight + crownRadius * 1.55, 0)
                treePivot.addChild(blossom)
            }

            canopyGroup.addChild(treePivot)
        }
        root.addChild(canopyGroup)

        // 3. Primary Sunlit Golden Orbital FoodLoop Ring (reuses single shared segment mesh)
        let ringPivot = Entity()
        ringPivot.name = "primary_gold_ring"
        ringPivot.orientation = simd_quatf(angle: 0.38, axis: SIMD3<Float>(1, 0, 0.3))

        var goldMat = PhysicallyBasedMaterial()
        goldMat.baseColor = .init(tint: UIColor(red: 0.99, green: 0.84, blue: 0.44, alpha: 1.0))
        goldMat.roughness = .init(floatLiteral: 0.24)
        goldMat.metallic = .init(floatLiteral: 0.68)

        let ringRadius: Float = 0.385
        let ringSegments = 28
        for i in 0..<ringSegments {
            let angle = (Float(i) / Float(ringSegments)) * Float.pi * 2
            let seg = ModelEntity(mesh: SharedHabitatMeshLibrary.goldRingSegment, materials: [goldMat])
            seg.position = SIMD3<Float>(cos(angle) * ringRadius, 0, sin(angle) * ringRadius)
            seg.orientation = simd_quatf(angle: -angle + Float.pi / 2, axis: SIMD3<Float>(0, 1, 0))
            ringPivot.addChild(seg)
        }
        root.addChild(ringPivot)

        // 3b. Secondary Luminous Emerald Halo Ring (Unlocks at Tier 3+ Thriving Canopy & Bangkok Sanctuary)
        if tier.rawValue >= EcoHabitatGrowthTier.thrivingCanopy.rawValue {
            let outerHalo = Entity()
            outerHalo.name = "emerald_outer_ring"
            outerHalo.orientation = simd_quatf(angle: -0.52, axis: SIMD3<Float>(0.8, 0.15, -0.55))

            var emeraldRingMat = PhysicallyBasedMaterial()
            emeraldRingMat.baseColor = .init(tint: UIColor(red: 0.56, green: 0.98, blue: 0.72, alpha: 1.0))
            emeraldRingMat.emissiveColor = .init(color: UIColor(red: 0.28, green: 0.86, blue: 0.50, alpha: 1.0))
            emeraldRingMat.emissiveIntensity = tier == .bangkokSanctuary ? 0.55 : 0.35
            emeraldRingMat.roughness = .init(floatLiteral: 0.26)

            let outerR: Float = 0.455
            let segCount = 24
            for i in 0..<segCount {
                let angle = (Float(i) / Float(segCount)) * Float.pi * 2
                let seg = ModelEntity(mesh: SharedHabitatMeshLibrary.emeraldRingSegment, materials: [emeraldRingMat])
                seg.position = SIMD3<Float>(cos(angle) * outerR, 0, sin(angle) * outerR)
                seg.orientation = simd_quatf(angle: -angle + Float.pi / 2, axis: SIMD3<Float>(0, 1, 0))
                outerHalo.addChild(seg)
            }
            root.addChild(outerHalo)
        }

        // 4. Orbiting Rescued Meal Vitality Orbs grouped by Free vs Deals for live focus highlighting
        let freeOrbGroup = Entity()
        freeOrbGroup.name = "free_orb_group"
        let dealOrbGroup = Entity()
        dealOrbGroup.name = "deal_orb_group"

        var freeMat = PhysicallyBasedMaterial()
        freeMat.baseColor = .init(tint: UIColor(red: 0.49, green: 1.0, blue: 0.64, alpha: 1.0))
        freeMat.emissiveColor = .init(color: UIColor(red: 0.28, green: 0.85, blue: 0.48, alpha: 1.0))
        freeMat.emissiveIntensity = 0.70
        freeMat.roughness = .init(floatLiteral: 0.18)

        var dealMat = PhysicallyBasedMaterial()
        dealMat.baseColor = .init(tint: UIColor(red: 1.0, green: 0.82, blue: 0.42, alpha: 1.0))
        dealMat.emissiveColor = .init(color: UIColor(red: 0.95, green: 0.65, blue: 0.18, alpha: 1.0))
        dealMat.emissiveIntensity = 0.70
        dealMat.roughness = .init(floatLiteral: 0.18)

        let orbTotal = max(5, min(18, 4 + tier.rawValue * 3 + min(4, totalUnits / 80)))
        let freeRatio = totalUnits > 0 ? Float(freeUnits) / Float(totalUnits) : 0.5
        let freeOrbs = max(1, min(orbTotal - 1, Int((Float(orbTotal) * freeRatio).rounded())))

        for idx in 0..<orbTotal {
            let angle = (Float(idx) / Float(orbTotal)) * Float.pi * 2
            let orbitR: Float = (idx % 2 == 0) ? 0.445 : 0.345
            let elevation: Float = sin(angle * 2.0) * 0.125
            let isFreeOrb = idx < freeOrbs
            let orb = ModelEntity(
                mesh: isFreeOrb ? SharedHabitatMeshLibrary.freeOrb : SharedHabitatMeshLibrary.dealOrb,
                materials: [isFreeOrb ? freeMat : dealMat]
            )
            orb.position = SIMD3<Float>(cos(angle) * orbitR, elevation, sin(angle) * orbitR)
            if isFreeOrb {
                freeOrbGroup.addChild(orb)
            } else {
                dealOrbGroup.addChild(orb)
            }
        }
        root.addChild(freeOrbGroup)
        root.addChild(dealOrbGroup)

        // 5. Studio Directional + Mint Rim Lighting
        let keyLight = DirectionalLight()
        keyLight.light.color = UIColor(red: 1.0, green: 0.97, blue: 0.90, alpha: 1.0)
        keyLight.light.intensity = 2300
        keyLight.look(at: .zero, from: SIMD3<Float>(1.2, 1.4, 1.6), relativeTo: nil)
        root.addChild(keyLight)

        let rimLight = PointLight()
        rimLight.light.color = UIColor(red: 0.62, green: 1.0, blue: 0.78, alpha: 1.0)
        rimLight.light.intensity = 950
        rimLight.position = SIMD3<Float>(-0.9, 0.5, 0.8)
        root.addChild(rimLight)

        return root
    }

    static func applyFocusFilter(_ filter: RealityHabitatFocusFilter, on habitat: Entity, animated: Bool) {
        let freeScale: Float
        let dealScale: Float
        switch filter {
        case .all:
            freeScale = 1.0
            dealScale = 1.0
        case .free:
            freeScale = 1.22
            dealScale = 0.45
        case .deals:
            freeScale = 0.45
            dealScale = 1.22
        }

        if let freeGroup = habitat.findEntity(named: "free_orb_group") {
            let target = Transform(scale: SIMD3<Float>(repeating: freeScale))
            if animated {
                freeGroup.move(to: target, relativeTo: habitat, duration: 0.30, timingFunction: .easeInOut)
            } else {
                freeGroup.transform = target
            }
        }
        if let dealGroup = habitat.findEntity(named: "deal_orb_group") {
            let target = Transform(scale: SIMD3<Float>(repeating: dealScale))
            if animated {
                dealGroup.move(to: target, relativeTo: habitat, duration: 0.30, timingFunction: .easeInOut)
            } else {
                dealGroup.transform = target
            }
        }
    }

    static func orientation(yaw: Float, pitch: Float) -> simd_quatf {
        simd_quatf(angle: pitch, axis: SIMD3<Float>(1, 0, 0))
            * simd_quatf(angle: yaw, axis: SIMD3<Float>(0, 1, 0))
    }

    private static func quaternionAligningUp(to target: SIMD3<Float>) -> simd_quatf {
        let up = SIMD3<Float>(0, 1, 0)
        let dotVal = simd_dot(up, target)
        if dotVal > 0.999 { return simd_quatf(angle: 0, axis: up) }
        if dotVal < -0.999 { return simd_quatf(angle: .pi, axis: SIMD3<Float>(1, 0, 0)) }
        let axis = simd_normalize(simd_cross(up, target))
        let angle = acos(max(-1, min(1, dotVal)))
        return simd_quatf(angle: angle, axis: axis)
    }
}

// MARK: - iOS 18+ Native SwiftUI RealityView with Live Growth & Bloom Animation

@available(iOS 18.0, *)
private struct FoodRescueRealitySceneView18: View {
    private final class SceneTracker {
        var lastBuiltDescriptor: FoodRescueSceneBuilder.SceneDescriptor?
        var lastFocusFilter: RealityHabitatFocusFilter = .all
        var lastBloomNonce: Int = 0
    }

    let totalUnits: Int
    let freeUnits: Int
    let discountedUnits: Int
    let tier: EcoHabitatGrowthTier
    let focusFilter: RealityHabitatFocusFilter
    let yawRadians: Float
    let pitchRadians: Float
    let zoomScale: Float
    let bloomPulseNonce: Int
    let reduceMotion: Bool

    @State private var tracker = SceneTracker()

    private var descriptor: FoodRescueSceneBuilder.SceneDescriptor {
        FoodRescueSceneBuilder.SceneDescriptor(
            totalUnits: totalUnits,
            freeUnits: freeUnits,
            discountedUnits: discountedUnits,
            tier: tier
        )
    }

    var body: some View {
        RealityView { content in
            let habitat = FoodRescueSceneBuilder.buildHabitatRoot(descriptor: descriptor)
            habitat.position = SIMD3<Float>(0, 0.015, 0)
            habitat.orientation = FoodRescueSceneBuilder.orientation(yaw: yawRadians, pitch: pitchRadians)
            FoodRescueSceneBuilder.applyFocusFilter(focusFilter, on: habitat, animated: false)
            content.add(habitat)

            let camera = PerspectiveCamera()
            camera.name = "foodloop_camera"
            camera.camera.fieldOfViewInDegrees = 42
            camera.look(at: SIMD3<Float>(0, 0.0, 0), from: SIMD3<Float>(0, 0.16, 1.28 / max(0.75, zoomScale)), relativeTo: nil)
            content.add(camera)

            tracker.lastBuiltDescriptor = descriptor
            tracker.lastFocusFilter = focusFilter
            tracker.lastBloomNonce = bloomPulseNonce
        } update: { content in
            let currentDesc = descriptor
            var habitat = content.entities.first(where: { $0.name == "foodloop_habitat_root" })

            // Rebuild 3D geometry smoothly whenever meal count or growth stage changes
            if tracker.lastBuiltDescriptor != currentDesc {
                if let old = habitat {
                    content.remove(old)
                }
                let fresh = FoodRescueSceneBuilder.buildHabitatRoot(descriptor: currentDesc)
                fresh.position = SIMD3<Float>(0, 0.015, 0)
                fresh.orientation = FoodRescueSceneBuilder.orientation(yaw: yawRadians, pitch: pitchRadians)
                if !reduceMotion {
                    fresh.scale = SIMD3<Float>(repeating: 0.86)
                    let fullTransform = Transform(
                        scale: SIMD3<Float>(repeating: 1.0),
                        rotation: fresh.orientation,
                        translation: fresh.position
                    )
                    fresh.move(to: fullTransform, relativeTo: nil, duration: 0.42, timingFunction: .easeOut)
                }
                FoodRescueSceneBuilder.applyFocusFilter(focusFilter, on: fresh, animated: false)
                content.add(fresh)
                habitat = fresh
                tracker.lastBuiltDescriptor = currentDesc
                tracker.lastFocusFilter = focusFilter
                tracker.lastBloomNonce = bloomPulseNonce
            }

            if let habitat {
                habitat.orientation = FoodRescueSceneBuilder.orientation(yaw: yawRadians, pitch: pitchRadians)

                if tracker.lastFocusFilter != focusFilter {
                    FoodRescueSceneBuilder.applyFocusFilter(focusFilter, on: habitat, animated: !reduceMotion)
                    tracker.lastFocusFilter = focusFilter
                }

                if tracker.lastBloomNonce != bloomPulseNonce {
                    tracker.lastBloomNonce = bloomPulseNonce
                    if !reduceMotion, let canopy = habitat.findEntity(named: "canopy_cluster") {
                        canopy.scale = SIMD3<Float>(repeating: 1.12)
                        canopy.move(
                            to: Transform(scale: SIMD3<Float>(repeating: 1.0)),
                            relativeTo: habitat,
                            duration: 0.45,
                            timingFunction: .easeOut
                        )
                    }
                }
            }

            if let camera = content.entities.first(where: { $0.name == "foodloop_camera" }) {
                let zDist = 1.28 / max(0.75, zoomScale)
                camera.look(at: SIMD3<Float>(0, 0.0, 0), from: SIMD3<Float>(0, 0.16, zDist), relativeTo: nil)
            }
        }
    }
}

// MARK: - iOS 17 Non-AR RealityKit ARView Fallback

private struct FoodRescueRealityARView17: UIViewRepresentable {
    let totalUnits: Int
    let freeUnits: Int
    let discountedUnits: Int
    let tier: EcoHabitatGrowthTier
    let focusFilter: RealityHabitatFocusFilter
    let yawRadians: Float
    let pitchRadians: Float
    let zoomScale: Float

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> ARView {
        let arView = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        arView.environment.background = .color(.clear)
        arView.isOpaque = false
        arView.backgroundColor = .clear

        let desc = FoodRescueSceneBuilder.SceneDescriptor(
            totalUnits: totalUnits,
            freeUnits: freeUnits,
            discountedUnits: discountedUnits,
            tier: tier
        )
        let anchor = AnchorEntity(world: .zero)
        let habitat = FoodRescueSceneBuilder.buildHabitatRoot(descriptor: desc)
        habitat.position = SIMD3<Float>(0, 0.015, 0)
        FoodRescueSceneBuilder.applyFocusFilter(focusFilter, on: habitat, animated: false)
        anchor.addChild(habitat)

        let camera = PerspectiveCamera()
        camera.camera.fieldOfViewInDegrees = 42
        camera.look(at: SIMD3<Float>(0, 0.0, 0), from: SIMD3<Float>(0, 0.16, 1.28 / max(0.75, zoomScale)), relativeTo: nil)
        anchor.addChild(camera)

        arView.scene.addAnchor(anchor)
        context.coordinator.anchor = anchor
        context.coordinator.habitat = habitat
        context.coordinator.camera = camera
        context.coordinator.descriptor = desc
        return arView
    }

    func updateUIView(_ uiView: ARView, context: Context) {
        let desc = FoodRescueSceneBuilder.SceneDescriptor(
            totalUnits: totalUnits,
            freeUnits: freeUnits,
            discountedUnits: discountedUnits,
            tier: tier
        )
        if context.coordinator.descriptor != desc, let anchor = context.coordinator.anchor {
            context.coordinator.habitat?.removeFromParent()
            let fresh = FoodRescueSceneBuilder.buildHabitatRoot(descriptor: desc)
            fresh.position = SIMD3<Float>(0, 0.015, 0)
            anchor.addChild(fresh)
            context.coordinator.habitat = fresh
            context.coordinator.descriptor = desc
        }
        if let habitat = context.coordinator.habitat {
            habitat.orientation = FoodRescueSceneBuilder.orientation(yaw: yawRadians, pitch: pitchRadians)
            FoodRescueSceneBuilder.applyFocusFilter(focusFilter, on: habitat, animated: false)
        }
        if let camera = context.coordinator.camera {
            camera.look(at: SIMD3<Float>(0, 0.0, 0), from: SIMD3<Float>(0, 0.16, 1.28 / max(0.75, zoomScale)), relativeTo: nil)
        }
    }

    final class Coordinator {
        var anchor: AnchorEntity?
        var habitat: Entity?
        var camera: PerspectiveCamera?
        var descriptor: FoodRescueSceneBuilder.SceneDescriptor?
    }
}
