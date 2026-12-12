import SwiftUI

// MARK: - FoodLoop Engaging Partner Ads, Visual Promo Bento & Smart Filter Suite

public enum SponsoredBannerAction: Equatable, Sendable {
    case openStore(providerId: String)
    case openCouponVault
    case openRewardsClub
    case filterCategory(FoodCategory)
    case filterFreeMeals
    case filterFlashDeals
    case openInviteSheet
}

public struct SponsoredPartnerAd: Identifiable, Equatable, Sendable {
    public let id: String
    public let tagTh: String
    public let tagEn: String
    public let brandTh: String
    public let brandEn: String
    public let headlineTh: String
    public let headlineEn: String
    public let detailTh: String
    public let detailEn: String
    public let ctaTh: String
    public let ctaEn: String
    public let bannerArtAssetName: String
    public let primaryHex: UInt32
    public let accentHex: UInt32
    public let action: SponsoredBannerAction

    @MainActor public var tag: String { FL.t(tagTh, tagEn) }
    @MainActor public var brand: String { FL.t(brandTh, brandEn) }
    @MainActor public var headline: String { FL.t(headlineTh, headlineEn) }
    @MainActor public var detail: String { FL.t(detailTh, detailEn) }
    @MainActor public var cta: String { FL.t(ctaTh, ctaEn) }
}

public enum FoodLoopPartnerAdCatalog {
    public static let sponsoredCards: [SponsoredPartnerAd] = [
        SponsoredPartnerAd(
            id: "ad_samyan_butterbake",
            tagTh: "แนะนำ · Ad",
            tagEn: "Sponsored",
            brandTh: "สามย่าน บัตเตอร์เบค",
            brandEn: "Samyan Butterbake",
            headlineTh: "เค้กและครัวซองต์อบใหม่\nลดครึ่งราคาทุกเย็น!",
            headlineEn: "Fresh Cakes & Croissants\n50% Off Every Evening!",
            detailTh: "ใกล้ MRT สามย่าน · ใช้คู่โค้ด BAKERY25",
            detailEn: "Near MRT Sam Yan · Stack BAKERY25",
            ctaTh: "ดูเมนูร้านนี้",
            ctaEn: "View Menu",
            bannerArtAssetName: "PromoAdSamyanBakery",
            primaryHex: 0xFF7B00,
            accentHex: 0xFFF4B8,
            action: .openStore(providerId: "prov_samyan_bake")
        ),
        SponsoredPartnerAd(
            id: "ad_promptpay_zero_fee",
            tagTh: "พาร์ทเนอร์",
            tagEn: "Partner Perk",
            brandTh: "Thai QR × FoodLoop",
            brandEn: "Thai QR × FoodLoop",
            headlineTh: "สแกนจ่าย ฿0 ค่าธรรมเนียม\nลดเพิ่มอีก ฿20 ทันที",
            headlineEn: "Zero-Fee PromptPay QR\nExtra ฿20 Off Instantly",
            detailTh: "รองรับทุกแอปธนาคาร · คืนเงินอัตโนมัติ",
            detailEn: "All Thai bank apps · Auto-refund",
            ctaTh: "เก็บโค้ดเลย",
            ctaEn: "Grab Voucher",
            bannerArtAssetName: "PromoAdPromptPay",
            primaryHex: 0x00A884,
            accentHex: 0xFFE854,
            action: .openCouponVault
        ),
        SponsoredPartnerAd(
            id: "ad_night_happy_hour",
            tagTh: "รอบเย็น 19:00",
            tagEn: "7 PM DROP",
            brandTh: "Bangkok Evening Drop",
            brandEn: "Bangkok Evening Drop",
            headlineTh: "เบนโตะ ข้าวเหนียวมะม่วง\nและขนมปัง ลดสูงสุด 60%",
            headlineEn: "Bento, Mango Sticky Rice\n& Sourdough Up to 60% Off",
            detailTh: "ปล่อยดีลใหม่ทุกวันก่อนร้านปิด",
            detailEn: "Fresh deals drop before closing daily",
            ctaTh: "จองดีลรอบเย็น",
            ctaEn: "Shop Drops",
            bannerArtAssetName: "PromoAdNightDrop",
            primaryHex: 0xFF3E26,
            accentHex: 0xFFE866,
            action: .filterFlashDeals
        ),
        SponsoredPartnerAd(
            id: "ad_green_byoc_bkk",
            tagTh: "ชวนเพื่อน · รักษ์โลก",
            tagEn: "Community",
            brandTh: "FoodLoop Club BKK",
            brandEn: "FoodLoop Club BKK",
            headlineTh: "แชร์มื้ออร่อยกับเพื่อน\nรับโค้ดลด ฿30 ทั้งคู่!",
            headlineEn: "Share Great Meals\nBoth Get ฿30 Off!",
            detailTh: "แค่ส่งโค้ด LOOPBKK30 ให้เพื่อนลอง",
            detailEn: "Share code LOOPBKK30 with a friend",
            ctaTh: "ชวนเพื่อนเลย",
            ctaEn: "Invite Friend",
            bannerArtAssetName: "PromoAdInviteFriends",
            primaryHex: 0x00B06B,
            accentHex: 0xFFF066,
            action: .openInviteSheet
        )
    ]

    public static let tickerAnnouncements: [(tagTh: String, tagEn: String, textTh: String, textEn: String, icon: String, action: SponsoredBannerAction)] = [
        (
            "โปรวันนี้", "TODAY",
            "จ่ายผ่านพร้อมเพย์ฟรีค่าธรรมเนียม! เก็บโค้ด RESCUE20 ลดเพิ่มอีก ฿20",
            "Zero-fee PromptPay! Grab RESCUE20 for an extra ฿20 off your meal",
            "ticket.fill",
            .openCouponVault
        ),
        (
            "รอบเย็น 19:00", "7 PM DROP",
            "เบเกอรี่ดังย่านสามย่าน–ทองหล่อ ปล่อยเค้กและครัวซองต์ลดครึ่งราคา!",
            "Samyan & Thonglor bakeries drop half-price cakes & croissants tonight!",
            "flame.fill",
            .filterCategory(.bakery)
        ),
        (
            "ปันอิ่มฟรี", "FREE ฿0",
            "ร้านใจดีทั่วกรุงเทพฯ แบ่งปันมื้ออร่อยฟรีทุกวัน จองแล้วเดินไปรับได้เลย",
            "Neighborhood kitchens share free meals daily — book & pick up with QR",
            "gift.fill",
            .filterFreeMeals
        )
    ]
}

// MARK: - 1. Slim Live Promo Ticker Banner

public struct DiscoverPromoTickerBanner: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var activeIndex: Int = 0
    let onAction: (SponsoredBannerAction) -> Void

    public init(onAction: @escaping (SponsoredBannerAction) -> Void) {
        self.onAction = onAction
    }

    private var currentItem: (tagTh: String, tagEn: String, textTh: String, textEn: String, icon: String, action: SponsoredBannerAction) {
        let list = FoodLoopPartnerAdCatalog.tickerAnnouncements
        return list[activeIndex % list.count]
    }

    public var body: some View {
        Button {
            FoodLoopHaptics.lightTap()
            onAction(currentItem.action)
        } label: {
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    Image(systemName: currentItem.icon)
                        .font(.system(size: 9.5, weight: .bold))
                    Text(FL.t(currentItem.tagTh, currentItem.tagEn))
                        .font(.system(size: 10, weight: .heavy))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    LinearGradient(
                        colors: [Color(hex: 0xFF3E26), Color(hex: 0xFF8A1F)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .clipShape(Capsule())
                .shadow(color: Color(hex: 0xFF5A26).opacity(0.28), radius: 4, y: 1.5)
                .fixedSize()

                Text(FL.t(currentItem.textTh, currentItem.textEn))
                    .flSingleLineMeta(size: 11.5, weight: .semibold, minScale: 0.82)
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                    .id(activeIndex)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))

                Spacer(minLength: 2)

                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Color(hex: 0xFF6B1A))
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 8.5)
            .background(
                LinearGradient(
                    colors: [
                        Color.adaptive(lightHex: 0xFFFBF0, darkHex: 0x261F15),
                        Color.adaptive(lightHex: 0xFFEFD6, darkHex: 0x322416)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color(hex: 0xFF9F1C).opacity(0.42), lineWidth: 1.1)
            )
            .shadow(color: Color(hex: 0xFF8A1F).opacity(0.10), radius: 6, y: 2)
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.98, enableHaptic: false))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(FL.t(currentItem.tagTh, currentItem.tagEn)): \(FL.t(currentItem.textTh, currentItem.textEn))")
        .accessibilityHint(FL.t("แตะเพื่อดูโปรโมชันนี้", "Double tap to open this promotion"))
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                guard !Task.isCancelled else { break }
                withAnimation(.easeInOut(duration: 0.35)) {
                    activeIndex = (activeIndex + 1) % FoodLoopPartnerAdCatalog.tickerAnnouncements.count
                }
            }
        }
    }
}

// MARK: - 2. Standout Asymmetric Editorial Promo Bento Grid ("โปรเด็ดน่ากดวันนี้")

public struct DiscoverVisualPromoBentoGrid: View {
    let onAction: (SponsoredBannerAction) -> Void

    public init(onAction: @escaping (SponsoredBannerAction) -> Void) {
        self.onAction = onAction
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            // Editorial Section Header + Vibrant Live Glow Pill
            HStack(alignment: .center, spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 14.5, weight: .bold))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color(hex: 0xFF3E26), Color(hex: 0xFFA21A)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Text(FL.t("โปรเด็ดน่ากดวันนี้", "Today's Hot Picks"))
                    .flSingleLineHeading(size: 17.5, weight: .heavy)
                    .foregroundStyle(FoodLoopColors.inkPrimary)

                Spacer()

                HStack(spacing: 4.5) {
                    Circle()
                        .fill(Color(hex: 0xFF3B2F))
                        .frame(width: 6.5, height: 6.5)
                        .shadow(color: Color(hex: 0xFF3B2F).opacity(0.55), radius: 3)
                    Text(FL.t("อัปเดตสด", "LIVE NOW"))
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(Color.adaptive(lightHex: 0xE53216, darkHex: 0xFF8B73))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    LinearGradient(
                        colors: [
                            Color.adaptive(lightHex: 0xFFF2EB, darkHex: 0x3A1D18),
                            Color.adaptive(lightHex: 0xFFE3D6, darkHex: 0x45221B)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Color(hex: 0xFF5A36).opacity(0.32), lineWidth: 1))
            }

            // Asymmetric Sunlit Tropical Pop Bento: Tall Coral-Tangerine Left Hero + 2 Luminous Right Cards
            HStack(spacing: 10) {
                // LEFT TALL HERO CARD: Sunlit Evening 7 PM Half-Price Drop
                tallFlashHeroCard
                    .frame(maxWidth: .infinity)

                // RIGHT STACK: Two Vibrant Sunburst Pop Cards with Glossy Tilted Photo Pop-Outs
                VStack(spacing: 10) {
                    brightStudioTile(
                        badgeIcon: "cup.and.saucer.fill",
                        badgeText: FL.t("สายคาเฟ่", "CAFÉ"),
                        badgeBg: Color(hex: 0xFFF6C8),
                        badgeForeground: Color(hex: 0xC2410C),
                        title: FL.t("เบเกอรี่เริ่ม ฿35", "Bakery ฿35"),
                        subtitle: FL.t("เค้ก ครัวซองต์ มัทฉะ", "Cakes & matcha"),
                        bgTop: Color(hex: 0xFF7B00),
                        bgMid: Color(hex: 0xFF9F1C),
                        bgBottom: Color(hex: 0xFFCA3A),
                        glowShadowColor: Color(hex: 0xFF8A00),
                        textShadowColor: Color(hex: 0xA83C00),
                        photoAsset: "FoodCake",
                        photoTilt: 4.0,
                        action: .filterCategory(.bakery)
                    )

                    brightStudioTile(
                        badgeIcon: "gift.fill",
                        badgeText: FL.t("ฟรี ฿0", "FREE ฿0"),
                        badgeBg: Color(hex: 0xFFF066),
                        badgeForeground: Color(hex: 0x045D3A),
                        title: FL.t("มื้อฟรีแบ่งปัน", "Free Meals"),
                        subtitle: FL.t("จองฟรี รับด้วย QR", "Book & scan QR"),
                        bgTop: Color(hex: 0x00B873),
                        bgMid: Color(hex: 0x06C6A8),
                        bgBottom: Color(hex: 0x18CBE0),
                        glowShadowColor: Color(hex: 0x06B6D4),
                        textShadowColor: Color(hex: 0x045D3A),
                        photoAsset: "FoodMangoStickyRice",
                        photoTilt: -4.0,
                        action: .filterFreeMeals
                    )
                }
                .frame(maxWidth: .infinity)
            }
            .frame(height: 214)

            // FULL-WIDTH RADIANT TROPICAL ECO-PERK RIBBON (BYOC -฿10)
            byocWideFeatureCard
        }
    }

    private var tallFlashHeroCard: some View {
        Button {
            FoodLoopHaptics.mediumTap()
            onAction(.filterFlashDeals)
        } label: {
            ZStack(alignment: .topLeading) {
                // Full-bleed sunlit coral-tangerine vertical studio food hero (bright rays + sizzling Pad Krapow!)
                Image("PromoAdFlashBento")
                    .resizable()
                    .scaledToFill()
                    .frame(minWidth: 0, maxWidth: .infinity, minHeight: 214, maxHeight: 214)
                    .clipped()

                // Luminous coral-tangerine top readability glow (ZERO dark maroon!)
                LinearGradient(
                    stops: [
                        .init(color: Color(hex: 0xFF3A24).opacity(0.68), location: 0.0),
                        .init(color: Color(hex: 0xFF6B1A).opacity(0.32), location: 0.34),
                        .init(color: .clear, location: 0.56)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                // Soft warm bottom sunset glaze solely behind the bottom CTA row
                LinearGradient(
                    colors: [.clear, Color(hex: 0xC83C0B).opacity(0.30)],
                    startPoint: .center,
                    endPoint: .bottom
                )

                VStack(alignment: .leading, spacing: 4.5) {
                    // Popping Sunny Lemon-Gold Drop Pill
                    HStack(spacing: 4) {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 9.5, weight: .heavy))
                            .foregroundStyle(Color(hex: 0xE53216))
                        Text(FL.t("รอบเย็น 19:00", "7 PM DROP"))
                            .font(.system(size: 10, weight: .black))
                            .foregroundStyle(Color(hex: 0x9A1C00))
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(
                        LinearGradient(
                            colors: [Color(hex: 0xFFF37A), Color(hex: 0xFFD43B)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(Color.white.opacity(0.75), lineWidth: 1))
                    .shadow(color: Color(hex: 0xB82500).opacity(0.24), radius: 4, y: 2)

                    Text(FL.t("ลดครึ่งราคา", "50% Off"))
                        .flScaledFont(size: 22, weight: .black, design: .rounded, maxSize: 27)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.80)
                        .shadow(color: Color(hex: 0xA82000).opacity(0.45), radius: 3.5, y: 1.5)

                    Text(FL.t("ข้าวร้อน & เบนโตะก่อนปิด", "Hot plates before close"))
                        .flSingleLineMeta(size: 11, weight: .bold, minScale: 0.80)
                        .foregroundStyle(Color.white.opacity(0.96))
                        .shadow(color: Color(hex: 0xA82000).opacity(0.35), radius: 2, y: 1)

                    Spacer()

                    HStack {
                        Text(FL.t("ดูดีลเลย", "Explore"))
                            .font(.system(size: 10.5, weight: .black))
                            .foregroundStyle(Color(hex: 0xE53216))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 5.5)
                            .background(Color.white)
                            .clipShape(Capsule())
                            .shadow(color: Color(hex: 0xB82500).opacity(0.26), radius: 5, y: 2)

                        Spacer()

                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 10.5, weight: .black))
                            .foregroundStyle(.white)
                            .frame(width: 27, height: 27)
                            .background(Color(hex: 0xFF5A1F).opacity(0.75))
                            .background(.ultraThinMaterial)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(Color.white.opacity(0.70), lineWidth: 1.2))
                            .shadow(color: Color(hex: 0xB82500).opacity(0.24), radius: 4, y: 2)
                    }
                }
                .padding(12)
            }
            .frame(height: 214)
            .clipShape(RoundedRectangle(cornerRadius: 21, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 21, style: .continuous)
                    .stroke(Color(hex: 0xFFE58F).opacity(0.65), lineWidth: 1.3)
            )
            .shadow(color: Color(hex: 0xFF5722).opacity(0.28), radius: 12, y: 5)
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(FL.t("รอบเย็น 19:00 ลดครึ่งราคา ข้าวร้อนและเบนโตะก่อนปิดร้าน", "7 PM Drop, 50% off hot plates before close"))
        .accessibilityHint(FL.t("แตะเพื่อดูดีลลดครึ่งราคา", "Double tap to explore flash deals"))
    }

    private func brightStudioTile(
        badgeIcon: String,
        badgeText: String,
        badgeBg: Color,
        badgeForeground: Color,
        title: String,
        subtitle: String,
        bgTop: Color,
        bgMid: Color,
        bgBottom: Color,
        glowShadowColor: Color,
        textShadowColor: Color,
        photoAsset: String,
        photoTilt: Double,
        action: SponsoredBannerAction
    ) -> some View {
        Button {
            FoodLoopHaptics.lightTap()
            onAction(action)
        } label: {
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 3.5) {
                        Image(systemName: badgeIcon)
                            .font(.system(size: 8.5, weight: .heavy))
                        Text(badgeText)
                            .font(.system(size: 9.5, weight: .black))
                    }
                    .foregroundStyle(badgeForeground)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(badgeBg)
                    .clipShape(Capsule())
                    .shadow(color: textShadowColor.opacity(0.18), radius: 3, y: 1)

                    Spacer(minLength: 2)

                    Text(title)
                        .flSingleLineCardTitle(size: 14.5, weight: .black, minScale: 0.78)
                        .foregroundStyle(.white)
                        .shadow(color: textShadowColor.opacity(0.38), radius: 2.5, y: 1)
                    Text(subtitle)
                        .flSingleLineMeta(size: 10.5, weight: .bold, minScale: 0.78)
                        .foregroundStyle(Color.white.opacity(0.95))
                        .shadow(color: textShadowColor.opacity(0.28), radius: 2, y: 1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                // Crisp glossy un-dimmed photo pop-out framed in bright white with playful tilt
                Image(photoAsset)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 65, height: 69)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Color.white, lineWidth: 2.8)
                    )
                    .rotationEffect(.degrees(photoTilt))
                    .shadow(color: textShadowColor.opacity(0.32), radius: 7, y: 3)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 10)
            .frame(height: 102)
            .background(
                ZStack {
                    LinearGradient(
                        colors: [bgTop, bgMid, bgBottom],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )

                    // Radiant sunlit bloom behind the floating food pop-out
                    Circle()
                        .fill(Color.white.opacity(0.38))
                        .frame(width: 96, height: 96)
                        .blur(radius: 16)
                        .offset(x: 56, y: 6)

                    // Playful subtle pop-art diagonal sheen ray
                    LinearGradient(
                        colors: [Color.white.opacity(0.20), .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 44)
                    .offset(y: -34)
                }
                .clipped()
            )
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Color.white.opacity(0.45), lineWidth: 1.2)
            )
            .shadow(color: glowShadowColor.opacity(0.28), radius: 10, y: 4)
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(badgeText), \(title), \(subtitle)")
        .accessibilityHint(FL.t("แตะเพื่อกรองเมนูหมวดนี้", "Double tap to filter this offer"))
    }

    private var byocWideFeatureCard: some View {
        Button {
            FoodLoopHaptics.lightTap()
            onAction(.openCouponVault)
        } label: {
            ZStack(alignment: .leading) {
                Image("PromoAdPromptPay")
                    .resizable()
                    .scaledToFill()
                    .frame(height: 78)
                    .frame(maxWidth: .infinity)
                    .clipped()

                // Bright luminous tropical emerald-to-turquoise horizontal wash (ZERO dark black scrim!)
                LinearGradient(
                    stops: [
                        .init(color: Color(hex: 0x00A86B).opacity(0.95), location: 0.0),
                        .init(color: Color(hex: 0x00BFA5).opacity(0.88), location: 0.60),
                        .init(color: Color(hex: 0x06C6D8).opacity(0.38), location: 0.80),
                        .init(color: Color(hex: 0x06C6D8).opacity(0.08), location: 1.0)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )

                HStack(spacing: 11) {
                    ZStack {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [Color(hex: 0xFFF066), Color(hex: 0xFF9F1C)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 44, height: 44)
                            .overlay(Circle().stroke(Color.white.opacity(0.75), lineWidth: 1.4))
                            .shadow(color: Color(hex: 0x007A55).opacity(0.28), radius: 6, y: 2)
                        Image(systemName: "leaf.arrow.triangle.circlepath")
                            .font(.system(size: 18, weight: .black))
                            .foregroundStyle(.white)
                            .shadow(color: Color(hex: 0xB85600).opacity(0.35), radius: 2, y: 1)
                    }

                    VStack(alignment: .leading, spacing: 2.5) {
                        HStack(spacing: 5.5) {
                            Text(FL.t("พกกล่องมาเอง", "ECO BYOC"))
                                .font(.system(size: 9.5, weight: .black))
                                .foregroundStyle(Color(hex: 0x045D3A))
                                .padding(.horizontal, 7.5)
                                .padding(.vertical, 2.5)
                                .background(Color(hex: 0xFFF066))
                                .clipShape(Capsule())
                            Text(FL.t("ลดเพิ่ม ฿10 ทันที!", "Extra ฿10 Off!"))
                                .flSingleLineCardTitle(size: 14.5, weight: .black, minScale: 0.82)
                                .foregroundStyle(.white)
                                .shadow(color: Color(hex: 0x006647).opacity(0.35), radius: 2, y: 1)
                        }
                        Text(FL.t("ใช้โค้ด BYOC10 · ช่วยลดพลาสติกไปด้วยกัน", "Code BYOC10 · Skip single-use plastic"))
                            .flSingleLineMeta(size: 10.5, weight: .bold, minScale: 0.80)
                            .foregroundStyle(Color.white.opacity(0.96))
                            .shadow(color: Color(hex: 0x006647).opacity(0.28), radius: 2, y: 1)
                    }

                    Spacer(minLength: 4)

                    Text(FL.t("เก็บโค้ด", "Claim"))
                        .font(.system(size: 11.5, weight: .black))
                        .foregroundStyle(Color(hex: 0x008A5E))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Color.white)
                        .clipShape(Capsule())
                        .shadow(color: Color(hex: 0x006647).opacity(0.24), radius: 5, y: 2)
                        .fixedSize()
                }
                .padding(.horizontal, 13)
            }
            .frame(height: 78)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Color.white.opacity(0.45), lineWidth: 1.2)
            )
            .shadow(color: Color(hex: 0x00B87C).opacity(0.28), radius: 11, y: 4)
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(FL.t("พกกล่องมาเอง ลดเพิ่ม 10 บาท ใช้โค้ด BYOC10", "Bring your own container for an extra 10 baht off with code BYOC10"))
        .accessibilityHint(FL.t("แตะเพื่อเปิดกระเป๋าคูปองและเก็บโค้ด", "Double tap to open coupon wallet and claim"))
    }
}

// MARK: - 3. Full-Bleed Art-Directed Sponsored Partner Ads Carousel

public struct DiscoverSponsoredPartnerAdsStrip: View {
    let onAction: (SponsoredBannerAction) -> Void

    public init(onAction: @escaping (SponsoredBannerAction) -> Void) {
        self.onAction = onAction
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                HStack(spacing: 6) {
                    Image(systemName: "megaphone.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(FoodLoopColors.coralFlash)
                    Text(FL.t("ดีลพิเศษจากพาร์ทเนอร์", "Featured Partner Picks"))
                        .flSingleLineHeading(size: 17, weight: .bold)
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                }
                Spacer()
                Text(FL.t("แนะนำสำหรับคุณ", "Picked for you"))
                    .flSingleLineMeta(size: 11.5, weight: .medium)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(FoodLoopPartnerAdCatalog.sponsoredCards) { ad in
                        sponsoredAdCard(ad)
                    }
                }
                .padding(.vertical, 3)
            }
        }
    }

    private func badgeAndCtaInk(for ad: SponsoredPartnerAd) -> Color {
        switch ad.id {
        case "ad_samyan_butterbake": return Color(hex: 0xB84200)
        case "ad_promptpay_zero_fee": return Color(hex: 0x046854)
        case "ad_night_happy_hour": return Color(hex: 0xC4220B)
        default: return Color(hex: 0x04683F)
        }
    }

    private func sponsoredAdCard(_ ad: SponsoredPartnerAd) -> some View {
        let primary = Color(hex: ad.primaryHex)
        let accent = Color(hex: ad.accentHex)
        let crispInk = badgeAndCtaInk(for: ad)

        return Button {
            FoodLoopHaptics.mediumTap()
            onAction(ad.action)
        } label: {
            ZStack(alignment: .leading) {
                // Full-bleed custom commercial banner artwork!
                Image(ad.bannerArtAssetName)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 320, height: 156)
                    .clipped()

                // Luminous left readability gradient letting our bright sunlit artwork shine vibrantly on the right!
                LinearGradient(
                    stops: [
                        .init(color: primary.opacity(0.88), location: 0.0),
                        .init(color: primary.opacity(0.66), location: 0.45),
                        .init(color: primary.opacity(0.08), location: 0.70),
                        .init(color: .clear, location: 1.0)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 5) {
                        Text(ad.tag)
                            .font(.system(size: 9.5, weight: .black))
                            .foregroundStyle(crispInk)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2.5)
                            .background(accent)
                            .clipShape(Capsule())

                        Text(ad.brand)
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(Color.white.opacity(0.96))
                            .lineLimit(1)
                            .shadow(color: primary.opacity(0.45), radius: 2, y: 1)
                    }

                    Text(ad.headline)
                        .flScaledFont(size: 15.5, weight: .black, maxSize: 19)
                        .foregroundStyle(.white)
                        .lineSpacing(1.5)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .shadow(color: Color.black.opacity(0.22), radius: 3, y: 1)

                    Text(ad.detail)
                        .flScaledFont(size: 10.5, weight: .bold, maxSize: 13.5)
                        .foregroundStyle(Color.white.opacity(0.95))
                        .lineLimit(1)
                        .shadow(color: Color.black.opacity(0.16), radius: 2, y: 1)

                    Spacer(minLength: 4)

                    HStack(spacing: 4) {
                        Text(ad.cta)
                            .font(.system(size: 11.5, weight: .black))
                        Image(systemName: "arrow.right")
                            .font(.system(size: 10, weight: .black))
                    }
                    .foregroundStyle(crispInk)
                    .padding(.horizontal, 12.5)
                    .padding(.vertical, 6.5)
                    .background(Color.white)
                    .clipShape(Capsule())
                    .shadow(color: Color.black.opacity(0.16), radius: 5, y: 2)
                }
                .frame(width: 212, alignment: .leading)
                .padding(14)
            }
            .frame(width: 320, height: 156)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(Color.white.opacity(0.42), lineWidth: 1.2)
            )
            .shadow(color: primary.opacity(0.28), radius: 12, y: 5)
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(ad.brand), \(ad.headline.replacingOccurrences(of: "\n", with: " ")), \(ad.detail)")
        .accessibilityHint(ad.cta)
    }
}

// MARK: - 4. Full-Bleed Editorial Lifestyle Referral Banner

public struct DiscoverReferralAdBanner: View {
    let onTapInvite: () -> Void

    public init(onTapInvite: @escaping () -> Void) {
        self.onTapInvite = onTapInvite
    }

    public var body: some View {
        Button {
            FoodLoopHaptics.mediumTap()
            onTapInvite()
        } label: {
            ZStack(alignment: .leading) {
                Image("PromoAdInviteFriends")
                    .resizable()
                    .scaledToFill()
                    .frame(height: 158)
                    .frame(maxWidth: .infinity)
                    .clipped()

                LinearGradient(
                    stops: [
                        .init(color: Color(hex: 0x00A86B).opacity(0.90), location: 0.0),
                        .init(color: Color(hex: 0x0EC983).opacity(0.74), location: 0.44),
                        .init(color: Color(hex: 0x20DE9A).opacity(0.12), location: 0.68),
                        .init(color: .clear, location: 1.0)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 5) {
                        Image(systemName: "person.2.fill")
                            .font(.system(size: 9.5, weight: .heavy))
                        Text(FL.t("ชวนเพื่อนรับสิทธิ์พิเศษ", "INVITE & SAVE"))
                            .font(.system(size: 9.5, weight: .black))
                            .tracking(0.4)
                    }
                    .foregroundStyle(Color(hex: 0x045D3A))
                    .padding(.horizontal, 9.5)
                    .padding(.vertical, 3.5)
                    .background(Color(hex: 0xFFF066))
                    .clipShape(Capsule())
                    .shadow(color: Color(hex: 0x006647).opacity(0.20), radius: 3, y: 1)

                    Text(FL.t("ชวนเพื่อนมาอิ่มคุ้ม\nรับโค้ด ฿30 ทั้งคู่!", "Invite a Friend,\nBoth Get ฿30 Off!"))
                        .flScaledFont(size: 17, weight: .black, maxSize: 21)
                        .foregroundStyle(.white)
                        .lineSpacing(1.5)
                        .shadow(color: Color(hex: 0x006647).opacity(0.35), radius: 3, y: 1.5)

                    Spacer(minLength: 2)

                    HStack(spacing: 5) {
                        Text(FL.t("ชวนเลย · LOOPBKK30", "Invite · LOOPBKK30"))
                            .font(.system(size: 11.5, weight: .black))
                        Image(systemName: "arrow.right")
                            .font(.system(size: 10, weight: .black))
                    }
                    .foregroundStyle(Color(hex: 0x045D3A))
                    .padding(.horizontal, 13)
                    .padding(.vertical, 6.5)
                    .background(
                        LinearGradient(
                            colors: [Color(hex: 0xFFF480), Color(hex: 0xFFD036)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(Color.white.opacity(0.75), lineWidth: 1))
                    .shadow(color: Color(hex: 0x006647).opacity(0.22), radius: 5, y: 2)
                }
                .padding(16)
            }
            .frame(height: 158)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(Color.white.opacity(0.45), lineWidth: 1.2)
            )
            .shadow(color: Color(hex: 0x00B87C).opacity(0.28), radius: 12, y: 5)
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(FL.t("ชวนเพื่อนมาอิ่มคุ้ม รับโค้ดลด 30 บาททั้งคู่ รหัส LOOPBKK30", "Invite a friend, both get 30 baht off with code LOOPBKK30"))
        .accessibilityHint(FL.t("แตะเพื่อเปิดหน้าแชร์รหัสชวนเพื่อน", "Double tap to share your invite code"))
    }
}

// MARK: - 5. Merchant Partner Recruitment Editorial Banner

public struct DiscoverMerchantRecruitmentBanner: View {
    let onTapLearnMore: () -> Void

    public init(onTapLearnMore: @escaping () -> Void) {
        self.onTapLearnMore = onTapLearnMore
    }

    public var body: some View {
        Button {
            FoodLoopHaptics.lightTap()
            onTapLearnMore()
        } label: {
            HStack(spacing: 13) {
                ZStack {
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(FoodLoopColors.cream)
                        .frame(width: 52, height: 52)
                    Image(systemName: "storefront.fill")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(FoodLoopColors.accentDeep)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(FL.t("สำหรับเจ้าของร้าน", "FOR CAFÉS & KITCHENS"))
                        .font(.system(size: 9.5, weight: .heavy))
                        .foregroundStyle(FoodLoopColors.accentDeep)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(FoodLoopColors.cream)
                        .clipShape(Capsule())
                    Text(FL.t("มีร้านอาหารหรือคาเฟ่ใน กทม. ไหม?", "Run a café or kitchen in Bangkok?"))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                    Text(FL.t("เปลี่ยนของอร่อยก่อนปิดร้านเป็นรายได้เพิ่ม ลงขายไวใน 10 วินาที", "Turn closing-hour extras into extra income — list in 10 seconds"))
                        .font(.caption2)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right.circle.fill")
                    .font(.title3)
                    .foregroundStyle(FoodLoopColors.forest)
            }
            .padding(14)
            .background(FoodLoopColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(FoodLoopColors.marigold.opacity(0.32), lineWidth: 1.2)
            )
            .shadow(color: FoodLoopColors.forestDeep.opacity(0.06), radius: 10, y: 4)
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.98, enableHaptic: false))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(FL.t("สำหรับเจ้าของร้าน มีร้านอาหารหรือคาเฟ่ในกรุงเทพฯ ไหม เปลี่ยนของอร่อยก่อนปิดร้านเป็นรายได้เพิ่ม", "For cafés and kitchens: turn closing-hour extras into extra income"))
        .accessibilityHint(FL.t("แตะเพื่อดูข้อมูลการเข้าร่วมเป็นร้านค้าพันธมิตร", "Double tap to learn about joining as a partner store"))
    }
}

// MARK: - 6. Interactive Invite Friends & Referral Share Sheet

public struct FoodLoopReferralInviteSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var copiedCode: Bool = false
    private let referralCode = "LOOPBKK30"

    public init() {}

    public var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                ZStack {
                    Circle()
                        .fill(FoodLoopColors.cream)
                        .frame(width: 74, height: 74)
                    Image(systemName: "gift.fill")
                        .font(.system(size: 32, weight: .bold))
                        .foregroundStyle(FoodLoopColors.accentDeep)
                }
                .padding(.top, 6)

                VStack(spacing: 6) {
                    Text(FL.t("ชวนเพื่อนมาอิ่มคุ้มด้วยกัน!", "Share Good Food with Friends"))
                        .font(.title3.weight(.heavy))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                    Text(
                        FL.t(
                            "ส่งโค้ดให้เพื่อนใช้สั่งมื้อแรกใน FoodLoop เพื่อนได้ลดทันที ฿30 และคุณก็รับโค้ด ฿30 ด้วยเหมือนกัน!",
                            "Send this code for a friend's first FoodLoop pickup — they get ฿30 off and you unlock ฿30 too!"
                        )
                    )
                    .font(.subheadline)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                }

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(FL.t("โค้ดชวนเพื่อนของคุณ", "Your Invite Code"))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                        Text(referralCode)
                            .font(.title2.weight(.black).monospaced())
                            .foregroundStyle(FoodLoopColors.forest)
                    }
                    Spacer()
                    Button {
                        UIPasteboard.general.string = referralCode
                        FoodLoopHaptics.successBurst()
                        withAnimation(FoodLoopSpring.snappy) {
                            copiedCode = true
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: copiedCode ? "checkmark" : "doc.on.doc.fill")
                            Text(copiedCode ? FL.t("คัดลอกแล้ว!", "Copied!") : FL.t("คัดลอกโค้ด", "Copy"))
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(copiedCode ? FoodLoopColors.leaf : FoodLoopColors.forest)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
                }
                .padding(16)
                .foodLoopCard()

                ShareLink(
                    item: FL.t(
                        "มาลอง FoodLoop กัน! แอปดีลอาหารและเบเกอรี่ก่อนปิดร้านทั่วกรุงเทพฯ ลดสูงสุด 60% ใช้โค้ด \(referralCode) ลดเพิ่มอีก ฿30 เลย 🌿🥐",
                        "Try FoodLoop in Bangkok! Grab fresh pastries & meals before closing at up to 60% off. Use my code \(referralCode) for ฿30 off your first order! 🌿🥐"
                    )
                ) {
                    HStack(spacing: 8) {
                        Image(systemName: "square.and.arrow.up.fill")
                        Text(FL.t("ส่งคำชวนให้เพื่อนเลย", "Send Invite Link"))
                            .font(.headline.weight(.bold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(FoodLoopColors.emeraldSignatureGradient)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .shadow(color: FoodLoopColors.forest.opacity(0.25), radius: 10, y: 4)
                }

                Spacer()
            }
            .padding(20)
            .background(FoodLoopColors.canvas.ignoresSafeArea())
            .navigationTitle(FL.t("ชวนเพื่อนรับส่วนลด", "Invite Friends"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(FL.t("ปิด", "Done")) { dismiss() }
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(FoodLoopColors.forest)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - 7. User-Friendly Unified Smart Filter & Dietary Sheet

public struct DiscoverSmartFilterSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var viewModel: DiscoveryViewModel
    let matchingCount: Int
    let onRequestLocation: () -> Void

    public init(
        viewModel: DiscoveryViewModel,
        matchingCount: Int,
        onRequestLocation: @escaping () -> Void
    ) {
        self.viewModel = viewModel
        self.matchingCount = matchingCount
        self.onRequestLocation = onRequestLocation
    }

    private var hasAnyFilter: Bool {
        viewModel.filter.priceMode != nil
            || viewModel.filter.category != nil
            || !viewModel.selectedDietaryTags.isEmpty
            || viewModel.sortOption != .endingSoon
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // 1. Price Preference
                    filterSection(title: FL.t("รูปแบบราคา", "Price & Deals"), icon: "tag.fill") {
                        HStack(spacing: 8) {
                            priceChoiceChip(label: FL.t("ทั้งหมด", "All"), mode: nil)
                            priceChoiceChip(label: FL.t("มื้อฟรี ฿0", "Free ฿0"), mode: .free)
                            priceChoiceChip(label: FL.t("ลดราคาพิเศษ", "Discounted"), mode: .discounted)
                        }
                    }

                    // 2. Sort Order
                    filterSection(title: FL.t("เรียงลำดับเมนู", "Sort By"), icon: "arrow.up.arrow.down") {
                        HStack(spacing: 8) {
                            ForEach(DiscoverySortOption.allCases) { opt in
                                let selected = viewModel.sortOption == opt
                                Button {
                                    FoodLoopHaptics.selectionTick()
                                    withAnimation(FoodLoopSpring.snappy) {
                                        viewModel.sortOption = opt
                                        viewModel.filter.nearbyOnly = (opt == .nearest)
                                        if opt == .nearest { onRequestLocation() }
                                    }
                                } label: {
                                    Text(opt.localizedTitle)
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(selected ? .white : FoodLoopColors.inkPrimary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 10)
                                        .background(selected ? FoodLoopColors.forest : Color.white)
                                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .stroke(selected ? Color.clear : FoodLoopColors.border, lineWidth: 1)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // 3. Dietary & Religious Preferences
                    filterSection(title: FL.t("อาหารเฉพาะทาง & ความปลอดภัย", "Dietary & Preferences"), icon: "checkmark.shield.fill") {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                            ForEach(DietaryTag.allCases) { tag in
                                let chosen = viewModel.selectedDietaryTags.contains(tag)
                                Button {
                                    FoodLoopHaptics.selectionTick()
                                    withAnimation(FoodLoopSpring.snappy) {
                                        if chosen {
                                            viewModel.selectedDietaryTags.remove(tag)
                                        } else {
                                            viewModel.selectedDietaryTags.insert(tag)
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: tag.systemImage)
                                            .font(.caption.weight(.bold))
                                        Text(tag.localizedTitle)
                                            .font(.caption.weight(.bold))
                                            .lineLimit(1)
                                        Spacer()
                                        if chosen {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.caption)
                                        }
                                    }
                                    .foregroundStyle(chosen ? .white : FoodLoopColors.inkPrimary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 10)
                                    .background(chosen ? FoodLoopColors.forest : Color.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(chosen ? Color.clear : FoodLoopColors.border, lineWidth: 1)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // 4. Category
                    filterSection(title: FL.t("หมวดหมู่อาหาร", "Food Category"), icon: "fork.knife") {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                            categoryChoiceTile(label: FL.t("ทุกหมวดหมู่", "All Food"), icon: "sparkles", category: nil)
                            ForEach(FoodCategory.allCases) { cat in
                                categoryChoiceTile(label: FL.category(cat), icon: cat.systemImage, category: cat)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(FoodLoopColors.canvas.ignoresSafeArea())
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 10) {
                    if hasAnyFilter {
                        Button {
                            FoodLoopHaptics.lightTap()
                            withAnimation(FoodLoopSpring.snappy) {
                                viewModel.filter.priceMode = nil
                                viewModel.filter.category = nil
                                viewModel.selectedDietaryTags.removeAll()
                                viewModel.sortOption = .endingSoon
                                viewModel.filter.nearbyOnly = false
                            }
                        } label: {
                            Text(FL.t("ล้างทั้งหมด", "Reset"))
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(FoodLoopColors.inkSecondary)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 14)
                                .background(FoodLoopColors.surface)
                                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 15).stroke(FoodLoopColors.border, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        FoodLoopHaptics.mediumTap()
                        dismiss()
                    } label: {
                        Text(FL.t("ดู \(matchingCount) เมนูที่ตรงใจ", "Show \(matchingCount) Matching Meals"))
                            .font(.subheadline.weight(.heavy))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(FoodLoopColors.emeraldSignatureGradient)
                            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                            .shadow(color: FoodLoopColors.forest.opacity(0.24), radius: 8, y: 4)
                    }
                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(FoodLoopColors.canvas.opacity(0.96))
                .overlay(alignment: .top) { Divider() }
            }
            .navigationTitle(FL.t("ตัวกรองค้นหาเมนู", "Filter & Sort"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(FL.t("เสร็จสิ้น", "Done")) { dismiss() }
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(FoodLoopColors.forest)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func filterSection<Content: View>(title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(FoodLoopColors.forest)
                Text(title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(FoodLoopColors.inkPrimary)
            }
            content()
        }
    }

    private func priceChoiceChip(label: String, mode: PriceMode?) -> some View {
        let selected = viewModel.filter.priceMode == mode
        return Button {
            FoodLoopHaptics.selectionTick()
            withAnimation(FoodLoopSpring.snappy) {
                viewModel.filter.priceMode = mode
            }
        } label: {
            Text(label)
                .font(.caption.weight(.bold))
                .foregroundStyle(selected ? .white : FoodLoopColors.inkPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(selected ? FoodLoopColors.forest : Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(selected ? Color.clear : FoodLoopColors.border, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private func categoryChoiceTile(label: String, icon: String, category: FoodCategory?) -> some View {
        let selected = viewModel.filter.category == category
        return Button {
            FoodLoopHaptics.selectionTick()
            withAnimation(FoodLoopSpring.snappy) {
                viewModel.filter.category = category
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.caption.weight(.bold))
                Text(label)
                    .font(.caption.weight(.bold))
                    .lineLimit(1)
                Spacer()
            }
            .foregroundStyle(selected ? .white : FoodLoopColors.inkPrimary)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(selected ? FoodLoopColors.forest : Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(selected ? Color.clear : FoodLoopColors.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}
