import SwiftUI

// MARK: - Scalloped Ticket-Stub Shape with Top & Bottom Circular Notches

public struct CouponTicketCardShape: Shape {
    public var cornerRadius: CGFloat = 14
    public var notchXRatio: CGFloat = 0.32
    public var notchRadius: CGFloat = 6.5

    public init(cornerRadius: CGFloat = 14, notchXRatio: CGFloat = 0.32, notchRadius: CGFloat = 6.5) {
        self.cornerRadius = cornerRadius
        self.notchXRatio = notchXRatio
        self.notchRadius = notchRadius
    }

    public func path(in rect: CGRect) -> Path {
        let r = min(cornerRadius, min(rect.width, rect.height) * 0.25)
        let nx = rect.minX + rect.width * notchXRatio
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
                colors: [Color(hex: 0xC62828), Color(hex: 0xEA580C)],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
        .clipShape(Capsule())
        .shadow(color: Color(hex: 0xC62828).opacity(0.24), radius: 4, y: 1.5)
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                now = Date()
            }
        }
    }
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
        VStack(alignment: .leading, spacing: 10) {
            // Section Header: Collectible Vouchers + Live Wallet Count + 1-Tap Collect All
            HStack(spacing: 8) {
                HStack(spacing: 5.5) {
                    Image(systemName: "ticket.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color(hex: 0xC62828))
                    Text(FL.t("โค้ดลดเด็ด เก็บไว้ใช้เลย", "Grab Today's Vouchers"))
                        .flSingleLineHeading(size: 14.5, weight: .bold)
                        .foregroundStyle(FoodLoopColors.inkPrimary)

                    if couponStore.availableClaimedCount > 0 {
                        Text(FL.t("\(couponStore.availableClaimedCount) ใบพร้อมใช้", "\(couponStore.availableClaimedCount) Ready"))
                            .flScaledFont(size: 10, weight: .bold)
                            .foregroundStyle(FoodLoopColors.forest)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(FoodLoopColors.mint)
                            .clipShape(Capsule())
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
                        HStack(spacing: 3.5) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 9.5, weight: .bold))
                            Text(FL.t("เก็บทั้งหมด", "Collect All"))
                                .flSingleLineMeta(size: 11.5, weight: .bold)
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(FoodLoopColors.forest)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
                } else {
                    Button {
                        FoodLoopHaptics.lightTap()
                        onOpenCouponVault()
                    } label: {
                        HStack(spacing: 3) {
                            Text(FL.t("กระเป๋าคูปอง", "My Wallet"))
                                .flSingleLineMeta(size: 11.5, weight: .semibold)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9, weight: .bold))
                        }
                        .foregroundStyle(FoodLoopColors.forest)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 18)

            // Horizontal Scalloped Ticket-Stub Coupon Rail
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(couponStore.allCoupons) { coupon in
                        compactCouponTicketCard(coupon)
                    }

                    // Trailing "Enter Promo Code / View All Vouchers" ticket card
                    Button {
                        FoodLoopHaptics.lightTap()
                        onOpenCouponVault()
                    } label: {
                        VStack(spacing: 5) {
                            ZStack {
                                Circle()
                                    .fill(FoodLoopColors.mint)
                                    .frame(width: 34, height: 34)
                                Image(systemName: "plus.circle.fill")
                                    .font(.system(size: 17, weight: .bold))
                                    .foregroundStyle(FoodLoopColors.forest)
                            }
                            Text(FL.t("ใส่โค้ดส่วนลด", "Enter Code"))
                                .flSingleLineMeta(size: 11.5, weight: .bold)
                                .foregroundStyle(FoodLoopColors.forest)
                            Text(FL.t("ดูคูปองทั้งหมด", "All Vouchers"))
                                .flSingleLineMeta(size: 10, weight: .medium)
                                .foregroundStyle(FoodLoopColors.inkSecondary)
                        }
                        .frame(width: 112, height: 88)
                        .background(FoodLoopColors.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(FoodLoopColors.forest.opacity(0.20), style: StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
                        )
                    }
                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 2)
            }

            // Transient Emerald Confirmation Ribbon when user taps Collect
            if let feedbackBannerText {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color(hex: 0x16854E))
                    Text(feedbackBannerText)
                        .flSingleLineMeta(size: 11.5, weight: .semibold, minScale: 0.80)
                        .foregroundStyle(FoodLoopColors.forest)
                    Spacer(minLength: 4)
                    Button {
                        onOpenCouponVault()
                    } label: {
                        Text(FL.t("ดูโค้ด", "Wallet"))
                            .flSingleLineMeta(size: 11, weight: .bold)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(FoodLoopColors.forest)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7.5)
                .background(FoodLoopColors.mint.opacity(0.95))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(FoodLoopColors.forest.opacity(0.18), lineWidth: 1)
                )
                .padding(.horizontal, 18)
                .transition(.move(edge: .top).combined(with: .opacity))
            }

            // Quick Promo Type Shortcuts Row (Flash -60%, Free ฿0, Bakery, Healthy, Surprise, Enter Code)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    quickPromoChip(
                        icon: "flame.fill",
                        tint: FoodLoopColors.danger,
                        bg: FoodLoopColors.coralSurface,
                        title: FL.t("โค้งสุดท้าย -60%", "Flash -60%")
                    ) {
                        onTriggerAction(.endingSoonDeals)
                    }
                    quickPromoChip(
                        icon: "gift.fill",
                        tint: FoodLoopColors.forest,
                        bg: FoodLoopColors.mint,
                        title: FL.t("ปันอิ่มฟรี ฿0", "Free ฿0")
                    ) {
                        onTriggerAction(.freeMeals)
                    }
                    quickPromoChip(
                        icon: "cup.and.saucer.fill",
                        tint: FoodLoopColors.accentDeep,
                        bg: FoodLoopColors.cream,
                        title: FL.t("เบเกอรี่ & คาเฟ่", "Bakery & Café")
                    ) {
                        onTriggerAction(.category(.bakery))
                    }
                    quickPromoChip(
                        icon: "checkmark.shield.fill",
                        tint: Color.adaptive(lightHex: 0x0F766E, darkHex: 0x5EEAD4),
                        bg: Color.adaptive(lightHex: 0xE6F7F6, darkHex: 0x123231),
                        title: FL.t("ฮาลาล · เจ", "Halal · Veg")
                    ) {
                        onTriggerAction(.dietary(.halal))
                    }
                    quickPromoChip(
                        icon: "ticket.fill",
                        tint: Color.adaptive(lightHex: 0x1D4ED8, darkHex: 0x93C5FD),
                        bg: Color.adaptive(lightHex: 0xEAF1FE, darkHex: 0x162542),
                        title: FL.t("กรอกโค้ดส่วนลด", "Promo Code")
                    ) {
                        onOpenCouponVault()
                    }
                }
                .padding(.horizontal, 18)
            }
        }
    }

    private func compactCouponTicketCard(_ coupon: FoodLoopCoupon) -> some View {
        let claimed = couponStore.isClaimed(coupon.id)
        let redeemed = couponStore.isRedeemed(coupon.id)
        let accent = Color(hex: coupon.accentHex)
        let accent2 = Color(hex: coupon.secondaryHex)
        let ticketShape = CouponTicketCardShape(cornerRadius: 14, notchXRatio: 0.33, notchRadius: 6)

        return HStack(spacing: 0) {
            // Left colored value stub
            VStack(spacing: 3) {
                Image(systemName: coupon.symbol)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color(hex: 0xFFF2B2))
                Text(coupon.valueLabel)
                    .font(.system(size: 13.5, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                Text(coupon.code)
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.90))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(Color.black.opacity(0.20))
                    .clipShape(Capsule())
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .padding(.horizontal, 6)
            .frame(width: 82, height: 88)
            .background(
                LinearGradient(
                    colors: [accent, accent2],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )

            // Vertical perforated divider
            Rectangle()
                .fill(Color.clear)
                .frame(width: 1, height: 70)
                .overlay(
                    Path { p in
                        p.move(to: CGPoint(x: 0.5, y: 0))
                        p.addLine(to: CGPoint(x: 0.5, y: 70))
                    }
                    .stroke(accent.opacity(0.24), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                )

            // Right details & tactile Collect button
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(coupon.badge)
                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                        .foregroundStyle(accent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(accent.opacity(0.11))
                        .clipShape(Capsule())
                    Spacer(minLength: 2)
                }

                Text(coupon.title)
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.84)

                Text(coupon.condition)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.84)

                Spacer(minLength: 0)

                HStack(spacing: 6) {
                    // Mini quota progress bar
                    VStack(alignment: .leading, spacing: 2) {
                        GeometryReader { barGeo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(accent.opacity(0.14))
                                Capsule()
                                    .fill(accent)
                                    .frame(width: barGeo.size.width * coupon.claimedRatio)
                            }
                        }
                        .frame(width: 58, height: 4)

                        Text(FL.t("\(Int(coupon.claimedRatio * 100))% เก็บแล้ว", "\(Int(coupon.claimedRatio * 100))% left"))
                            .font(.system(size: 8.5, weight: .semibold))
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
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(redeemed ? FoodLoopColors.mutedInk : (claimed ? FoodLoopColors.forest : .white))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            redeemed
                                ? FoodLoopColors.mutedSurface
                                : (claimed ? FoodLoopColors.mint : accent)
                        )
                        .clipShape(Capsule())
                        .overlay(
                            Capsule().stroke(
                                claimed && !redeemed ? FoodLoopColors.forest.opacity(0.28) : Color.clear,
                                lineWidth: 1
                            )
                        )
                    }
                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.92, enableHaptic: false))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(width: 166, height: 88, alignment: .leading)
            .background(FoodLoopColors.surface)
        }
        .frame(width: 249, height: 88)
        .clipShape(ticketShape)
        .overlay(
            ticketShape.stroke(
                claimed ? FoodLoopColors.forest.opacity(0.26) : Color.black.opacity(0.08),
                lineWidth: 1
            )
        )
        .shadow(color: Color.black.opacity(0.05), radius: 6, y: 2.5)
    }

    private func quickPromoChip(
        icon: String,
        tint: Color,
        bg: Color,
        title: String,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            FoodLoopHaptics.selectionTick()
            action()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(tint)
                Text(title)
                    .flSingleLineMeta(size: 11.5, weight: .semibold)
                    .foregroundStyle(FoodLoopColors.inkPrimary)
            }
            .padding(.horizontal, 10.5)
            .padding(.vertical, 6.5)
            .background(bg)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(tint.opacity(0.16), lineWidth: 1))
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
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

public struct FoodLoopCouponVaultContentView: View {
    @State private var couponStore = FoodLoopCouponStore.shared
    @State private var rewardsStore = FoodLoopRewardsStore.shared
    @State private var showLuckyBoxSheet: Bool = false
    @State private var codeInput: String = ""
    @State private var codeFeedback: (text: String, isError: Bool)?

    let onUseCouponAction: (PromotionAction) -> Void

    public init(onUseCouponAction: @escaping (PromotionAction) -> Void) {
        self.onUseCouponAction = onUseCouponAction
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // 0. Daily Lucky Rescue Box Banner (Interactive Mystery Voucher Drop)
            Button {
                FoodLoopHaptics.mediumTap()
                showLuckyBoxSheet = true
            } label: {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(Color.white.opacity(0.22))
                            .frame(width: 44, height: 44)
                        Image(systemName: rewardsStore.hasOpenedLuckyBoxToday ? "checkmark.seal.fill" : "gift.fill")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(
                            rewardsStore.hasOpenedLuckyBoxToday
                                ? FL.t("เปิดกล่องสุ่มวันนี้ไปแล้วนะ", "Opened Today's Mystery Box")
                                : FL.t("เปิดกล่องสุ่มรับโค้ดฟรีวันนี้!", "Open Today's Mystery Box (Free!)")
                        )
                        .font(.subheadline.weight(.heavy))
                        .foregroundStyle(.white)
                        Text(
                            rewardsStore.todayLuckyCoupon.map {
                                FL.t("ได้รับโค้ด \($0.code) (\($0.valueLabel)) · แตะดูรายละเอียด", "Won \($0.code) (\($0.valueLabel)) · Tap to view")
                            } ?? FL.t("แตะลุ้นรับคูปองพิเศษลดสูงสุด ฿35 หรือ 25% วันละ 1 สิทธิ์", "Tap to win an exclusive ฿35 or 25% bonus coupon daily")
                        )
                        .font(.caption2)
                        .foregroundStyle(Color.white.opacity(0.92))
                    }
                    Spacer()
                    Image(systemName: "sparkles")
                        .font(.title3)
                        .foregroundStyle(Color(hex: 0xFFF3B0))
                }
                .padding(14)
                .background(FoodLoopColors.marigoldGoldGradient)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .shadow(color: FoodLoopColors.marigold.opacity(0.32), radius: 10, y: 4)
            }
            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
            .sheet(isPresented: $showLuckyBoxSheet) {
                DailyLuckyBoxSheet {
                    onUseCouponAction(.endingSoonDeals)
                }
            }

            // 1. Promo Code Entry Box
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.caption.bold())
                        .foregroundStyle(FoodLoopColors.forest)
                    Text(FL.t("มีโค้ดส่วนลดไหม? กรอกตรงนี้เลย", "Got a promo code?"))
                        .font(.subheadline.bold())
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                }

                HStack(spacing: 8) {
                    TextField(
                        FL.t("เช่น RESCUE20, FLASH15, LOOPBKK30", "e.g. RESCUE20, FLASH15, LOOPBKK30"),
                        text: $codeInput
                    )
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled(true)
                    .font(.subheadline.weight(.semibold).monospaced())
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(FoodLoopColors.canvas)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(FoodLoopColors.border, lineWidth: 1)
                    )

                    Button {
                        redeemTypedCode()
                    } label: {
                        Text(FL.t("เก็บโค้ด", "Claim"))
                            .font(.subheadline.bold())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(codeInput.trimmingCharacters(in: .whitespaces).isEmpty ? FoodLoopColors.mutedInk : FoodLoopColors.forest)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.95, enableHaptic: false))
                    .disabled(codeInput.trimmingCharacters(in: .whitespaces).isEmpty)
                }

                if let codeFeedback {
                    HStack(spacing: 6) {
                        Image(systemName: codeFeedback.isError ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                            .font(.caption.bold())
                        Text(codeFeedback.text)
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(codeFeedback.isError ? FoodLoopColors.danger : FoodLoopColors.forest)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(codeFeedback.isError ? FoodLoopColors.dangerSurface : FoodLoopColors.mint)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
            .padding(14)
            .foodLoopCard()

            // 2. Collect All Banner when unclaimed coupons remain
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
                    HStack(spacing: 10) {
                        Image(systemName: "gift.fill")
                            .font(.headline)
                            .foregroundStyle(Color(hex: 0xFFE57A))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(FL.t("เก็บโค้ดทั้งหมด (\(unclaimedCount) ใบ)", "Grab All Vouchers (\(unclaimedCount))"))
                                .font(.subheadline.bold())
                                .foregroundStyle(.white)
                            Text(FL.t("เลือกโค้ดที่คุ้มที่สุดให้เลยตอนจ่ายผ่านพร้อมเพย์", "We'll auto-pick your best discount at checkout"))
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.88))
                        }
                        Spacer()
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.white)
                    }
                    .padding(14)
                    .background(
                        LinearGradient(
                            colors: [FoodLoopColors.forest, Color(hex: 0x16854E)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .shadow(color: FoodLoopColors.forest.opacity(0.22), radius: 10, y: 4)
                }
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.98, enableHaptic: false))
            }

            // 3. Full Scalloped Voucher Cards
            LazyVStack(spacing: 12) {
                ForEach(couponStore.allCoupons) { coupon in
                    fullVaultCouponRow(coupon)
                }
            }
        }
    }

    private func fullVaultCouponRow(_ coupon: FoodLoopCoupon) -> some View {
        let claimed = couponStore.isClaimed(coupon.id)
        let redeemed = couponStore.isRedeemed(coupon.id)
        let accent = Color(hex: coupon.accentHex)
        let accent2 = Color(hex: coupon.secondaryHex)
        let shape = CouponTicketCardShape(cornerRadius: 16, notchXRatio: 0.28, notchRadius: 7)

        return HStack(spacing: 0) {
            // Left stub
            VStack(spacing: 4) {
                Image(systemName: coupon.symbol)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Color(hex: 0xFFF2B2))
                Text(coupon.valueLabel)
                    .font(.system(size: 16, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(coupon.code)
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.92))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.black.opacity(0.20))
                    .clipShape(Capsule())
            }
            .frame(width: 96)
            .frame(maxHeight: .infinity)
            .background(LinearGradient(colors: [accent, accent2], startPoint: .topLeading, endPoint: .bottomTrailing))

            // Right details
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(coupon.badge)
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundStyle(accent)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(accent.opacity(0.11))
                        .clipShape(Capsule())

                    Text(coupon.expiresLabel)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(FoodLoopColors.mutedInk)
                        .lineLimit(1)

                    Spacer()
                }

                Text(coupon.title)
                    .font(.subheadline.bold())
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                    .lineLimit(1)

                Text(coupon.condition)
                    .font(.caption)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                    .lineLimit(1)

                HStack {
                    if claimed && !redeemed {
                        Button {
                            FoodLoopHaptics.mediumTap()
                            onUseCouponAction(recommendedAction(for: coupon))
                        } label: {
                            HStack(spacing: 4) {
                                Text(FL.t("ใช้คูปองเลือกเมนูเลย", "Browse Eligible Meals"))
                                    .font(.caption.bold())
                                Image(systemName: "arrow.right")
                                    .font(.system(size: 10, weight: .bold))
                            }
                            .foregroundStyle(FoodLoopColors.forest)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Text(FL.t("เก็บแล้ว \(Int(coupon.claimedRatio * 100))%", "\(Int(coupon.claimedRatio * 100))% claimed"))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(FoodLoopColors.mutedInk)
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
                        .font(.caption.bold())
                        .foregroundStyle(redeemed ? FoodLoopColors.mutedInk : (claimed ? FoodLoopColors.forest : .white))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(redeemed ? FoodLoopColors.mutedSurface : (claimed ? FoodLoopColors.mint : accent))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
                    .disabled(redeemed)
                }
                .padding(.top, 2)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(FoodLoopColors.surface)
        }
        .frame(minHeight: 108)
        .clipShape(shape)
        .overlay(shape.stroke(claimed ? FoodLoopColors.forest.opacity(0.25) : Color.black.opacity(0.08), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.04), radius: 6, y: 2)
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
