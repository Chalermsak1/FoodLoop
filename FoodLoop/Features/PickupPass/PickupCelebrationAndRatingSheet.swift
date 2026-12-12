import SwiftUI

/// Joyful post-pickup celebration & 2-tap store praise modal.
/// Automatically surfaced right when a reservation transitions to `.pickedUp` (QR scanned at counter)
/// or tapped from any completed pickup ticket in `MyReservationsView`.
public struct PickupCelebrationAndRatingSheet: View {
    @Environment(\.dismiss) private var dismiss

    let reservation: Reservation
    let seekerName: String
    let reservationRepository: (any ReservationRepository)?
    var onRated: ((StorePickupRating) -> Void)? = nil

    @State private var engagement = DinerEngagementStore.shared
    @State private var rewards = FoodLoopRewardsStore.shared
    @State private var selectedStars: Int = 5
    @State private var selectedTags: Set<StoreRatingTag> = [.fresh, .friendly]
    @State private var hasSubmitted: Bool = false
    @State private var showShareCard: Bool = false
    @State private var badgePopped: Bool = false

    public init(
        reservation: Reservation,
        seekerName: String = "FoodLoop Member",
        reservationRepository: (any ReservationRepository)? = nil,
        onRated: ((StorePickupRating) -> Void)? = nil
    ) {
        self.reservation = reservation
        self.seekerName = seekerName
        self.reservationRepository = reservationRepository
        self.onRated = onRated
        if let existing = DinerEngagementStore.shared.rating(forReservationId: reservation.id) {
            _selectedStars = State(initialValue: existing.stars)
            _selectedTags = State(initialValue: Set(existing.tags))
            _hasSubmitted = State(initialValue: true)
        }
    }

    private var sharePayload: ShareableImpactCardPayload {
        let isFree = reservation.priceMode == .free
        return ShareableImpactCardPayload(
            displayTitle: seekerName,
            scopeBadgeTh: "เพิ่งกู้ชีพมื้ออร่อยสำเร็จ",
            scopeBadgeEn: "Just Rescued a Meal",
            totalUnits: max(1, reservation.quantity),
            freeUnits: isFree ? reservation.quantity : 0,
            discountedUnits: isFree ? 0 : reservation.quantity,
            completedPickups: 1,
            activeProvidersCount: 1
        )
    }

    public var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                FoodLoopColors.canvas.ignoresSafeArea()

                ConfettiShowerView()
                    .allowsHitTesting(false)

                ScrollView {
                    VStack(spacing: 18) {
                        celebrationHeroCard
                        impactBadgesRow
                        ratingInteractionCard
                        shareStoryButton
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 10)
                    .padding(.bottom, 28)
                }
            }
            .navigationTitle(FL.t("รับอาหารสำเร็จ!", "Meal Rescued!"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(FL.t("ปิด", "Done")) {
                        dismiss()
                    }
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(FoodLoopColors.forest)
                }
            }
            .sheet(isPresented: $showShareCard) {
                ShareableImpactCardSheet(payload: sharePayload)
            }
            .onAppear {
                FoodLoopHaptics.successBurst()
                withAnimation(FoodLoopSpring.bouncy.delay(0.1)) {
                    badgePopped = true
                }
            }
        }
    }

    // MARK: - 1. Botanical Emerald & Marigold Celebration Hero

    private var celebrationHeroCard: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Color(hex: 0xFFE57A).opacity(0.22))
                    .frame(width: 84, height: 84)
                    .scaleEffect(badgePopped ? 1.0 : 0.65)
                Circle()
                    .fill(FoodLoopColors.marigoldGoldGradient)
                    .frame(width: 64, height: 64)
                    .shadow(color: FoodLoopColors.marigold.opacity(0.45), radius: 12, y: 4)
                    .scaleEffect(badgePopped ? 1.0 : 0.55)
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(.white)
            }

            VStack(spacing: 4) {
                Text(FL.t("กู้ชีพมื้ออร่อยสำเร็จแล้ว!", "You Just Rescued a Meal!"))
                    .font(.title3.weight(.heavy))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)

                Text(FL.listingTitle(reservation.listingTitle))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color(hex: 0xFFE57A))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)

                Text(FL.providerName(reservation.providerName))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color.white.opacity(0.84))
            }

            HStack(spacing: 6) {
                Image(systemName: "leaf.fill")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Color(hex: 0x7CFF9E))
                Text(
                    FL.t(
                        "ช่วยลดคาร์บอนประมาณ \(FoodLoopImpactMath.shortCO2eBadge(forMeals: reservation.quantity))",
                        "Est. \(FoodLoopImpactMath.shortCO2eBadge(forMeals: reservation.quantity)) prevented"
                    )
                )
                .font(.caption.weight(.heavy))
                .foregroundStyle(.white)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color.white.opacity(0.16))
            .clipShape(Capsule())
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity)
        .background(
            FoodLoopColors.emeraldSignatureGradient
                .overlay(alignment: .topTrailing) {
                    Circle()
                        .fill(FoodLoopColors.marigold.opacity(0.34))
                        .frame(width: 190, height: 190)
                        .blur(radius: 38)
                        .offset(x: 45, y: -55)
                }
                .clipped()
        )
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: FoodLoopColors.forestDeep.opacity(0.24), radius: 18, y: 8)
    }

    // MARK: - 2. Earned Rewards & Impact Strip

    private var impactBadgesRow: some View {
        HStack(spacing: 10) {
            earnedMetricPill(
                icon: "sparkles",
                iconTint: FoodLoopColors.marigold,
                title: FL.t("แต้มรักษ์โลก", "Eco Points"),
                value: hasSubmitted ? "+30 pts" : "+20 pts"
            )
            earnedMetricPill(
                icon: "flame.fill",
                iconTint: FoodLoopColors.coralFlash,
                title: FL.t("สตรีคต่อเนื่อง", "Streak"),
                value: FL.t("\(rewards.streakDays) วัน", "\(rewards.streakDays) days")
            )
            earnedMetricPill(
                icon: "takeoutbag.and.cup.and.straw.fill",
                iconTint: FoodLoopColors.forest,
                title: FL.t("รับมอบจริง", "Rescued"),
                value: FL.t("\(reservation.quantity) ชุด", "\(reservation.quantity) set")
            )
        }
    }

    private func earnedMetricPill(icon: String, iconTint: Color, title: String, value: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(iconTint)
            Text(value)
                .font(.subheadline.weight(.heavy).monospacedDigit())
                .foregroundStyle(FoodLoopColors.inkPrimary)
            Text(title)
                .font(.caption2.weight(.medium))
                .foregroundStyle(FoodLoopColors.inkSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(FoodLoopColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(FoodLoopColors.border, lineWidth: 1))
    }

    // MARK: - 3. Interactive 5-Star + 2-Tap Praise Card

    private var ratingInteractionCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(FL.t("ประทับใจร้านนี้ไหม?", "How was your pickup?"))
                        .font(.headline.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                    Text(FL.t("ให้กำลังใจร้านค้าใน 2 แตะ รับเพิ่ม +10 แต้มรักษ์โลก", "2-tap store praise · Earn +10 bonus Eco Points"))
                        .font(.caption)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                }
                Spacer()
                if hasSubmitted {
                    Label(FL.t("ส่งแล้ว", "Saved"), systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(FoodLoopColors.forest)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(FoodLoopColors.mint)
                        .clipShape(Capsule())
                }
            }

            // Star Selector Row
            HStack(spacing: 12) {
                ForEach(1...5, id: \.self) { star in
                    let isLit = star <= selectedStars
                    Button {
                        FoodLoopHaptics.selectionTick()
                        withAnimation(FoodLoopSpring.bouncy) {
                            selectedStars = star
                        }
                    } label: {
                        Image(systemName: isLit ? "star.fill" : "star")
                            .font(.system(size: 30, weight: .bold))
                            .foregroundStyle(isLit ? FoodLoopColors.marigold : FoodLoopColors.border)
                            .scaleEffect(isLit ? 1.08 : 0.96)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(FL.t("\(star) ดาว", "\(star) stars"))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)

            // 2-Tap Praise Tags Grid
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(StoreRatingTag.allCases) { tag in
                    let isSelected = selectedTags.contains(tag)
                    Button {
                        FoodLoopHaptics.selectionTick()
                        withAnimation(FoodLoopSpring.snappy) {
                            if isSelected {
                                selectedTags.remove(tag)
                            } else {
                                selectedTags.insert(tag)
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: tag.systemImage)
                                .font(.caption.weight(.bold))
                            Text(tag.localizedTitle)
                                .font(.caption.weight(.bold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .foregroundStyle(isSelected ? .white : FoodLoopColors.inkPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 10)
                        .background {
                            if isSelected {
                                FoodLoopColors.emeraldSignatureGradient
                            } else {
                                FoodLoopColors.canvas
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(isSelected ? Color.clear : FoodLoopColors.border, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            FoodLoopPrimaryButton(
                hasSubmitted
                    ? FL.t("อัปเดตคะแนนร้านค้า", "Update Store Praise")
                    : FL.t("ส่งกำลังใจให้ร้าน (+10 แต้ม)", "Send Store Praise (+10 pts)"),
                icon: hasSubmitted ? "checkmark.seal.fill" : "heart.fill",
                tone: FoodLoopColors.forestSolid
            ) {
                let firstSubmission = !hasSubmitted
                let record = engagement.submitRating(
                    reservationId: reservation.id,
                    providerId: reservation.providerId,
                    stars: selectedStars,
                    tags: Array(selectedTags)
                )
                if let repo = reservationRepository {
                    let resId = reservation.id
                    let stars = selectedStars
                    let tagKeys = selectedTags.map(\.rawValue)
                    Task {
                        try? await repo.submitPickupRating(
                            reservationId: resId,
                            stars: stars,
                            tags: tagKeys
                        )
                    }
                }
                if firstSubmission {
                    rewards.recordRescueImpact(
                        savedSatang: max(0, reservation.amountDueSatang),
                        co2Grams: Int(FoodLoopImpactMath.estimatedKgCO2e(forMeals: reservation.quantity) * 1000),
                        bonusPoints: 10
                    )
                }
                FoodLoopHaptics.successBurst()
                withAnimation(FoodLoopSpring.snappy) {
                    hasSubmitted = true
                }
                onRated?(record)
            }
        }
        .padding(16)
        .foodLoopCard()
    }

    // MARK: - 4. Shareable IG / LINE Story Card CTA

    private var shareStoryButton: some View {
        Button {
            FoodLoopHaptics.lightTap()
            showShareCard = true
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(FoodLoopColors.cream)
                        .frame(width: 40, height: 40)
                    Image(systemName: "square.and.arrow.up.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(FoodLoopColors.accentDeep)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(FL.t("แชร์การ์ดช่วยโลกไป IG / LINE Story", "Share Impact Card to IG / LINE Story"))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                    Text(FL.t("ชวนเพื่อนมาอร่อยคุ้มและลดขยะอาหารไปด้วยกัน", "Inspire friends to rescue great food in Bangkok"))
                        .font(.caption2)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(FoodLoopColors.forest)
            }
            .padding(14)
            .foodLoopCard()
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
    }
}
