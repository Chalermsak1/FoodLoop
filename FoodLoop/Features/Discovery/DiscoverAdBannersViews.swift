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
            primaryHex: 0x6F3310,
            accentHex: 0xFFE8A3,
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
            primaryHex: 0x0A3552,
            accentHex: 0x93F5C5,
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
            primaryHex: 0xA32917,
            accentHex: 0xFFE599,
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
            primaryHex: 0x0D4D2E,
            accentHex: 0xFDE68A,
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
                .background(FoodLoopColors.flashDealGradient)
                .clipShape(Capsule())
                .fixedSize()

                Text(FL.t(currentItem.textTh, currentItem.textEn))
                    .flSingleLineMeta(size: 11.5, weight: .semibold, minScale: 0.82)
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                    .id(activeIndex)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))

                Spacer(minLength: 2)

                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(FoodLoopColors.accentDeep)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 8.5)
            .background(
                LinearGradient(
                    colors: [FoodLoopColors.cream, Color(hex: 0xFFF9EE)],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(FoodLoopColors.marigold.opacity(0.32), lineWidth: 1)
            )
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.98, enableHaptic: false))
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
            // Editorial Section Header + Live Glow Pill
            HStack(alignment: .center, spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(FoodLoopColors.coralFlash)
                Text(FL.t("โปรเด็ดน่ากดวันนี้", "Today's Hot Picks"))
                    .flSingleLineHeading(size: 17.5, weight: .heavy)
                    .foregroundStyle(FoodLoopColors.inkPrimary)

                Spacer()

                HStack(spacing: 4) {
                    Circle()
                        .fill(FoodLoopColors.coralFlash)
                        .frame(width: 6, height: 6)
                    Text(FL.t("อัปเดตสด", "LIVE NOW"))
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(FoodLoopColors.coralFlash)
                }
                .padding(.horizontal, 8.5)
                .padding(.vertical, 3.5)
                .background(FoodLoopColors.coralSurface)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(FoodLoopColors.coralFlash.opacity(0.22), lineWidth: 1))
            }

            // Asymmetric Studio Bento: Tall Vivid Left Hero + 2 Bright Contrasting Right Cards
            HStack(spacing: 10) {
                // LEFT TALL HERO CARD: Evening 7 PM Half-Price Drop (100% vivid un-dimmed studio dish!)
                tallFlashHeroCard
                    .frame(maxWidth: .infinity)

                // RIGHT STACK: Two Bright Light-Mode Studio Cards with Crisp Tilted Photo Pop-Outs
                VStack(spacing: 10) {
                    brightStudioTile(
                        badgeIcon: "cup.and.saucer.fill",
                        badgeText: FL.t("สายคาเฟ่", "CAFÉ"),
                        badgeBg: Color(hex: 0xB45309),
                        title: FL.t("เบเกอรี่เริ่ม ฿35", "Bakery ฿35"),
                        subtitle: FL.t("เค้ก ครัวซองต์ มัทฉะ", "Cakes & matcha"),
                        bgTop: Color(hex: 0xFFF8EB),
                        bgBottom: Color(hex: 0xFDE5BA),
                        borderColor: Color(hex: 0xF59E0B).opacity(0.35),
                        titleColor: Color(hex: 0x4A2206),
                        subtitleColor: Color(hex: 0x854D1A),
                        photoAsset: "FoodCake",
                        photoTilt: 3.5,
                        action: .filterCategory(.bakery)
                    )

                    brightStudioTile(
                        badgeIcon: "gift.fill",
                        badgeText: FL.t("ฟรี ฿0", "FREE ฿0"),
                        badgeBg: FoodLoopColors.forest,
                        title: FL.t("มื้อฟรีแบ่งปัน", "Free Meals"),
                        subtitle: FL.t("จองฟรี รับด้วย QR", "Book & scan QR"),
                        bgTop: Color(hex: 0xECFCF2),
                        bgBottom: Color(hex: 0xC8F3D9),
                        borderColor: FoodLoopColors.leaf.opacity(0.36),
                        titleColor: FoodLoopColors.forestDeep,
                        subtitleColor: FoodLoopColors.forest,
                        photoAsset: "FoodMangoStickyRice",
                        photoTilt: -3.5,
                        action: .filterFreeMeals
                    )
                }
                .frame(maxWidth: .infinity)
            }
            .frame(height: 214)

            // FULL-WIDTH GLEAMING BOTTOM ECO-PERK RIBBON (BYOC -฿10)
            byocWideFeatureCard
        }
    }

    private var tallFlashHeroCard: some View {
        Button {
            FoodLoopHaptics.mediumTap()
            onAction(.filterFlashDeals)
        } label: {
            ZStack(alignment: .topLeading) {
                // Full-bleed crystal-clear studio food photography (top negative space + vivid Pad Krapow below!)
                Image("QuickTileHotDeals")
                    .resizable()
                    .scaledToFill()
                    .frame(minWidth: 0, maxWidth: .infinity, minHeight: 214, maxHeight: 214)
                    .clipped()

                // Whisper-soft top-only gradient so the ruby background reads richly while the food stays 100% vibrant!
                LinearGradient(
                    stops: [
                        .init(color: Color(hex: 0x7A160B).opacity(0.86), location: 0.0),
                        .init(color: Color(hex: 0x9E2111).opacity(0.55), location: 0.36),
                        .init(color: .clear, location: 0.62)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                // Subtle bottom-left vignette only behind the floating CTA arrow
                LinearGradient(
                    colors: [.clear, Color.black.opacity(0.32)],
                    startPoint: .center,
                    endPoint: .bottom
                )

                VStack(alignment: .leading, spacing: 5) {
                    // Luminous Sunset Pill
                    HStack(spacing: 4) {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(Color(hex: 0xFFE57A))
                        Text(FL.t("รอบเย็น 19:00", "7 PM DROP"))
                            .font(.system(size: 10, weight: .heavy))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 8.5)
                    .padding(.vertical, 4)
                    .background(FoodLoopColors.flashDealGradient)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(Color.white.opacity(0.32), lineWidth: 1))
                    .shadow(color: Color.black.opacity(0.18), radius: 4, y: 2)

                    Text(FL.t("ลดครึ่งราคา", "50% Off"))
                        .font(.system(size: 21, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                        .shadow(color: .black.opacity(0.28), radius: 3, y: 1.5)

                    Text(FL.t("ข้าวร้อน & เบนโตะก่อนปิด", "Hot plates before close"))
                        .flSingleLineMeta(size: 11, weight: .semibold, minScale: 0.80)
                        .foregroundStyle(Color(hex: 0xFFEBC2))

                    Spacer()

                    HStack {
                        Text(FL.t("ดูดีลเลย", "Explore"))
                            .font(.system(size: 10.5, weight: .heavy))
                            .foregroundStyle(Color(hex: 0x8A1C0E))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.white.opacity(0.95))
                            .clipShape(Capsule())
                            .shadow(color: .black.opacity(0.20), radius: 4, y: 2)

                        Spacer()

                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 10.5, weight: .heavy))
                            .foregroundStyle(.white)
                            .frame(width: 26, height: 26)
                            .background(Color.black.opacity(0.35))
                            .background(.ultraThinMaterial)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(Color.white.opacity(0.35), lineWidth: 1))
                    }
                }
                .padding(12)
            }
            .frame(height: 214)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Color(hex: 0xFFCE73).opacity(0.45), lineWidth: 1.2)
            )
            .shadow(color: Color(hex: 0x8F1D0E).opacity(0.22), radius: 11, y: 5)
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))
    }

    private func brightStudioTile(
        badgeIcon: String,
        badgeText: String,
        badgeBg: Color,
        title: String,
        subtitle: String,
        bgTop: Color,
        bgBottom: Color,
        borderColor: Color,
        titleColor: Color,
        subtitleColor: Color,
        photoAsset: String,
        photoTilt: Double,
        action: SponsoredBannerAction
    ) -> some View {
        Button {
            FoodLoopHaptics.lightTap()
            onAction(action)
        } label: {
            ZStack(alignment: .trailing) {
                LinearGradient(
                    colors: [bgTop, bgBottom],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                // Soft decorative glow behind tilted food photo
                Circle()
                    .fill(Color.white.opacity(0.55))
                    .frame(width: 84, height: 84)
                    .blur(radius: 12)
                    .offset(x: -4, y: 8)

                HStack(spacing: 6) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 3.5) {
                            Image(systemName: badgeIcon)
                                .font(.system(size: 8.5, weight: .bold))
                            Text(badgeText)
                                .font(.system(size: 9.5, weight: .heavy))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 3)
                        .background(badgeBg)
                        .clipShape(Capsule())

                        Spacer(minLength: 2)

                        Text(title)
                            .flSingleLineCardTitle(size: 14, weight: .heavy, minScale: 0.78)
                            .foregroundStyle(titleColor)
                        Text(subtitle)
                            .flSingleLineMeta(size: 10, weight: .semibold, minScale: 0.78)
                            .foregroundStyle(subtitleColor)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    // Crisp UN-DIMMED framed food photo pop-out with tactile Polaroid border & slight playful angle!
                    Image(photoAsset)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 64, height: 68)
                        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .stroke(Color.white, lineWidth: 2.5)
                        )
                        .rotationEffect(.degrees(photoTilt))
                        .shadow(color: badgeBg.opacity(0.24), radius: 6, y: 3)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 10)
            }
            .frame(height: 102)
            .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 19, style: .continuous)
                    .stroke(borderColor, lineWidth: 1.1)
            )
            .shadow(color: badgeBg.opacity(0.11), radius: 8, y: 3)
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))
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
                    .frame(height: 76)
                    .frame(maxWidth: .infinity)
                    .clipped()

                LinearGradient(
                    stops: [
                        .init(color: Color(hex: 0x073D24).opacity(0.95), location: 0.0),
                        .init(color: Color(hex: 0x0B5439).opacity(0.88), location: 0.56),
                        .init(color: Color(hex: 0x0B5439).opacity(0.28), location: 0.80),
                        .init(color: Color(hex: 0x073D24).opacity(0.12), location: 1.0)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )

                HStack(spacing: 11) {
                    ZStack {
                        Circle()
                            .fill(FoodLoopColors.marigoldGoldGradient)
                            .frame(width: 42, height: 42)
                            .shadow(color: FoodLoopColors.marigold.opacity(0.35), radius: 6, y: 2)
                        Image(systemName: "leaf.arrow.triangle.circlepath")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.white)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Text(FL.t("พกกล่องมาเอง", "ECO BYOC"))
                                .font(.system(size: 9.5, weight: .heavy))
                                .foregroundStyle(FoodLoopColors.forestDeep)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Color(hex: 0xFFE57A))
                                .clipShape(Capsule())
                            Text(FL.t("ลดเพิ่ม ฿10 ทันที!", "Extra ฿10 Off!"))
                                .flSingleLineCardTitle(size: 14, weight: .heavy, minScale: 0.82)
                                .foregroundStyle(.white)
                        }
                        Text(FL.t("ใช้โค้ด BYOC10 · ช่วยลดพลาสติกไปด้วยกัน", "Code BYOC10 · Skip single-use plastic"))
                            .flSingleLineMeta(size: 10.5, weight: .medium, minScale: 0.80)
                            .foregroundStyle(Color.white.opacity(0.88))
                    }

                    Spacer(minLength: 4)

                    Text(FL.t("เก็บโค้ด", "Claim"))
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundStyle(FoodLoopColors.forestDeep)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6.5)
                        .background(Color.white)
                        .clipShape(Capsule())
                        .shadow(color: .black.opacity(0.18), radius: 4, y: 2)
                        .fixedSize()
                }
                .padding(.horizontal, 13)
            }
            .frame(height: 76)
            .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 19, style: .continuous)
                    .stroke(Color(hex: 0x86EFAC).opacity(0.35), lineWidth: 1.1)
            )
            .shadow(color: FoodLoopColors.forestDeep.opacity(0.18), radius: 10, y: 4)
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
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

    private func sponsoredAdCard(_ ad: SponsoredPartnerAd) -> some View {
        let primary = Color(hex: ad.primaryHex)
        let accent = Color(hex: ad.accentHex)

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

                // Soft left readability gradient preserving crisp food artwork on the right
                LinearGradient(
                    stops: [
                        .init(color: primary.opacity(0.92), location: 0.0),
                        .init(color: primary.opacity(0.74), location: 0.46),
                        .init(color: primary.opacity(0.10), location: 0.72),
                        .init(color: .clear, location: 1.0)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 5) {
                        Text(ad.tag)
                            .font(.system(size: 9.5, weight: .heavy))
                            .foregroundStyle(primary)
                            .padding(.horizontal, 7.5)
                            .padding(.vertical, 2.5)
                            .background(accent)
                            .clipShape(Capsule())

                        Text(ad.brand)
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(Color.white.opacity(0.92))
                            .lineLimit(1)
                    }

                    Text(ad.headline)
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundStyle(.white)
                        .lineSpacing(1.5)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .shadow(color: .black.opacity(0.25), radius: 3, y: 1)

                    Text(ad.detail)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.88))
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    HStack(spacing: 4) {
                        Text(ad.cta)
                            .font(.system(size: 11.5, weight: .heavy))
                        Image(systemName: "arrow.right")
                            .font(.system(size: 10, weight: .heavy))
                    }
                    .foregroundStyle(primary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.white)
                    .clipShape(Capsule())
                    .shadow(color: .black.opacity(0.16), radius: 4, y: 2)
                }
                .frame(width: 210, alignment: .leading)
                .padding(14)
            }
            .frame(width: 320, height: 156)
            .clipShape(RoundedRectangle(cornerRadius: 21, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 21, style: .continuous)
                    .stroke(Color.white.opacity(0.22), lineWidth: 1)
            )
            .shadow(color: primary.opacity(0.24), radius: 11, y: 5)
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))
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
                        .init(color: FoodLoopColors.forestDeep.opacity(0.95), location: 0.0),
                        .init(color: FoodLoopColors.forest.opacity(0.86), location: 0.45),
                        .init(color: FoodLoopColors.forest.opacity(0.15), location: 0.70),
                        .init(color: .clear, location: 1.0)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 5) {
                        Image(systemName: "person.2.fill")
                            .font(.system(size: 9.5, weight: .bold))
                        Text(FL.t("ชวนเพื่อนรับสิทธิ์พิเศษ", "INVITE & SAVE"))
                            .font(.system(size: 9.5, weight: .heavy))
                            .tracking(0.4)
                    }
                    .foregroundStyle(FoodLoopColors.forestDeep)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3.5)
                    .background(Color(hex: 0xFFE57A))
                    .clipShape(Capsule())

                    Text(FL.t("ชวนเพื่อนมาอิ่มคุ้ม\nรับโค้ด ฿30 ทั้งคู่!", "Invite a Friend,\nBoth Get ฿30 Off!"))
                        .font(.system(size: 16.5, weight: .heavy))
                        .foregroundStyle(.white)
                        .lineSpacing(1.5)
                        .shadow(color: .black.opacity(0.25), radius: 3, y: 1)

                    Spacer(minLength: 2)

                    HStack(spacing: 5) {
                        Text(FL.t("ชวนเลย · LOOPBKK30", "Invite · LOOPBKK30"))
                            .font(.system(size: 11.5, weight: .heavy))
                        Image(systemName: "arrow.right")
                            .font(.system(size: 10, weight: .heavy))
                    }
                    .foregroundStyle(FoodLoopColors.forestDeep)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(FoodLoopColors.marigoldGoldGradient)
                    .clipShape(Capsule())
                    .shadow(color: .black.opacity(0.18), radius: 4, y: 2)
                }
                .padding(16)
            }
            .frame(height: 158)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(Color.white.opacity(0.22), lineWidth: 1)
            )
            .shadow(color: FoodLoopColors.forestDeep.opacity(0.22), radius: 12, y: 5)
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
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
