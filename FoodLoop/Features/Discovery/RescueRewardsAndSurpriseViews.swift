import SwiftUI

// MARK: - 1. Compact Discover Rescue Club & Daily Lucky Box Bar

/// Sleek single-row momentum bar mounted at the top of Discover showing the diner's live
/// Rescue Streak, Eco-Rank points, and a 1-tap Daily Lucky Rescue Box trigger.
public struct DiscoverRescueClubBar: View {
    @State private var rewards = FoodLoopRewardsStore.shared
    let onOpenRewardsClub: () -> Void
    let onOpenLuckyBox: () -> Void

    public init(
        onOpenRewardsClub: @escaping () -> Void,
        onOpenLuckyBox: @escaping () -> Void
    ) {
        self.onOpenRewardsClub = onOpenRewardsClub
        self.onOpenLuckyBox = onOpenLuckyBox
    }

    public var body: some View {
        HStack(spacing: 8) {
            // Left interactive Rescue Club Passport strip
            Button {
                FoodLoopHaptics.lightTap()
                onOpenRewardsClub()
            } label: {
                HStack(spacing: 7) {
                    // Warm Sunset Streak Pill
                    HStack(spacing: 3.5) {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(Color(hex: 0xFFE57A))
                        Text(FL.t("\(rewards.streakDays) วัน", "\(rewards.streakDays)d"))
                            .font(.system(size: 11, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4.5)
                    .background(FoodLoopColors.flashDealGradient)
                    .clipShape(Capsule())

                    // Eco-Rank & Points
                    VStack(alignment: .leading, spacing: 0.5) {
                        HStack(spacing: 4) {
                            Text(rewards.currentTier.localizedTitle)
                                .flSingleLineMeta(size: 11.5, weight: .bold, minScale: 0.80)
                                .foregroundStyle(FoodLoopColors.inkPrimary)
                            Text("·")
                                .foregroundStyle(FoodLoopColors.mutedInk)
                            Text("\(rewards.ecoPoints) pts")
                                .font(.system(size: 11, weight: .heavy, design: .rounded))
                                .foregroundStyle(FoodLoopColors.forest)
                                .fixedSize()
                        }
                        Text(
                            FL.t(
                                "ประหยัด \(THBFormatter.format(satang: rewards.totalSavedSatang)) · ลด \(rewards.formattedTotalCo2Kg) CO₂",
                                "Saved \(THBFormatter.format(satang: rewards.totalSavedSatang)) · \(rewards.formattedTotalCo2Kg) CO₂"
                            )
                        )
                        .flSingleLineMeta(size: 10, weight: .medium, minScale: 0.80)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                    }

                    Spacer(minLength: 2)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(FoodLoopColors.mutedInk)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(FoodLoopColors.surface)
                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .stroke(FoodLoopColors.border, lineWidth: 1)
                )
                .shadow(color: FoodLoopColors.forestDeep.opacity(0.05), radius: 6, y: 2)
            }
            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))

            // Right Daily Lucky Rescue Box CTA Pill
            Button {
                FoodLoopHaptics.mediumTap()
                onOpenLuckyBox()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: rewards.hasOpenedLuckyBoxToday ? "checkmark.seal.fill" : "gift.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(rewards.hasOpenedLuckyBoxToday ? FoodLoopColors.forest : .white)
                    Text(
                        rewards.hasOpenedLuckyBoxToday
                            ? FL.t("ได้โค้ดแล้ว", "Claimed")
                            : FL.t("กล่องสุ่มฟรี", "Lucky Box")
                    )
                    .flSingleLineMeta(size: 11.5, weight: .heavy)
                    .foregroundStyle(rewards.hasOpenedLuckyBoxToday ? FoodLoopColors.forest : .white)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .background {
                    if rewards.hasOpenedLuckyBoxToday {
                        FoodLoopColors.mint
                    } else {
                        FoodLoopColors.marigoldGoldGradient
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .stroke(
                            rewards.hasOpenedLuckyBoxToday
                                ? FoodLoopColors.forest.opacity(0.22)
                                : Color.white.opacity(0.35),
                            lineWidth: 1
                        )
                )
                .shadow(
                    color: rewards.hasOpenedLuckyBoxToday
                        ? .clear
                        : FoodLoopColors.marigold.opacity(0.34),
                    radius: 8,
                    y: 3
                )
                .fixedSize()
            }
            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
        }
        .padding(.horizontal, 16)
    }
}

// MARK: - 2. FoodLoop Rescue Club & Daily Check-In Sheet

public struct RescueRewardsClubSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var rewards = FoodLoopRewardsStore.shared
    @State private var checkInJustCompleted: Bool = false
    @State private var missionToast: String?
    let onOpenLuckyBox: () -> Void
    let onExploreDeals: () -> Void

    public init(
        onOpenLuckyBox: @escaping () -> Void,
        onExploreDeals: @escaping () -> Void
    ) {
        self.onOpenLuckyBox = onOpenLuckyBox
        self.onExploreDeals = onExploreDeals
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ecoPassportHeroCard
                    dailyStreakCheckInCard
                    luckyBoxBannerCard
                    bangkokMissionsSection
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }
            .background(FoodLoopColors.canvas.ignoresSafeArea())
            .navigationTitle(FL.t("FoodLoop Rescue Club", "FoodLoop Rescue Club"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(FL.t("ปิด", "Done")) { dismiss() }
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(FoodLoopColors.forest)
                }
            }
            .overlay(alignment: .top) {
                if let toast = missionToast {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                            .foregroundStyle(Color(hex: 0xFFE57A))
                        Text(toast)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(FoodLoopColors.forestDeep)
                    .clipShape(Capsule())
                    .shadow(color: .black.opacity(0.18), radius: 8, y: 4)
                    .padding(.top, 10)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
        }
    }

    // MARK: - Signature Emerald & Gold Eco-Passport Card

    private var ecoPassportHeroCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: rewards.currentTier.symbol)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Color(hex: 0xFFE57A))
                        Text(FL.t("สถานะสมาชิกปัจจุบัน", "ACTIVE ECO-RANK"))
                            .font(.system(size: 10, weight: .heavy))
                            .tracking(0.6)
                            .foregroundStyle(Color(hex: 0xFFE57A))
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.14))
                    .clipShape(Capsule())

                    Text(rewards.currentTier.localizedTitle)
                        .font(.system(size: 23, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)

                    if let next = rewards.currentTier.nextTier {
                        Text(
                            FL.t(
                                "อีก \(rewards.pointsNeededForNextTier) คะแนน เพื่อเลื่อนสู่ระดับ \(next.localizedTitle)",
                                "\(rewards.pointsNeededForNextTier) pts to reach \(next.localizedTitle)"
                            )
                        )
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.white.opacity(0.84))
                    } else {
                        Text(FL.t("ระดับสูงสุดของกรุงเทพฯ แล้ว!", "Top Bangkok Zero-Waste tier reached!"))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Color(hex: 0xFFE57A))
                    }
                }

                Spacer()

                // Circular Points Ring
                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.16), lineWidth: 6)
                    Circle()
                        .trim(from: 0, to: rewards.progressToNextTier)
                        .stroke(
                            FoodLoopColors.marigoldGoldGradient,
                            style: StrokeStyle(lineWidth: 6, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text("\(rewards.ecoPoints)")
                            .font(.system(size: 16, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .contentTransition(.numericText())
                        Text("PTS")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(Color(hex: 0xFFE57A))
                    }
                }
                .frame(width: 68, height: 68)
            }

            // Two Frosted KPI Tiles
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(FL.t("ประหยัดค่าอาหารรวม", "Total Saved"))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.white.opacity(0.76))
                    Text(THBFormatter.format(satang: rewards.totalSavedSatang))
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(Color(hex: 0xFFE57A))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(11)
                .background(Color.white.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(FL.t("ลดก๊าซเรือนกระจก", "CO₂e Prevented"))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.white.opacity(0.76))
                    Text("\(rewards.formattedTotalCo2Kg) CO₂")
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(Color(hex: 0x86EFAC))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(11)
                .background(Color.white.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .padding(18)
        .background(
            ZStack(alignment: .topTrailing) {
                FoodLoopColors.emeraldSignatureGradient
                Circle()
                    .fill(FoodLoopColors.marigold.opacity(0.22))
                    .frame(width: 180, height: 180)
                    .blur(radius: 36)
                    .offset(x: 50, y: -55)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.white.opacity(0.22), lineWidth: 1)
        )
        .shadow(color: FoodLoopColors.forestDeep.opacity(0.24), radius: 16, y: 8)
    }

    // MARK: - 7-Day Daily Rescue Streak & Check-In

    private var dailyStreakCheckInCard: some View {
        let filledDays = min(7, rewards.streakDays)
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "flame.fill")
                        .foregroundStyle(FoodLoopColors.coralFlash)
                    Text(FL.t("เข้าแอปต่อเนื่อง \(rewards.streakDays) วันแล้ว!", "\(rewards.streakDays)-Day Streak Going Strong!"))
                        .font(.subheadline.weight(.heavy))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                }
                Spacer()
                Text(FL.t("+15 pts / วัน", "+15 pts / day"))
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(FoodLoopColors.accentDeep)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(FoodLoopColors.cream)
                    .clipShape(Capsule())
            }

            HStack(spacing: 6) {
                ForEach(1...7, id: \.self) { day in
                    let isDone = day <= filledDays
                    let isMilestone = day == 7
                    VStack(spacing: 5) {
                        ZStack {
                            Circle()
                                .fill(
                                    isDone
                                        ? AnyShapeStyle(FoodLoopColors.emeraldSignatureGradient)
                                        : AnyShapeStyle(isMilestone ? FoodLoopColors.cream : FoodLoopColors.canvas)
                                )
                                .frame(width: 34, height: 34)
                                .overlay(
                                    Circle().stroke(
                                        isDone ? Color.clear : (isMilestone ? FoodLoopColors.marigold : FoodLoopColors.border),
                                        lineWidth: 1.2
                                    )
                                )
                            if isDone {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 12, weight: .black))
                                    .foregroundStyle(.white)
                            } else if isMilestone {
                                Image(systemName: "gift.fill")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(FoodLoopColors.accentDeep)
                            } else {
                                Text("+\(15)")
                                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                    .foregroundStyle(FoodLoopColors.mutedInk)
                            }
                        }
                        Text(FL.t("วัน \(day)", "D\(day)"))
                            .font(.system(size: 10, weight: isDone ? .bold : .medium))
                            .foregroundStyle(isDone ? FoodLoopColors.forest : FoodLoopColors.mutedInk)
                    }
                    .frame(maxWidth: .infinity)
                }
            }

            Button {
                if rewards.performDailyCheckIn() {
                    FoodLoopHaptics.successBurst()
                    withAnimation(FoodLoopSpring.bouncy) {
                        checkInJustCompleted = true
                    }
                    showToast(FL.t("เช็กอินสำเร็จ! รับเพิ่ม +15 Eco Points", "Checked in! +15 Eco Points earned"))
                } else {
                    FoodLoopHaptics.lightTap()
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: rewards.hasCheckedInToday ? "checkmark.circle.fill" : "sparkles")
                        .font(.subheadline.weight(.bold))
                    Text(
                        rewards.hasCheckedInToday
                            ? FL.t("เช็กอินวันนี้เรียบร้อย พรุ่งนี้แวะมาอีกนะ!", "All checked in today — see you tomorrow!")
                            : FL.t("เช็กอินวันนี้ รับเลย +15 แต้ม", "Check In Today · +15 Points")
                    )
                    .font(.subheadline.weight(.bold))
                }
                .foregroundStyle(rewards.hasCheckedInToday ? FoodLoopColors.forest : .white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12.5)
                .background {
                    if rewards.hasCheckedInToday {
                        FoodLoopColors.mint
                    } else {
                        FoodLoopColors.emeraldSignatureGradient
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
            .disabled(rewards.hasCheckedInToday)
        }
        .padding(16)
        .foodLoopCard()
    }

    // MARK: - Daily Lucky Rescue Box Promo Banner

    private var luckyBoxBannerCard: some View {
        Button {
            FoodLoopHaptics.mediumTap()
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                onOpenLuckyBox()
            }
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.white.opacity(0.22))
                        .frame(width: 54, height: 54)
                    Image(systemName: "gift.fill")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(
                        rewards.hasOpenedLuckyBoxToday
                            ? FL.t("เปิดกล่องสุ่มวันนี้ไปแล้วนะ", "Today's Mystery Box Opened")
                            : FL.t("เปิดกล่องสุ่มรับโค้ดฟรีวันนี้!", "Open Today's Mystery Box (Free!)")
                    )
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(.white)
                    Text(
                        rewards.todayLuckyCoupon.map {
                            FL.t("ได้รับโค้ด \($0.code) (\($0.valueLabel)) · พร้อมใช้ในพร้อมเพย์", "Won \($0.code) (\($0.valueLabel)) · Ready at checkout")
                        } ?? FL.t("ลุ้นรับคูปองลับลดสูงสุด ฿35 หรือ 25% วันละ 1 สิทธิ์", "Win a secret ฿35 or 25% voucher — 1 free unwrap daily")
                    )
                    .font(.caption)
                    .foregroundStyle(Color.white.opacity(0.92))
                    .lineLimit(2)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.white)
            }
            .padding(15)
            .background(
                LinearGradient(
                    colors: [Color(hex: 0xD97706), Color(hex: 0xEA580C)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: Color(hex: 0xD97706).opacity(0.28), radius: 10, y: 4)
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
    }

    // MARK: - Bangkok Zero-Waste Missions

    private var bangkokMissionsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(FL.t("ภารกิจสนุก ๆ สัปดาห์นี้", "Fun Missions This Week"))
                    .flSingleLineHeading(size: 16, weight: .bold)
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                Spacer()
                Button(FL.t("ไปดูเมนู", "Browse Deals")) {
                    dismiss()
                    onExploreDeals()
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(FoodLoopColors.forest)
            }

            ForEach(RescueMissionCatalog.activeMissions) { mission in
                let claimed = rewards.isMissionClaimed(mission.id)
                let tint = Color(hex: mission.accentHex)
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(tint.opacity(0.14))
                            .frame(width: 44, height: 44)
                        Image(systemName: mission.symbol)
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(tint)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(mission.title)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                            .lineLimit(1)
                        Text(mission.subtitle)
                            .font(.caption2)
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                            .lineLimit(2)
                    }

                    Spacer(minLength: 6)

                    Button {
                        if rewards.claimMissionReward(mission) {
                            FoodLoopHaptics.successBurst()
                            showToast(FL.t("รับโบนัส +\(mission.rewardPoints) Eco Points แล้ว!", "Claimed +\(mission.rewardPoints) Eco Points!"))
                        }
                    } label: {
                        Text(claimed ? FL.t("รับแล้ว", "Done") : "+\(mission.rewardPoints) pts")
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(claimed ? FoodLoopColors.forest : .white)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(claimed ? FoodLoopColors.mint : tint)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
                    .disabled(claimed)
                }
                .padding(13)
                .foodLoopCard()
            }
        }
    }

    private func showToast(_ text: String) {
        withAnimation(FoodLoopSpring.bouncy) {
            missionToast = text
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
            withAnimation {
                missionToast = nil
            }
        }
    }
}

// MARK: - 3. Interactive Daily Lucky Rescue Box Unwrap Modal

public struct DailyLuckyBoxSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var rewards = FoodLoopRewardsStore.shared
    @State private var couponStore = FoodLoopCouponStore.shared
    @State private var revealedCoupon: FoodLoopCoupon?
    @State private var isShaking: Bool = false
    @State private var showConfetti: Bool = false
    @State private var boxScale: CGFloat = 1.0

    let onBrowseEligibleDeals: () -> Void

    public init(onBrowseEligibleDeals: @escaping () -> Void) {
        self.onBrowseEligibleDeals = onBrowseEligibleDeals
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                LinearGradient(
                    colors: [Color(hex: 0x073D24), Color(hex: 0x0E623B), Color(hex: 0x167F4B)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()

                // Warm radial spotlight behind gift box
                Circle()
                    .fill(FoodLoopColors.marigold.opacity(0.28))
                    .frame(width: 320, height: 320)
                    .blur(radius: 56)
                    .offset(y: -40)

                if showConfetti {
                    LuckyBoxConfettiBurstView()
                        .allowsHitTesting(false)
                }

                VStack(spacing: 22) {
                    Spacer(minLength: 10)

                    // Top Kicker Badge
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                            .foregroundStyle(Color(hex: 0xFFE57A))
                        Text(FL.t("กล่องสุ่มส่วนลดประจำวัน · ฟรีวันละ 1 สิทธิ์", "DAILY LUCKY RESCUE BOX · 1 FREE UNWRAP"))
                            .font(.system(size: 11, weight: .heavy))
                            .tracking(0.4)
                            .foregroundStyle(Color(hex: 0xFFE57A))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.14))
                    .clipShape(Capsule())

                    if let won = revealedCoupon ?? rewards.todayLuckyCoupon {
                        revealedVoucherStage(won)
                            .transition(.scale(scale: 0.78).combined(with: .opacity))
                    } else {
                        unopenedGiftBoxStage
                            .transition(.scale.combined(with: .opacity))
                    }

                    Spacer(minLength: 12)
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 22)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(FL.t("ปิด", "Close")) { dismiss() }
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                }
            }
        }
        .onAppear {
            if let existing = rewards.todayLuckyCoupon {
                revealedCoupon = existing
            }
        }
    }

    private var unopenedGiftBoxStage: some View {
        VStack(spacing: 22) {
            VStack(spacing: 8) {
                Text(FL.t("มาลุ้นโค้ดลดพิเศษกัน!", "See What's Inside Today!"))
                    .font(.system(size: 25, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                Text(FL.t("ลุ้นรับโค้ดลับลดสูงสุด ฿35 หรือ 25%\nเก็บเข้ากระเป๋าพร้อมใช้จ่ายผ่านพร้อมเพย์ได้เลย", "Unwrap a surprise ฿35 or 25% voucher\nsaved straight to your PromptPay wallet."))
                    .font(.subheadline)
                    .foregroundStyle(Color.white.opacity(0.86))
                    .multilineTextAlignment(.center)
            }

            // Tactile Handcrafted Gift Box Illustration
            Button {
                triggerUnwrap()
            } label: {
                ZStack {
                    Circle()
                        .stroke(Color(hex: 0xFFE57A).opacity(0.32), lineWidth: 2)
                        .frame(width: 210, height: 210)
                    Circle()
                        .fill(Color.white.opacity(0.10))
                        .frame(width: 176, height: 176)

                    VStack(spacing: 0) {
                        // Ribbon bow
                        HStack(spacing: 4) {
                            Capsule()
                                .fill(FoodLoopColors.marigoldGoldGradient)
                                .frame(width: 34, height: 18)
                                .rotationEffect(.degrees(-22))
                            Capsule()
                                .fill(FoodLoopColors.marigoldGoldGradient)
                                .frame(width: 34, height: 18)
                                .rotationEffect(.degrees(22))
                        }
                        .offset(y: 6)

                        // Box lid
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(FoodLoopColors.marigoldGoldGradient)
                            .frame(width: 126, height: 28)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(Color.white.opacity(0.45), lineWidth: 1.5)
                            )
                            .shadow(color: .black.opacity(0.22), radius: 6, y: 4)

                        // Box base
                        ZStack {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [Color(hex: 0xFFF7E6), Color(hex: 0xFFE7B8)],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                .frame(width: 114, height: 86)
                            Rectangle()
                                .fill(FoodLoopColors.coralFlash)
                                .frame(width: 22, height: 86)
                            Image(systemName: "leaf.fill")
                                .font(.system(size: 22, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(8)
                                .background(FoodLoopColors.forest)
                                .clipShape(Circle())
                                .shadow(color: .black.opacity(0.18), radius: 4, y: 2)
                        }
                    }
                    .scaleEffect(boxScale)
                    .rotationEffect(.degrees(isShaking ? -7 : 0))
                }
            }
            .buttonStyle(.plain)

            Button {
                triggerUnwrap()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .font(.headline)
                    Text(FL.t("แตะเปิดกล่องลุ้นโค้ดเลย!", "Tap to Open Mystery Box"))
                        .font(.headline.weight(.heavy))
                }
                .foregroundStyle(FoodLoopColors.forestDeep)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(FoodLoopColors.marigoldGoldGradient)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .shadow(color: FoodLoopColors.marigold.opacity(0.45), radius: 14, y: 6)
            }
            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))
        }
    }

    private func revealedVoucherStage(_ coupon: FoodLoopCoupon) -> some View {
        let primary = Color(hex: coupon.accentHex)
        let secondary = Color(hex: coupon.secondaryHex)
        return VStack(spacing: 20) {
            VStack(spacing: 6) {
                Text(FL.t("ยินดีด้วย! คุณได้รับคูปองลับ 🎉", "Congrats! Secret Voucher Unlocked 🎉"))
                    .font(.system(size: 23, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                Text(FL.t("เก็บเข้ากระเป๋าอัตโนมัติแล้ว + รับเพิ่ม 10 Eco Points", "Saved to your wallet automatically + 10 Eco Points earned"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color(hex: 0xFFE57A))
            }

            // Large Scalloped Winner Ticket Card
            HStack(spacing: 0) {
                VStack(spacing: 5) {
                    Image(systemName: coupon.symbol)
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(.white)
                    Text(coupon.valueLabel)
                        .font(.system(size: 20, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text(coupon.code)
                        .font(.system(size: 10.5, weight: .heavy, design: .monospaced))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.black.opacity(0.24))
                        .clipShape(Capsule())
                }
                .frame(width: 112)
                .frame(maxHeight: .infinity)
                .background(
                    LinearGradient(colors: [primary, secondary], startPoint: .topLeading, endPoint: .bottomTrailing)
                )

                VStack(alignment: .leading, spacing: 6) {
                    Text(coupon.badge)
                        .font(.system(size: 10.5, weight: .heavy))
                        .foregroundStyle(primary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(primary.opacity(0.12))
                        .clipShape(Capsule())

                    Text(coupon.title)
                        .font(.subheadline.weight(.heavy))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                        .lineLimit(2)

                    Text(coupon.condition)
                        .font(.caption)
                        .foregroundStyle(FoodLoopColors.inkSecondary)

                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.caption2)
                            .foregroundStyle(FoodLoopColors.leaf)
                        Text(FL.t("ใช้ลดอัตโนมัติในหน้าพร้อมเพย์", "Auto-applies in PromptPay checkout"))
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(FoodLoopColors.forest)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(FoodLoopColors.surface)
            }
            .frame(height: 146)
            .clipShape(CouponTicketCardShape(cornerRadius: 18, notchXRatio: 0.34, notchRadius: 8))
            .shadow(color: .black.opacity(0.28), radius: 16, y: 8)

            Button {
                FoodLoopHaptics.mediumTap()
                dismiss()
                onBrowseEligibleDeals()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "bag.fill")
                    Text(FL.t("ไปเลือกเมนูที่ใช้คูปองนี้เลย", "Browse Eligible Meals Now"))
                        .font(.headline.weight(.heavy))
                }
                .foregroundStyle(FoodLoopColors.forestDeep)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(FoodLoopColors.marigoldGoldGradient)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .shadow(color: FoodLoopColors.marigold.opacity(0.4), radius: 12, y: 5)
            }
            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))
        }
    }

    private func triggerUnwrap() {
        FoodLoopHaptics.mediumTap()
        withAnimation(.easeInOut(duration: 0.1).repeatCount(4, autoreverses: true)) {
            isShaking = true
            boxScale = 1.09
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.42) {
            let won = rewards.unwrapDailyLuckyBox(couponStore: couponStore)
            FoodLoopHaptics.successBurst()
            withAnimation(FoodLoopSpring.bouncy) {
                isShaking = false
                boxScale = 1.0
                revealedCoupon = won
                showConfetti = true
            }
        }
    }
}

private struct LuckyBoxConfettiBurstView: View {
    @State private var animate = false

    private let colors: [Color] = [
        Color(hex: 0xFFE57A),
        Color(hex: 0xF59E0B),
        Color(hex: 0xE5482D),
        Color(hex: 0x86EFAC),
        Color.white
    ]

    var body: some View {
        GeometryReader { geo in
            let cx = geo.size.width / 2
            let cy = geo.size.height * 0.42
            ZStack {
                ForEach(0..<24, id: \.self) { i in
                    let angle = Double(i) * (2.0 * .pi / 24.0)
                    let radius: CGFloat = animate ? CGFloat(130 + (i % 4) * 38) : 6
                    RoundedRectangle(cornerRadius: 2)
                        .fill(colors[i % colors.count])
                        .frame(width: i % 2 == 0 ? 10 : 7, height: i % 3 == 0 ? 10 : 5)
                        .rotationEffect(.degrees(animate ? Double(i * 45) : 0))
                        .position(
                            x: cx + cos(angle) * radius,
                            y: cy + sin(angle) * radius + (animate ? 44 : 0)
                        )
                        .opacity(animate ? 0 : 1)
                }
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 1.25)) {
                animate = true
            }
        }
    }
}
