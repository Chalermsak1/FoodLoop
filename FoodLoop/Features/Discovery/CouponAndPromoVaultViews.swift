import SwiftUI

// MARK: - Scalloped Ticket-Stub Shape with Top & Bottom Circular Notches

public struct CouponTicketCardShape: Shape {
    public var cornerRadius: CGFloat = 14
    public var notchXRatio: CGFloat = 0.32
    public var notchRadius: CGFloat = 6.5
    public var fixedNotchX: CGFloat? = nil

    public init(
        cornerRadius: CGFloat = 14,
        notchXRatio: CGFloat = 0.32,
        notchRadius: CGFloat = 6.5,
        fixedNotchX: CGFloat? = nil
    ) {
        self.cornerRadius = cornerRadius
        self.notchXRatio = notchXRatio
        self.notchRadius = notchRadius
        self.fixedNotchX = fixedNotchX
    }

    public func path(in rect: CGRect) -> Path {
        let r = min(cornerRadius, min(rect.width, rect.height) * 0.25)
        let nx = fixedNotchX.map { rect.minX + min(max($0, r + notchRadius + 2), rect.width - r - notchRadius - 2) }
            ?? (rect.minX + rect.width * notchXRatio)
        let nr = notchRadius

        var p = Path()
        p.move(to: CGPoint(x: rect.minX + r, y: rect.minY))
        // Top edge to notch
        p.addLine(to: CGPoint(x: nx - nr, y: rect.minY))
        p.addArc(
            center: CGPoint(x: nx, y: rect.minY),
            radius: nr,
            startAngle: .degrees(180),
            endAngle: .degrees(0),
            clockwise: true
        )
        // Top-right corner
        p.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        p.addArc(
            center: CGPoint(x: rect.maxX - r, y: rect.minY + r),
            radius: r,
            startAngle: .degrees(-90),
            endAngle: .degrees(0),
            clockwise: false
        )
        // Right edge & bottom-right corner
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        p.addArc(
            center: CGPoint(x: rect.maxX - r, y: rect.maxY - r),
            radius: r,
            startAngle: .degrees(0),
            endAngle: .degrees(90),
            clockwise: false
        )
        // Bottom edge to notch
        p.addLine(to: CGPoint(x: nx + nr, y: rect.maxY))
        p.addArc(
            center: CGPoint(x: nx, y: rect.maxY),
            radius: nr,
            startAngle: .degrees(0),
            endAngle: .degrees(180),
            clockwise: true
        )
        // Bottom-left corner
        p.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        p.addArc(
            center: CGPoint(x: rect.minX + r, y: rect.maxY - r),
            radius: r,
            startAngle: .degrees(90),
            endAngle: .degrees(180),
            clockwise: false
        )
        // Left edge & top-left corner
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        p.addArc(
            center: CGPoint(x: rect.minX + r, y: rect.minY + r),
            radius: r,
            startAngle: .degrees(180),
            endAngle: .degrees(270),
            clockwise: false
        )
        p.closeSubpath()
        return p
    }
}

// MARK: - Live Flash Countdown Pill (Closing-Hour Deal Urgency)

public struct FlashPromoCountdownPill: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var now: Date = Date()

    public init() {}

    /// Counts down smoothly to the next 2-hour Bangkok closing wave (e.g. 20:00 / 22:00 / 00:00).
    private var remainingFormatted: String {
        let cal = Calendar.current
        let hour = cal.component(.hour, from: now)
        let nextBoundaryHour = ((hour / 2) + 1) * 2
        let targetDate: Date
        if nextBoundaryHour < 24,
           let nextToday = cal.date(bySettingHour: nextBoundaryHour, minute: 0, second: 0, of: now),
           nextToday > now
        {
            targetDate = nextToday
        } else {
            let startOfTomorrow = cal.startOfDay(for: now.addingTimeInterval(86_400))
            targetDate = startOfTomorrow
        }
        let secs = max(0, Int(targetDate.timeIntervalSince(now)))
        let h = secs / 3600
        let m = (secs % 3600) / 60
        let s = secs % 60
        return String(format: "%02d:%02d:%02d", h, m, s)
    }

    public var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "bolt.fill")
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(Color(hex: 0xFFE57A))
            Text(remainingFormatted)
                .font(.system(size: 10.5, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(.white)
                .contentTransition(.numericText())
        }
        .padding(.horizontal, 8.5)
        .padding(.vertical, 4)
        .background(
            LinearGradient(
                colors: [Color(hex: 0xFF3B2F), Color(hex: 0xFF821A)],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
        .clipShape(Capsule())
        .shadow(color: Color(hex: 0xFF4E26).opacity(0.30), radius: 5, y: 2)
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                now = Date()
            }
        }
    }
}

// MARK: - High-Contrast Adaptive Coupon Ink Palette

private enum CouponTicketPalette {
    /// Ensures crisp, punchy text legibility for coupon badges in both Warm Silk Light and Midnight Dark modes.
    static func readableBadgeInk(for coupon: FoodLoopCoupon) -> Color {
        switch coupon.id {
        case "cpn_flash15":
            return Color.adaptive(lightHex: 0xD92B11, darkHex: 0xFF8B73)
        case "cpn_bakery25", "cpn_vipbakery30":
            return Color.adaptive(lightHex: 0xC2410C, darkHex: 0xFFB866)
        case "cpn_lucky35":
            return Color.adaptive(lightHex: 0xB85200, darkHex: 0xFFD166)
        case "cpn_halal20":
            return Color.adaptive(lightHex: 0x007A8C, darkHex: 0x5EEAD4)
        case "cpn_first30":
            return Color.adaptive(lightHex: 0x1D4ED8, darkHex: 0x93C5FD)
        default:
            return Color.adaptive(lightHex: 0x008050, darkHex: 0x6EE7B7)
        }
    }

    static func estimatedMaxSavingsSatang(for coupon: FoodLoopCoupon) -> Int {
        switch coupon.rule {
        case .fixedSatang(let amount):
            return amount
        case .percentOff(_, let maxCapSatang):
            return maxCapSatang
        }
    }

    static let vibrantEmeraldGradient = LinearGradient(
        colors: [Color(hex: 0x00B873), Color(hex: 0x06C6A8)],
        startPoint: .leading,
        endPoint: .trailing
    )

    static let vibrantSunriseGradient = LinearGradient(
        colors: [Color(hex: 0xFF6B1A), Color(hex: 0xFF9F1C), Color(hex: 0xFFCA28)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

// MARK: - 1. Discover Collectible Discount Coupons & Quick-Promo Strip

/// Mounted directly inside the Discover Promotions Spotlight section so users can
/// collect real discount vouchers in 1 tap, trigger quick promo filters, or open the full Coupon Vault.
public struct DiscoverCouponAndPromoStrip: View {
    @State private var couponStore = FoodLoopCouponStore.shared
    @State private var feedbackBannerText: String?
    @State private var feedbackHideTask: Task<Void, Never>?

    let onOpenCouponVault: () -> Void
    let onTriggerAction: (PromotionAction) -> Void

    public init(
        onOpenCouponVault: @escaping () -> Void,
        onTriggerAction: @escaping (PromotionAction) -> Void
    ) {
        self.onOpenCouponVault = onOpenCouponVault
        self.onTriggerAction = onTriggerAction
    }

    private var hasUnclaimedCoupons: Bool {
        couponStore.allCoupons.contains { !couponStore.isClaimed($0.id) && !couponStore.isRedeemed($0.id) }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            // Section Header: Sculpted Gradient Ticket Emblem + Live Tappable Wallet Badge + Vibrant Collect All
            HStack(spacing: 8) {
                HStack(spacing: 7) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color(hex: 0xFF3E26), Color(hex: 0xFF8A1F)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 24, height: 24)
                            .shadow(color: Color(hex: 0xFF5A26).opacity(0.32), radius: 4, y: 1.5)
                        Image(systemName: "ticket.fill")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(.white)
                    }

                    Text(FL.t("โค้ดลดเด็ด เก็บไว้ใช้เลย", "Grab Today's Vouchers"))
                        .flSingleLineHeading(size: 15, weight: .heavy)
                        .foregroundStyle(FoodLoopColors.inkPrimary)

                    if couponStore.availableClaimedCount > 0 {
                        Button {
                            FoodLoopHaptics.lightTap()
                            onOpenCouponVault()
                        } label: {
                            HStack(spacing: 3) {
                                Circle()
                                    .fill(Color(hex: 0x00B873))
                                    .frame(width: 5.5, height: 5.5)
                                Text(FL.t("\(couponStore.availableClaimedCount) ใบพร้อมใช้", "\(couponStore.availableClaimedCount) Ready"))
                                    .flScaledFont(size: 10, weight: .heavy)
                            }
                            .foregroundStyle(Color.adaptive(lightHex: 0x007A50, darkHex: 0x6EE7B7))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.adaptive(lightHex: 0xE2FBF0, darkHex: 0x123626))
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(Color(hex: 0x00B873).opacity(0.28), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }

                Spacer(minLength: 4)

                if hasUnclaimedCoupons {
                    Button {
                        FoodLoopHaptics.successBurst()
                        let added = couponStore.claimAllAvailable()
                        if added > 0 {
                            showInlineFeedback(
                                FL.t(
                                    "เก็บครบแล้ว +\(added) โค้ด · ใช้ลดตอนจ่ายพร้อมเพย์ได้เลย!",
                                    "Saved +\(added) vouchers · Ready for PromptPay checkout!"
                                )
                            )
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 10, weight: .black))
                                .foregroundStyle(Color(hex: 0xFFF066))
                            Text(FL.t("เก็บทั้งหมด", "Collect All"))
                                .flSingleLineMeta(size: 11.5, weight: .heavy)
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 11.5)
                        .padding(.vertical, 6)
                        .background(CouponTicketPalette.vibrantEmeraldGradient)
                        .clipShape(Capsule())
                        .shadow(color: Color(hex: 0x00B873).opacity(0.32), radius: 6, y: 2.5)
                    }
                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
                } else {
                    Button {
                        FoodLoopHaptics.lightTap()
                        onOpenCouponVault()
                    } label: {
                        HStack(spacing: 3.5) {
                            Text(FL.t("กระเป๋าคูปอง", "My Wallet"))
                                .flSingleLineMeta(size: 11.5, weight: .bold)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9, weight: .bold))
                        }
                        .foregroundStyle(Color.adaptive(lightHex: 0x008050, darkHex: 0x6EE7B7))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.adaptive(lightHex: 0xE2FBF0, darkHex: 0x123626))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 18)

            // Horizontal Sculpted Scalloped Ticket-Stub Coupon Rail
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 11) {
                    ForEach(couponStore.allCoupons) { coupon in
                        compactCouponTicketCard(coupon)
                    }

                    // Trailing "Enter Promo Code / View All Vouchers" luminous ticket card
                    Button {
                        FoodLoopHaptics.lightTap()
                        onOpenCouponVault()
                    } label: {
                        VStack(spacing: 6) {
                            ZStack {
                                Circle()
                                    .fill(CouponTicketPalette.vibrantEmeraldGradient)
                                    .frame(width: 36, height: 36)
                                    .shadow(color: Color(hex: 0x00B873).opacity(0.30), radius: 5, y: 2)
                                Image(systemName: "plus")
                                    .font(.system(size: 16, weight: .black))
                                    .foregroundStyle(.white)
                            }
                            Text(FL.t("ใส่โค้ดส่วนลด", "Enter Code"))
                                .flSingleLineMeta(size: 11.5, weight: .heavy)
                                .foregroundStyle(Color.adaptive(lightHex: 0x007A50, darkHex: 0x6EE7B7))
                            Text(FL.t("ดูคูปองทั้งหมด", "All Vouchers"))
                                .flSingleLineMeta(size: 10, weight: .semibold)
                                .foregroundStyle(FoodLoopColors.inkSecondary)
                        }
                        .frame(width: 116, height: 98)
                        .background(
                            LinearGradient(
                                colors: [
                                    Color.adaptive(lightHex: 0xF2FDF8, darkHex: 0x10281E),
                                    Color.adaptive(lightHex: 0xE2FBF0, darkHex: 0x143326)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(Color(hex: 0x00B873).opacity(0.40), style: StrokeStyle(lineWidth: 1.3, dash: [5, 3.5]))
                        )
                    }
                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 4)
            }

            // Transient Luminous Emerald Confirmation Ribbon when user taps Collect
            if let feedbackBannerText {
                HStack(spacing: 7) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color(hex: 0x00B873))
                    Text(feedbackBannerText)
                        .flSingleLineMeta(size: 11.5, weight: .bold, minScale: 0.80)
                        .foregroundStyle(Color.adaptive(lightHex: 0x045D3A, darkHex: 0xA7F3D0))
                    Spacer(minLength: 4)
                    Button {
                        onOpenCouponVault()
                    } label: {
                        Text(FL.t("ดูโค้ด", "Wallet"))
                            .flSingleLineMeta(size: 11, weight: .heavy)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 9.5)
                            .padding(.vertical, 4)
                            .background(CouponTicketPalette.vibrantEmeraldGradient)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.adaptive(lightHex: 0xE6FCF2, darkHex: 0x103022))
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .stroke(Color(hex: 0x00B873).opacity(0.32), lineWidth: 1.1)
                )
                .padding(.horizontal, 18)
                .transition(.move(edge: .top).combined(with: .opacity))
            }

            // Quick Promo Type Shortcuts Row with Bright Jewel Icon Medallions
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    quickPromoChip(
                        icon: "flame.fill",
                        gradTop: Color(hex: 0xFF3E26),
                        gradBottom: Color(hex: 0xFF821A),
                        bg: Color.adaptive(lightHex: 0xFFF2EC, darkHex: 0x331B16),
                        border: Color(hex: 0xFF5A26).opacity(0.26),
                        title: FL.t("โค้งสุดท้าย -60%", "Flash -60%")
                    ) {
                        onTriggerAction(.endingSoonDeals)
                    }
                    quickPromoChip(
                        icon: "gift.fill",
                        gradTop: Color(hex: 0x00B873),
                        gradBottom: Color(hex: 0x06C6A8),
                        bg: Color.adaptive(lightHex: 0xE9FCF3, darkHex: 0x123025),
                        border: Color(hex: 0x00B873).opacity(0.28),
                        title: FL.t("ปันอิ่มฟรี ฿0", "Free ฿0")
                    ) {
                        onTriggerAction(.freeMeals)
                    }
                    quickPromoChip(
                        icon: "cup.and.saucer.fill",
                        gradTop: Color(hex: 0xFF7B00),
                        gradBottom: Color(hex: 0xFFBC1F),
                        bg: Color.adaptive(lightHex: 0xFFF7E6, darkHex: 0x332412),
                        border: Color(hex: 0xFF9800).opacity(0.30),
                        title: FL.t("เบเกอรี่ & คาเฟ่", "Bakery & Café")
                    ) {
                        onTriggerAction(.category(.bakery))
                    }
                    quickPromoChip(
                        icon: "checkmark.shield.fill",
                        gradTop: Color(hex: 0x00A8B8),
                        gradBottom: Color(hex: 0x18D6B5),
                        bg: Color.adaptive(lightHex: 0xE8FBF9, darkHex: 0x102E30),
                        border: Color(hex: 0x06B6D4).opacity(0.28),
                        title: FL.t("ฮาลาล · เจ", "Halal · Veg")
                    ) {
                        onTriggerAction(.dietary(.halal))
                    }
                    quickPromoChip(
                        icon: "ticket.fill",
                        gradTop: Color(hex: 0x2563EB),
                        gradBottom: Color(hex: 0x38BDF8),
                        bg: Color.adaptive(lightHex: 0xECF4FF, darkHex: 0x152542),
                        border: Color(hex: 0x3B82F6).opacity(0.28),
                        title: FL.t("กรอกโค้ดส่วนลด", "Promo Code")
                    ) {
                        onOpenCouponVault()
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 2)
            }
        }
    }

    private func compactCouponTicketCard(_ coupon: FoodLoopCoupon) -> some View {
        let claimed = couponStore.isClaimed(coupon.id)
        let redeemed = couponStore.isRedeemed(coupon.id)
        let accent = Color(hex: coupon.accentHex)
        let accent2 = Color(hex: coupon.secondaryHex)
        let badgeInk = CouponTicketPalette.readableBadgeInk(for: coupon)
        let stubWidth: CGFloat = 88
        let cardHeight: CGFloat = 98
        let ticketShape = CouponTicketCardShape(cornerRadius: 16, notchRadius: 6.5, fixedNotchX: stubWidth)
        let isAlmostGone = coupon.claimedRatio >= 0.85 && !claimed && !redeemed

        return HStack(spacing: 0) {
            // Left Radiant Value Stub with Frosted Emblem & Sunburst Glow
            VStack(spacing: 3.5) {
                ZStack {
                    Circle()
                        .fill(Color.white.opacity(0.24))
                        .frame(width: 24, height: 24)
                    Image(systemName: coupon.symbol)
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(Color(hex: 0xFFF7C2))
                }

                Text(coupon.valueLabel)
                    .flScaledFont(size: 15.5, weight: .black, design: .rounded, maxSize: 19)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .shadow(color: Color.black.opacity(0.18), radius: 2, y: 1)

                Text(coupon.code)
                    .flScaledFont(size: 8.5, weight: .heavy, design: .monospaced, maxSize: 11)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.white.opacity(0.24))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(Color.white.opacity(0.32), lineWidth: 0.7))
                    .lineLimit(1)
                    .minimumScaleFactor(0.74)
            }
            .padding(.horizontal, 6)
            .frame(width: stubWidth, height: cardHeight)
            .background(
                ZStack {
                    LinearGradient(
                        colors: [accent, accent2],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Circle()
                        .fill(Color.white.opacity(0.26))
                        .frame(width: 68, height: 68)
                        .blur(radius: 12)
                        .offset(x: -26, y: -32)
                    Circle()
                        .fill(Color(hex: 0xFFF3A8).opacity(0.20))
                        .frame(width: 54, height: 54)
                        .blur(radius: 10)
                        .offset(x: 32, y: 34)
                }
                .clipped()
            )

            // Crisp Perforated Tear Line aligned directly between circular notches
            Rectangle()
                .fill(Color.clear)
                .frame(width: 1, height: cardHeight - 20)
                .overlay(
                    Path { p in
                        p.move(to: CGPoint(x: 0.5, y: 0))
                        p.addLine(to: CGPoint(x: 0.5, y: cardHeight - 20))
                    }
                    .stroke(accent.opacity(0.35), style: StrokeStyle(lineWidth: 1.1, dash: [3.2, 3.2]))
                )

            // Right Luminous Tinted Ticket Body + Gradient Collect Action
            VStack(alignment: .leading, spacing: 3.5) {
                HStack(spacing: 4) {
                    Text(coupon.badge)
                        .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                        .foregroundStyle(badgeInk)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(badgeInk.opacity(0.13))
                        .clipShape(Capsule())
                        .lineLimit(1)

                    Spacer(minLength: 2)

                    if isAlmostGone {
                        HStack(spacing: 2) {
                            Image(systemName: "flame.fill")
                                .font(.system(size: 8, weight: .bold))
                            Text(FL.t("ใกล้หมด", "Hot"))
                                .font(.system(size: 8.5, weight: .heavy))
                        }
                        .foregroundStyle(Color(hex: 0xFF3E26))
                    }
                }

                Text(coupon.title)
                    .flScaledFont(size: 12, weight: .heavy, maxSize: 15)
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.84)

                Text(coupon.condition)
                    .flScaledFont(size: 10, weight: .semibold, maxSize: 13)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.84)

                Spacer(minLength: 0)

                HStack(spacing: 6) {
                    // Vibrant Gradient Quota Progress Meter
                    VStack(alignment: .leading, spacing: 2.5) {
                        GeometryReader { barGeo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(accent.opacity(0.16))
                                Capsule()
                                    .fill(
                                        LinearGradient(
                                            colors: [accent, accent2],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                                    .frame(width: barGeo.size.width * coupon.claimedRatio)
                            }
                        }
                        .frame(width: 62, height: 4.5)

                        Text(FL.t("\(Int(coupon.claimedRatio * 100))% เก็บแล้ว", "\(Int(coupon.claimedRatio * 100))% claimed"))
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(FoodLoopColors.mutedInk)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 2)

                    Button {
                        if redeemed {
                            onOpenCouponVault()
                        } else if claimed {
                            FoodLoopHaptics.lightTap()
                            showInlineFeedback(
                                FL.t(
                                    "โค้ด \(coupon.code) อยู่ในกระเป๋าแล้ว · ใช้ลดได้อัตโนมัติในหน้าชำระเงิน",
                                    "\(coupon.code) is saved · Auto-applies at PromptPay checkout"
                                )
                            )
                        } else {
                            FoodLoopHaptics.successBurst()
                            _ = couponStore.claimCoupon(id: coupon.id)
                            showInlineFeedback(
                                FL.t(
                                    "เก็บคูปอง \(coupon.code) (\(coupon.valueLabel)) แล้ว!",
                                    "Collected \(coupon.code) (\(coupon.valueLabel))!"
                                )
                            )
                        }
                    } label: {
                        HStack(spacing: 3) {
                            if redeemed {
                                Text(FL.t("ใช้แล้ว", "Used"))
                            } else if claimed {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 9, weight: .black))
                                Text(FL.t("เก็บแล้ว", "Saved"))
                            } else {
                                Text(FL.t("เก็บโค้ด", "Claim"))
                            }
                        }
                        .font(.system(size: 10.5, weight: .heavy))
                        .foregroundStyle(
                            redeemed
                                ? FoodLoopColors.mutedInk
                                : (claimed ? Color.adaptive(lightHex: 0x007A50, darkHex: 0x6EE7B7) : .white)
                        )
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5.5)
                        .background(
                            Group {
                                if redeemed {
                                    FoodLoopColors.mutedSurface
                                } else if claimed {
                                    Color.adaptive(lightHex: 0xE2FBF0, darkHex: 0x123626)
                                } else {
                                    LinearGradient(
                                        colors: [accent, accent2],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                }
                            }
                        )
                        .clipShape(Capsule())
                        .overlay(
                            Capsule().stroke(
                                claimed && !redeemed ? Color(hex: 0x00B873).opacity(0.36) : Color.clear,
                                lineWidth: 1.1
                            )
                        )
                        .shadow(
                            color: (!claimed && !redeemed) ? accent.opacity(0.30) : .clear,
                            radius: 4,
                            y: 1.5
                        )
                    }
                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.92, enableHaptic: false))
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .frame(width: 177, height: cardHeight, alignment: .leading)
            .background(
                ZStack {
                    FoodLoopColors.surface
                    LinearGradient(
                        colors: [accent.opacity(0.08), .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                }
            )
        }
        .frame(width: 266, height: cardHeight)
        .clipShape(ticketShape)
        .overlay(
            ticketShape.stroke(
                claimed
                    ? Color(hex: 0x00B873).opacity(0.38)
                    : accent.opacity(0.24),
                lineWidth: 1.15
            )
        )
        .shadow(color: accent.opacity(0.14), radius: 8, y: 3)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(
            FL.t(
                "คูปอง \(coupon.valueLabel) รหัส \(coupon.code) \(coupon.title) \(coupon.condition)",
                "Voucher \(coupon.valueLabel), code \(coupon.code), \(coupon.title), \(coupon.condition)"
            )
        )
    }

    private func quickPromoChip(
        icon: String,
        gradTop: Color,
        gradBottom: Color,
        bg: Color,
        border: Color,
        title: String,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            FoodLoopHaptics.selectionTick()
            action()
        } label: {
            HStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [gradTop, gradBottom],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 20, height: 20)
                    Image(systemName: icon)
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.white)
                }
                Text(title)
                    .flSingleLineMeta(size: 11.5, weight: .bold)
                    .foregroundStyle(FoodLoopColors.inkPrimary)
            }
            .padding(.leading, 5.5)
            .padding(.trailing, 11)
            .padding(.vertical, 5.5)
            .background(bg)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(border, lineWidth: 1.1))
            .shadow(color: gradTop.opacity(0.08), radius: 4, y: 1.5)
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
        .accessibilityLabel(title)
        .accessibilityHint(FL.t("แตะเพื่อกรองโปรโมชันหมวดนี้", "Double tap to filter offers"))
    }

    private func showInlineFeedback(_ text: String) {
        feedbackHideTask?.cancel()
        withAnimation(FoodLoopSpring.snappy) {
            feedbackBannerText = text
        }
        feedbackHideTask = Task {
            try? await Task.sleep(for: .seconds(3.5))
            guard !Task.isCancelled else { return }
            withAnimation(FoodLoopSpring.snappy) {
                feedbackBannerText = nil
            }
        }
    }
}

// MARK: - 2. Full Coupon Vault Section (Used inside PromotionsHubSheet)

private enum CouponVaultFilter: String, CaseIterable, Identifiable {
    case all
    case ready
    case unclaimed
    case bakery
    case eco

    var id: String { rawValue }

    @MainActor
    var title: String {
        switch self {
        case .all: return FL.t("ทั้งหมด", "All")
        case .ready: return FL.t("พร้อมใช้", "Ready")
        case .unclaimed: return FL.t("ยังไม่เก็บ", "Available")
        case .bakery: return FL.t("เบเกอรี่ & คาเฟ่", "Café")
        case .eco: return FL.t("รักษ์โลก", "Eco")
        }
    }
}

public struct FoodLoopCouponVaultContentView: View {
    @State private var couponStore = FoodLoopCouponStore.shared
    @State private var rewardsStore = FoodLoopRewardsStore.shared
    @State private var showLuckyBoxSheet: Bool = false
    @State private var codeInput: String = ""
    @State private var codeFeedback: (text: String, isError: Bool)?
    @State private var activeFilter: CouponVaultFilter = .all
    @State private var copiedCouponCode: String?

    let onUseCouponAction: (PromotionAction) -> Void

    private let quickSampleCodes = ["RESCUE20", "FLASH15", "BAKERY25", "BYOC10", "LOOPBKK30"]

    public init(onUseCouponAction: @escaping (PromotionAction) -> Void) {
        self.onUseCouponAction = onUseCouponAction
    }

    private var maxPotentialSavingsBaht: Int {
        let totalSatang = couponStore.allCoupons
            .filter { !couponStore.isRedeemed($0.id) }
            .reduce(0) { $0 + CouponTicketPalette.estimatedMaxSavingsSatang(for: $1) }
        return max(0, totalSatang / 100)
    }

    private var filteredCoupons: [FoodLoopCoupon] {
        couponStore.allCoupons.filter { coupon in
            switch activeFilter {
            case .all:
                return true
            case .ready:
                return couponStore.isClaimed(coupon.id) && !couponStore.isRedeemed(coupon.id)
            case .unclaimed:
                return !couponStore.isClaimed(coupon.id) && !couponStore.isRedeemed(coupon.id)
            case .bakery:
                return coupon.scope == .bakeryOnly
            case .eco:
                return coupon.scope == .ecoBYOC || coupon.scope == .dietaryHealthy
            }
        }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // 0. Live Wallet Savings Overview Banner
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(CouponTicketPalette.vibrantEmeraldGradient)
                        .frame(width: 42, height: 42)
                        .shadow(color: Color(hex: 0x00B873).opacity(0.32), radius: 6, y: 2)
                    Image(systemName: "wallet.bifold.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 2.5) {
                    HStack(spacing: 6) {
                        Text(FL.t("พร้อมใช้ \(couponStore.availableClaimedCount) ใบ", "\(couponStore.availableClaimedCount) Vouchers Ready"))
                            .font(.subheadline.weight(.heavy))
                            .foregroundStyle(FoodLoopColors.inkPrimary)

                        Text(FL.t("ประหยัดสูงสุด ฿\(maxPotentialSavingsBaht)+", "Save up to ฿\(maxPotentialSavingsBaht)+"))
                            .font(.system(size: 10, weight: .heavy))
                            .foregroundStyle(Color.adaptive(lightHex: 0x007A50, darkHex: 0x6EE7B7))
                            .padding(.horizontal, 7.5)
                            .padding(.vertical, 2.5)
                            .background(Color.adaptive(lightHex: 0xD9FAEC, darkHex: 0x133B2A))
                            .clipShape(Capsule())
                    }

                    Text(FL.t("ระบบเลือกโค้ดที่ลดคุ้มที่สุดให้อัตโนมัติตอนจ่ายผ่านพร้อมเพย์", "Best eligible voucher auto-applied at PromptPay checkout"))
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
            .padding(13)
            .background(
                LinearGradient(
                    colors: [
                        Color.adaptive(lightHex: 0xF2FDF8, darkHex: 0x10291F),
                        Color.adaptive(lightHex: 0xE6FBF6, darkHex: 0x112E2C)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color(hex: 0x00B873).opacity(0.28), lineWidth: 1.1)
            )

            // 1. Daily Lucky Rescue Box Banner (Radiant Sunlit Mystery Voucher Drop)
            Button {
                FoodLoopHaptics.mediumTap()
                showLuckyBoxSheet = true
            } label: {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color.white.opacity(0.26))
                            .frame(width: 46, height: 46)
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(Color.white.opacity(0.45), lineWidth: 1)
                            )
                        Image(systemName: rewardsStore.hasOpenedLuckyBoxToday ? "checkmark.seal.fill" : "gift.fill")
                            .font(.system(size: 21, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    VStack(alignment: .leading, spacing: 2.5) {
                        Text(
                            rewardsStore.hasOpenedLuckyBoxToday
                                ? FL.t("เปิดกล่องสุ่มวันนี้ไปแล้วนะ ✨", "Today's Mystery Box Opened ✨")
                                : FL.t("เปิดกล่องสุ่มรับโค้ดฟรีวันนี้!", "Open Today's Mystery Box (Free!)")
                        )
                        .font(.subheadline.weight(.black))
                        .foregroundStyle(.white)
                        .shadow(color: Color(hex: 0xA83C00).opacity(0.28), radius: 2, y: 1)

                        Text(
                            rewardsStore.todayLuckyCoupon.map {
                                FL.t("ได้รับโค้ด \($0.code) (\($0.valueLabel)) · แตะดูรายละเอียด", "Won \($0.code) (\($0.valueLabel)) · Tap to view")
                            } ?? FL.t("แตะลุ้นรับคูปองพิเศษลดสูงสุด ฿35 หรือ 25% วันละ 1 สิทธิ์", "Tap to win an exclusive ฿35 or 25% bonus coupon daily")
                        )
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.white.opacity(0.95))
                        .lineLimit(2)
                    }
                    Spacer(minLength: 4)

                    Text(rewardsStore.hasOpenedLuckyBoxToday ? FL.t("ดูโค้ด", "View") : FL.t("ลุ้นฟรี!", "Spin!"))
                        .font(.system(size: 11, weight: .black))
                        .foregroundStyle(Color(hex: 0xC2410C))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(Color.white)
                        .clipShape(Capsule())
                        .shadow(color: Color(hex: 0xA83C00).opacity(0.22), radius: 4, y: 1.5)
                        .fixedSize()
                }
                .padding(14)
                .background(
                    ZStack {
                        CouponTicketPalette.vibrantSunriseGradient
                        Circle()
                            .fill(Color.white.opacity(0.26))
                            .frame(width: 110, height: 110)
                            .blur(radius: 18)
                            .offset(x: 130, y: -22)
                    }
                    .clipped()
                )
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(Color.white.opacity(0.45), lineWidth: 1.2)
                )
                .shadow(color: Color(hex: 0xFF8A00).opacity(0.32), radius: 11, y: 4)
            }
            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
            .sheet(isPresented: $showLuckyBoxSheet) {
                DailyLuckyBoxSheet {
                    onUseCouponAction(.endingSoonDeals)
                }
            }

            // 2. Promo Code Entry Box + 1-Tap Quick Sample Code Chips
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.caption.bold())
                        .foregroundStyle(Color(hex: 0xFF7B00))
                    Text(FL.t("มีโค้ดส่วนลดไหม? กรอกหรือแตะเลือกเลย", "Got a promo code? Enter or tap below"))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                }

                HStack(spacing: 8) {
                    TextField(
                        FL.t("เช่น RESCUE20, FLASH15, LOOPBKK30", "e.g. RESCUE20, FLASH15, LOOPBKK30"),
                        text: $codeInput
                    )
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled(true)
                    .font(.subheadline.weight(.bold).monospaced())
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(FoodLoopColors.canvas)
                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .stroke(Color(hex: 0x00B873).opacity(0.28), lineWidth: 1.1)
                    )

                    Button {
                        redeemTypedCode()
                    } label: {
                        Text(FL.t("เก็บโค้ด", "Claim"))
                            .font(.subheadline.weight(.heavy))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10.5)
                            .background(
                                Group {
                                    if codeInput.trimmingCharacters(in: .whitespaces).isEmpty {
                                        FoodLoopColors.mutedInk.opacity(0.6)
                                    } else {
                                        CouponTicketPalette.vibrantEmeraldGradient
                                    }
                                }
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                    }
                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.95, enableHaptic: false))
                    .disabled(codeInput.trimmingCharacters(in: .whitespaces).isEmpty)
                }

                // 1-Tap Quick Sample Codes
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        Text(FL.t("ลองแตะ:", "Try:"))
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(FoodLoopColors.mutedInk)

                        ForEach(quickSampleCodes, id: \.self) { sample in
                            Button {
                                codeInput = sample
                                redeemTypedCode()
                            } label: {
                                Text(sample)
                                    .font(.system(size: 10.5, weight: .heavy, design: .monospaced))
                                    .foregroundStyle(Color.adaptive(lightHex: 0x007A50, darkHex: 0x6EE7B7))
                                    .padding(.horizontal, 8.5)
                                    .padding(.vertical, 4)
                                    .background(Color.adaptive(lightHex: 0xE6FCF2, darkHex: 0x123426))
                                    .clipShape(Capsule())
                                    .overlay(Capsule().stroke(Color(hex: 0x00B873).opacity(0.26), lineWidth: 1))
                            }
                            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
                        }
                    }
                }

                if let codeFeedback {
                    HStack(spacing: 6) {
                        Image(systemName: codeFeedback.isError ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                            .font(.caption.bold())
                        Text(codeFeedback.text)
                            .font(.caption.weight(.bold))
                    }
                    .foregroundStyle(codeFeedback.isError ? FoodLoopColors.danger : Color.adaptive(lightHex: 0x007A50, darkHex: 0x6EE7B7))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(codeFeedback.isError ? FoodLoopColors.dangerSurface : Color.adaptive(lightHex: 0xE6FCF2, darkHex: 0x103022))
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
            }
            .padding(14)
            .foodLoopCard()

            // 3. Collect All Banner when unclaimed coupons remain
            let unclaimedCount = couponStore.allCoupons.filter {
                !couponStore.isClaimed($0.id) && !couponStore.isRedeemed($0.id)
            }.count
            if unclaimedCount > 0 {
                Button {
                    FoodLoopHaptics.successBurst()
                    let added = couponStore.claimAllAvailable()
                    withAnimation(FoodLoopSpring.snappy) {
                        codeFeedback = (
                            FL.t("เก็บคูปองทั้งหมด +\(added) ใบเข้ากระเป๋าเรียบร้อยแล้ว!", "Collected all +\(added) vouchers into your wallet!"),
                            false
                        )
                    }
                } label: {
                    HStack(spacing: 11) {
                        ZStack {
                            Circle()
                                .fill(Color.white.opacity(0.22))
                                .frame(width: 38, height: 38)
                            Image(systemName: "gift.fill")
                                .font(.system(size: 17, weight: .bold))
                                .foregroundStyle(Color(hex: 0xFFF066))
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(FL.t("เก็บโค้ดทั้งหมด (\(unclaimedCount) ใบ)", "Grab All Vouchers (\(unclaimedCount))"))
                                .font(.subheadline.weight(.black))
                                .foregroundStyle(.white)
                            Text(FL.t("เลือกโค้ดที่คุ้มที่สุดให้เลยตอนจ่ายผ่านพร้อมเพย์", "We'll auto-pick your best discount at checkout"))
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.92))
                        }
                        Spacer(minLength: 4)
                        Text(FL.t("เก็บเลย", "Claim All"))
                            .font(.system(size: 11, weight: .black))
                            .foregroundStyle(Color(hex: 0x008050))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(Color.white)
                            .clipShape(Capsule())
                            .fixedSize()
                    }
                    .padding(13.5)
                    .background(CouponTicketPalette.vibrantEmeraldGradient)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(Color.white.opacity(0.38), lineWidth: 1.1)
                    )
                    .shadow(color: Color(hex: 0x00B873).opacity(0.30), radius: 10, y: 4)
                }
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.98, enableHaptic: false))
            }

            // 4. Interactive Coupon Filter Strip
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(CouponVaultFilter.allCases) { filter in
                        let isSelected = activeFilter == filter
                        Button {
                            FoodLoopHaptics.selectionTick()
                            withAnimation(FoodLoopSpring.snappy) {
                                activeFilter = filter
                            }
                        } label: {
                            Text(filter.title)
                                .flSingleLineMeta(size: 12, weight: isSelected ? .heavy : .semibold)
                                .foregroundStyle(isSelected ? .white : FoodLoopColors.inkPrimary)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 7)
                                .background(
                                    Group {
                                        if isSelected {
                                            CouponTicketPalette.vibrantEmeraldGradient
                                        } else {
                                            FoodLoopColors.surface
                                        }
                                    }
                                )
                                .clipShape(Capsule())
                                .overlay(
                                    Capsule().stroke(
                                        isSelected ? Color.clear : FoodLoopColors.border,
                                        lineWidth: 1
                                    )
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // 5. Full Sculpted Scalloped Voucher Cards
            if filteredCoupons.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "ticket")
                        .font(.title2)
                        .foregroundStyle(FoodLoopColors.mutedInk)
                    Text(FL.t("ยังไม่มีคูปองในหมวดนี้", "No vouchers in this category yet"))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 26)
                .foodLoopCard()
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(filteredCoupons) { coupon in
                        fullVaultCouponRow(coupon)
                    }
                }
            }
        }
    }

    private func fullVaultCouponRow(_ coupon: FoodLoopCoupon) -> some View {
        let claimed = couponStore.isClaimed(coupon.id)
        let redeemed = couponStore.isRedeemed(coupon.id)
        let accent = Color(hex: coupon.accentHex)
        let accent2 = Color(hex: coupon.secondaryHex)
        let badgeInk = CouponTicketPalette.readableBadgeInk(for: coupon)
        let stubWidth: CGFloat = 100
        let shape = CouponTicketCardShape(cornerRadius: 18, notchRadius: 7.5, fixedNotchX: stubWidth)
        let isCopied = copiedCouponCode == coupon.code

        return HStack(spacing: 0) {
            // Left Radiant Value Stub with Frosted Icon & 1-Tap Copy Code Pill
            VStack(spacing: 4.5) {
                ZStack {
                    Circle()
                        .fill(Color.white.opacity(0.24))
                        .frame(width: 28, height: 28)
                    Image(systemName: coupon.symbol)
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(Color(hex: 0xFFF7C2))
                }

                Text(coupon.valueLabel)
                    .flScaledFont(size: 16.5, weight: .black, design: .rounded, maxSize: 20)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.74)
                    .shadow(color: Color.black.opacity(0.18), radius: 2, y: 1)

                Button {
                    UIPasteboard.general.string = coupon.code
                    FoodLoopHaptics.lightTap()
                    withAnimation(FoodLoopSpring.snappy) {
                        copiedCouponCode = coupon.code
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                        if copiedCouponCode == coupon.code {
                            withAnimation(FoodLoopSpring.snappy) {
                                copiedCouponCode = nil
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text(isCopied ? FL.t("คัดลอก!", "Copied!") : coupon.code)
                            .font(.system(size: 8.5, weight: .heavy, design: .monospaced))
                        Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 7.5, weight: .bold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 2.5)
                    .background(Color.white.opacity(0.24))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(Color.white.opacity(0.34), lineWidth: 0.7))
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(FL.t("คัดลอกโค้ดส่วนลด \(coupon.code)", "Copy voucher code \(coupon.code)"))
            }
            .padding(.horizontal, 6)
            .frame(width: stubWidth)
            .frame(maxHeight: .infinity)
            .background(
                ZStack {
                    LinearGradient(
                        colors: [accent, accent2],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Circle()
                        .fill(Color.white.opacity(0.24))
                        .frame(width: 74, height: 74)
                        .blur(radius: 14)
                        .offset(x: -28, y: -36)
                }
                .clipped()
            )

            // Crisp Vertical Perforation Seam aligned directly to semicircular notches
            Rectangle()
                .fill(Color.clear)
                .frame(width: 1)
                .padding(.vertical, 11)
                .overlay(
                    GeometryReader { seamGeo in
                        Path { p in
                            p.move(to: CGPoint(x: 0.5, y: 11))
                            p.addLine(to: CGPoint(x: 0.5, y: max(12, seamGeo.size.height - 11)))
                        }
                        .stroke(accent.opacity(0.36), style: StrokeStyle(lineWidth: 1.2, dash: [3.5, 3.5]))
                    }
                )

            // Right Luminous Tinted Ticket Body
            VStack(alignment: .leading, spacing: 5.5) {
                HStack(spacing: 6) {
                    Text(coupon.badge)
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundStyle(badgeInk)
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 2.5)
                        .background(badgeInk.opacity(0.13))
                        .clipShape(Capsule())

                    HStack(spacing: 3) {
                        Image(systemName: "clock")
                            .font(.system(size: 8.5, weight: .semibold))
                        Text(coupon.expiresLabel)
                            .font(.caption2.weight(.semibold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(FoodLoopColors.mutedInk)

                    Spacer(minLength: 2)
                }

                Text(coupon.title)
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                    .lineLimit(1)

                Text(coupon.condition)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                    .lineLimit(1)

                HStack(spacing: 8) {
                    if claimed && !redeemed {
                        Button {
                            FoodLoopHaptics.mediumTap()
                            onUseCouponAction(recommendedAction(for: coupon))
                        } label: {
                            HStack(spacing: 4) {
                                Text(FL.t("ใช้คูปองเลือกเมนูเลย", "Browse Meals"))
                                    .font(.caption.weight(.heavy))
                                Image(systemName: "arrow.right")
                                    .font(.system(size: 10, weight: .heavy))
                            }
                            .foregroundStyle(Color.adaptive(lightHex: 0x007A50, darkHex: 0x6EE7B7))
                        }
                        .buttonStyle(.plain)
                    } else {
                        VStack(alignment: .leading, spacing: 3) {
                            GeometryReader { barGeo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(accent.opacity(0.16))
                                    Capsule()
                                        .fill(LinearGradient(colors: [accent, accent2], startPoint: .leading, endPoint: .trailing))
                                        .frame(width: barGeo.size.width * coupon.claimedRatio)
                                }
                            }
                            .frame(width: 82, height: 5)

                            Text(FL.t("เก็บแล้ว \(Int(coupon.claimedRatio * 100))%", "\(Int(coupon.claimedRatio * 100))% claimed"))
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(FoodLoopColors.mutedInk)
                        }
                    }

                    Spacer()

                    Button {
                        if !claimed && !redeemed {
                            FoodLoopHaptics.successBurst()
                            _ = couponStore.claimCoupon(id: coupon.id)
                        } else if claimed && !redeemed {
                            FoodLoopHaptics.mediumTap()
                            onUseCouponAction(recommendedAction(for: coupon))
                        }
                    } label: {
                        Text(
                            redeemed
                                ? FL.t("ใช้สิทธิ์แล้ว", "Redeemed")
                                : (claimed ? FL.t("พร้อมใช้ ✓", "Ready ✓") : FL.t("เก็บคูปอง", "Claim"))
                        )
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(
                            redeemed
                                ? FoodLoopColors.mutedInk
                                : (claimed ? Color.adaptive(lightHex: 0x007A50, darkHex: 0x6EE7B7) : .white)
                        )
                        .padding(.horizontal, 13)
                        .padding(.vertical, 6.5)
                        .background(
                            Group {
                                if redeemed {
                                    FoodLoopColors.mutedSurface
                                } else if claimed {
                                    Color.adaptive(lightHex: 0xE2FBF0, darkHex: 0x123626)
                                } else {
                                    LinearGradient(
                                        colors: [accent, accent2],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                }
                            }
                        )
                        .clipShape(Capsule())
                        .overlay(
                            Capsule().stroke(
                                claimed && !redeemed ? Color(hex: 0x00B873).opacity(0.36) : Color.clear,
                                lineWidth: 1.1
                            )
                        )
                        .shadow(
                            color: (!claimed && !redeemed) ? accent.opacity(0.28) : .clear,
                            radius: 5,
                            y: 2
                        )
                    }
                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
                    .disabled(redeemed)
                }
                .padding(.top, 2)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                ZStack {
                    FoodLoopColors.surface
                    LinearGradient(
                        colors: [accent.opacity(0.075), .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                }
            )
        }
        .frame(minHeight: 116)
        .clipShape(shape)
        .overlay(
            shape.stroke(
                claimed ? Color(hex: 0x00B873).opacity(0.36) : accent.opacity(0.24),
                lineWidth: 1.15
            )
        )
        .shadow(color: accent.opacity(0.13), radius: 8, y: 3)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(
            FL.t(
                "คูปอง \(coupon.valueLabel) รหัส \(coupon.code) \(coupon.title) \(coupon.condition)",
                "Voucher \(coupon.valueLabel), code \(coupon.code), \(coupon.title), \(coupon.condition)"
            )
        )
    }

    private func redeemTypedCode() {
        let outcome = couponStore.claimByCode(codeInput)
        withAnimation(FoodLoopSpring.snappy) {
            switch outcome {
            case .claimed(let c):
                FoodLoopHaptics.successBurst()
                codeInput = ""
                codeFeedback = (FL.t("เก็บคูปอง \(c.code) (\(c.valueLabel)) สำเร็จ!", "Collected \(c.code) (\(c.valueLabel))!"), false)
            case .alreadyClaimed(let c):
                FoodLoopHaptics.lightTap()
                codeFeedback = (FL.t("คุณเก็บโค้ด \(c.code) ไว้ในกระเป๋าแล้ว", "Code \(c.code) is already in your wallet."), false)
            case .alreadyRedeemed(let c):
                FoodLoopHaptics.warningBuzz()
                codeFeedback = (FL.t("โค้ด \(c.code) ถูกใช้สิทธิ์ไปแล้ว", "Code \(c.code) has already been redeemed."), true)
            case .invalidCode:
                FoodLoopHaptics.errorBuzz()
                codeFeedback = (FL.t("ไม่พบรหัสคูปองนี้ ลองใช้ RESCUE20, FLASH15 หรือ FIRST30", "Code not found. Try RESCUE20, FLASH15, or FIRST30."), true)
            }
        }
    }

    private func recommendedAction(for coupon: FoodLoopCoupon) -> PromotionAction {
        switch coupon.scope {
        case .bakeryOnly:
            return .category(.bakery)
        case .dietaryHealthy:
            return .dietary(.halal)
        case .allDiscounted, .cookedMealOnly, .ecoBYOC:
            return .endingSoonDeals
        }
    }
}
