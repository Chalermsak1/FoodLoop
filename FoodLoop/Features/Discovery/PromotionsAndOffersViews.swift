import SwiftUI

// MARK: - Bespoke Commercial Campaign Graphic Primitives

/// Print-grade 8-point contoured display text (matches bold white-stroked Thai commercial ad lettering).
private struct OutlinedCampaignText: View {
    let text: String
    let font: Font
    let fillColor: Color
    let strokeColor: Color
    let strokeWidth: CGFloat
    var shadowColor: Color = Color.black.opacity(0.30)

    var body: some View {
        ZStack {
            ForEach(0..<8, id: \.self) { dir in
                let angle = Double(dir) * (.pi / 4.0)
                Text(text)
                    .font(font)
                    .lineLimit(1)
                    .minimumScaleFactor(0.68)
                    .foregroundStyle(strokeColor)
                    .offset(
                        x: CGFloat(cos(angle)) * strokeWidth,
                        y: CGFloat(sin(angle)) * strokeWidth
                    )
            }

            Text(text)
                .font(font)
                .lineLimit(1)
                .minimumScaleFactor(0.68)
                .foregroundStyle(fillColor)
        }
        .shadow(color: shadowColor, radius: 2.5, x: 0, y: 2.2)
    }
}

/// Perforated scalloped ticket-stub silhouette along the right edge (echoing classic Thai coupon posters).
private struct ScallopedTicketPanelShape: Shape {
    var scallopDepth: CGFloat = 6.0

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))

        let count = 11
        let step = rect.height / CGFloat(count)
        for i in 0..<count {
            let y1 = CGFloat(i) * step
            let yMid = y1 + step * 0.5
            let y2 = y1 + step
            path.addQuadCurve(
                to: CGPoint(x: rect.maxX, y: y2),
                control: CGPoint(x: rect.maxX - scallopDepth, y: yMid)
            )
        }

        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// Crisp circular campaign price/stat stamp (e.g., "35 บ." over crossed-out "จาก 85 บ.").
private struct CampaignCircularPriceSeal: View {
    let nowText: String
    let wasText: String
    let accentColor: Color
    var strikethroughWas: Bool = true
    var diameter: CGFloat = 58

    var body: some View {
        VStack(spacing: -1) {
            Text(nowText)
                .font(.system(size: diameter * 0.27, weight: .black, design: .rounded))
                .foregroundStyle(accentColor)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            Text(wasText)
                .font(.system(size: diameter * 0.145, weight: .bold))
                .strikethrough(strikethroughWas, color: Color(hex: 0x52655A))
                .foregroundStyle(Color(hex: 0x16241C).opacity(0.82))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
        .padding(.horizontal, 5)
        .frame(width: diameter, height: diameter)
        .background(Color.white)
        .clipShape(Circle())
        .overlay(Circle().stroke(accentColor.opacity(0.16), lineWidth: 1.5))
        .shadow(color: Color.black.opacity(0.24), radius: 6, y: 3)
    }
}

/// Reusable renderer for all 4 bespoke commercial poster styles (used in both Home Carousel & Hub).
private struct FoodLoopCampaignPosterArt: View {
    let promo: FoodLoopPromotion
    let width: CGFloat
    let height: CGFloat
    let liveMetric: String?
    let partnerCount: Int
    let cityRescuedUnits: Int
    let isActiveCard: Bool

    private var dynamicPunch: String {
        if promo.action == .cityImpact3D && cityRescuedUnits > 0 {
            return FL.t("\(cityRescuedUnits)+ ชุดแล้ว", "\(cityRescuedUnits)+ RESCUED")
        }
        if promo.action == .allStoresDirectory {
            return FL.t("\(partnerCount) ร้านดัง", "\(partnerCount) STORES")
        }
        return promo.heroPunch
    }

    private var dynamicPriceNow: String {
        if promo.action == .allStoresDirectory {
            return FL.t("\(partnerCount) ร้าน", "\(partnerCount) Stores")
        }
        if promo.action == .cityImpact3D && cityRescuedUnits > 0 {
            return FL.t("\(cityRescuedUnits)+", "\(cityRescuedUnits)+")
        }
        return promo.priceSealNow
    }

    var body: some View {
        Group {
            switch promo.posterStyle {
            case .scallopedTicket:
                scallopedTicketPoster
            case .spotlightStage:
                spotlightStagePoster
            case .dualVoucherBillboard:
                dualVoucherBillboardPoster
            case .megaPerkStack:
                megaPerkStackPoster
            case .surpriseDropRibbon:
                surpriseDropRibbonPoster
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.black.opacity(0.07), lineWidth: 0.8)
        )
    }

    // MARK: Style 1 — Refined Editorial Scalloped Coupon Ticket + Unobstructed Hero Food Stage

    private var scallopedTicketPoster: some View {
        let stubWidth = width * 0.445
        let deepInk = Color(hex: promo.secondaryBloomHex)
        let richBrand = Color(hex: promo.ctaTintHex)
        let warmGold = Color(hex: 0xFFE57A)

        return ZStack(alignment: .leading) {
            // Right full-bleed commercial food showcase — 100% clean, uncropped, and unobstructed
            Image(promo.bannerAssetName)
                .resizable()
                .scaledToFill()
                .frame(width: width, height: height)
                .offset(x: width * 0.045)
                .clipped()

            // Delicate brushed champagne-gold scalloped trim edge behind the ticket stub
            ScallopedTicketPanelShape(scallopDepth: 5.5)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0xFFF0A6), Color(hex: 0xE6AD3E)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: stubWidth + 3.5, height: height)
                .shadow(color: Color.black.opacity(0.28), radius: 8, x: 3, y: 0)

            // Main velvety gradient coupon ticket stub on left
            ScallopedTicketPanelShape(scallopDepth: 5.2)
                .fill(
                    LinearGradient(
                        colors: promo.gradientHexes.map { Color(hex: $0) },
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    ScallopedTicketPanelShape(scallopDepth: 5.2)
                        .fill(
                            RadialGradient(
                                colors: [Color.white.opacity(0.16), .clear],
                                center: .topLeading,
                                startRadius: 6,
                                endRadius: stubWidth * 1.15
                            )
                        )
                )
                .frame(width: stubWidth, height: height)

            // Balanced Left Ticket Content Stack (zero dead gap, zero fake code, crisp live offer)
            VStack(alignment: .leading, spacing: height > 155 ? 6 : 4) {
                // Gold-rimmed warm campaign pill
                HStack(spacing: 4) {
                    Image(systemName: promo.stickerSymbol)
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(warmGold)
                    Text(promo.stickerBadge)
                        .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(deepInk.opacity(0.55))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(warmGold.opacity(0.65), lineWidth: 1))

                // Bold contoured warm-gold hero discount
                OutlinedCampaignText(
                    text: dynamicPunch,
                    font: .system(size: height > 155 ? 22 : 18, weight: .black, design: .rounded),
                    fillColor: warmGold,
                    strokeColor: deepInk,
                    strokeWidth: 2.0
                )

                // Crisp ivory deal-value card (real starting price + crossed-out regular price + live count)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 4.5) {
                        Text(promo.priceSealNow)
                            .font(.system(size: height > 155 ? 14 : 12.5, weight: .black, design: .rounded))
                            .foregroundStyle(richBrand)
                            .lineLimit(1)
                            .minimumScaleFactor(0.76)

                        Text(promo.priceSealWas)
                            .font(.system(size: 10, weight: .semibold))
                            .strikethrough(true, color: FoodLoopColors.inkSecondary)
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }

                    Text(liveMetric ?? promo.secondaryPerk)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .padding(.horizontal, 9.5)
                .padding(.vertical, height > 155 ? 6 : 4.5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    LinearGradient(
                        colors: [.white, Color(hex: 0xFFFDF5)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .shadow(color: Color.black.opacity(0.20), radius: 5, y: 2)

                Spacer(minLength: 2)

                // Harmonious luminous ivory CTA pill with rich brand-colored text (no clashing green-on-red!)
                let ctaView = HStack(spacing: 4.5) {
                    Text(promo.cta)
                        .font(.system(size: 11.5, weight: .heavy, design: .rounded))
                    Image(systemName: "arrow.right")
                        .font(.system(size: 9.5, weight: .black))
                }
                .foregroundStyle(richBrand)
                .padding(.horizontal, 12)
                .padding(.vertical, 6.5)
                .background(
                    LinearGradient(
                        colors: [.white, Color(hex: 0xFFFCEB)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .clipShape(Capsule())
                .overlay(Capsule().stroke(warmGold.opacity(0.85), lineWidth: 1.1))

                Group {
                    if isActiveCard {
                        ctaView.shimmerSweep()
                    } else {
                        ctaView
                    }
                }
                .shadow(color: Color.black.opacity(0.24), radius: 6, y: 2.5)
            }
            .padding(.leading, 12)
            .padding(.trailing, 16)
            .padding(.vertical, height > 155 ? 12 : 9)
            .frame(width: stubWidth, height: height, alignment: .leading)
        }
    }

    // MARK: Style 2 — Full-Bleed Electric Spotlight Stage (Zero-Crop 3-Dish Partner Showcase)

    private var spotlightStagePoster: some View {
        let vibrantRoyal = Color(hex: 0x0D52E6)
        return ZStack(alignment: .leading) {
            // 100% uncropped full-bleed electric cobalt spotlight stage (all 3 Bangkok dishes gleaming intact!)
            Image(promo.bannerAssetName)
                .resizable()
                .scaledToFill()
                .frame(width: width, height: height)
                .clipped()

            // Luminous bright-cobalt atmospheric tint so typography glows cleanly without dimming the stage
            LinearGradient(
                stops: [
                    .init(color: vibrantRoyal.opacity(0.62), location: 0.0),
                    .init(color: vibrantRoyal.opacity(0.28), location: 0.42),
                    .init(color: .clear, location: 0.62)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )

            // Crisp Left Editorial Spotlight Stack (zero repetition, zero fake codes)
            VStack(alignment: .leading, spacing: height > 155 ? 6 : 4) {
                // Luminous cyan-rimmed feature tag
                HStack(spacing: 4) {
                    Image(systemName: promo.stickerSymbol)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Color(hex: 0x99EEFF))
                    Text(promo.stickerBadge)
                        .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                }
                .padding(.horizontal, 8.5)
                .padding(.vertical, 3.5)
                .background(Color(hex: 0x1475FF).opacity(0.92))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Color(hex: 0x99EEFF).opacity(0.85), lineWidth: 1.1))

                // Bold contoured golden headline + crisp white subheadline
                VStack(alignment: .leading, spacing: 0) {
                    OutlinedCampaignText(
                        text: dynamicPunch,
                        font: .system(size: height > 155 ? 25 : 20, weight: .black, design: .rounded),
                        fillColor: Color(hex: 0xFFF066),
                        strokeColor: Color(hex: 0x0A329E),
                        strokeWidth: 2.2
                    )
                    Text(promo.secondaryPerk)
                        .font(.system(size: height > 155 ? 12.5 : 11, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                        .shadow(color: Color.black.opacity(0.35), radius: 2, y: 1)
                }

                // Sleek frosted 2-line utility perk strip (real functional value!)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 4.5) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(Color(hex: 0x7CF7B2))
                        Text(promo.priceSealNow)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.95))
                            .lineLimit(1)
                            .minimumScaleFactor(0.76)
                    }
                    HStack(spacing: 4.5) {
                        Image(systemName: "bell.badge.fill")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(Color(hex: 0xFFE95C))
                        Text(promo.priceSealWas)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.95))
                            .lineLimit(1)
                            .minimumScaleFactor(0.76)
                    }
                }
                .padding(.horizontal, 8.5)
                .padding(.vertical, 5.5)
                .background(Color.white.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(Color.white.opacity(0.24), lineWidth: 0.9)
                )

                Spacer(minLength: 2)

                // High-contrast crisp white CTA pill with royal-blue text
                let ctaPill = HStack(spacing: 4.5) {
                    Text(promo.cta)
                        .font(.system(size: 11.5, weight: .heavy, design: .rounded))
                    Image(systemName: "arrow.right")
                        .font(.system(size: 9.5, weight: .black))
                }
                .foregroundStyle(Color(hex: 0x0A2D9C))
                .padding(.horizontal, 12)
                .padding(.vertical, 6.5)
                .background(Color.white)
                .clipShape(Capsule())

                Group {
                    if isActiveCard {
                        ctaPill.shimmerSweep()
                    } else {
                        ctaPill
                    }
                }
                .shadow(color: Color.black.opacity(0.28), radius: 6, y: 3)
            }
            .padding(.leading, 14)
            .padding(.vertical, height > 155 ? 12 : 9)
            .frame(width: width * 0.50, height: height, alignment: .leading)
        }
    }

    // MARK: Style 5 — Full-Bleed Surprise Drop Ribbon Showcase (Zero-Crop Bursting Mystery Bag)

    private var surpriseDropRibbonPoster: some View {
        let vibrantOrchid = Color(hex: 0x7A1FD1)
        return ZStack(alignment: .leading) {
            // 100% uncropped full-bleed royal-purple/magenta burst with kraft bag, bento, croissants & Thai pinto intact!
            Image(promo.bannerAssetName)
                .resizable()
                .scaledToFill()
                .frame(width: width, height: height)
                .clipped()

            LinearGradient(
                stops: [
                    .init(color: vibrantOrchid.opacity(0.60), location: 0.0),
                    .init(color: vibrantOrchid.opacity(0.24), location: 0.44),
                    .init(color: .clear, location: 0.62)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )

            // Left Joyful Pop-Editorial Drop Composition
            VStack(alignment: .leading, spacing: height > 155 ? 6 : 4) {
                // Tilted magenta-gold pop ribbon sticker
                HStack(spacing: 4) {
                    Image(systemName: promo.stickerSymbol)
                        .font(.system(size: 9.5, weight: .black))
                        .foregroundStyle(Color(hex: 0xFFE95C))
                    Text(promo.stickerBadge)
                        .font(.system(size: 9.5, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Color(hex: promo.stickerHex))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Color.white, lineWidth: 1.6)
                )
                .rotationEffect(.degrees(-2.2))
                .shadow(color: Color.black.opacity(0.24), radius: 4, y: 2)

                // Bold contoured headline ("ถุงสุ่มรักษ์โลก")
                OutlinedCampaignText(
                    text: dynamicPunch,
                    font: .system(size: height > 155 ? 21.5 : 17.5, weight: .black, design: .rounded),
                    fillColor: .white,
                    strokeColor: Color(hex: 0x5C12A3),
                    strokeWidth: 2.2
                )

                // Tactile Price-Value Duo: Circular "59 บ. / มูลค่า 150 บ." seal paired cleanly with BYOC perk tag
                HStack(spacing: 7) {
                    CampaignCircularPriceSeal(
                        nowText: promo.priceSealNow,
                        wasText: promo.priceSealWas,
                        accentColor: Color(hex: 0xC41672),
                        strikethroughWas: true,
                        diameter: height > 155 ? 54 : 44
                    )

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 3.5) {
                            Image(systemName: "leaf.fill")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(Color(hex: 0x35086B))
                            Text(promo.secondaryPerk)
                                .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                                .foregroundStyle(Color(hex: 0x35086B))
                                .lineLimit(1)
                                .minimumScaleFactor(0.72)
                        }
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 3.5)
                        .background(Color(hex: 0xFFE95C))
                        .clipShape(Capsule())

                        if let liveMetric {
                            Text(liveMetric)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(Color.white.opacity(0.95))
                                .lineLimit(1)
                                .shadow(color: Color.black.opacity(0.30), radius: 2, y: 1)
                        }
                    }
                }

                Spacer(minLength: 2)

                // White-stroked vibrant CTA button
                let ctaPill = HStack(spacing: 4.5) {
                    Text(promo.cta)
                        .font(.system(size: 11.5, weight: .black, design: .rounded))
                    Image(systemName: "arrow.right")
                        .font(.system(size: 9.5, weight: .black))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6.5)
                .background(
                    LinearGradient(
                        colors: [Color(hex: 0xFF2E93), Color(hex: 0x9B28F2)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Color.white, lineWidth: 1.6))

                Group {
                    if isActiveCard {
                        ctaPill.shimmerSweep()
                    } else {
                        ctaPill
                    }
                }
                .shadow(color: Color.black.opacity(0.26), radius: 6, y: 2.5)
            }
            .padding(.leading, 14)
            .padding(.vertical, height > 155 ? 11 : 8)
            .frame(width: width * 0.54, height: height, alignment: .leading)
        }
    }

    // MARK: Style 3 — Comic Sky/Cloud Billboard + Dual Angled `+` Voucher Ribbons (Ref 2)

    private var dualVoucherBillboardPoster: some View {
        let accentColor = Color(hex: promo.accentHex)
        return ZStack(alignment: .leading) {
            Image(promo.bannerAssetName)
                .resizable()
                .scaledToFill()
                .frame(width: width, height: height)
                .clipped()

            // Very light atmospheric mist on top-left so outlined display text pops vividly over bright sky
            LinearGradient(
                stops: [
                    .init(color: Color.black.opacity(0.16), location: 0.0),
                    .init(color: .clear, location: 0.56)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(alignment: .leading, spacing: 5) {
                // Top outlined intro phrase (Ref 2 "อร่อยซ่ากับ โค้ก")
                OutlinedCampaignText(
                    text: promo.stickerBadge,
                    font: .system(size: height > 155 ? 12.5 : 11, weight: .black, design: .rounded),
                    fillColor: .white,
                    strokeColor: Color(hex: promo.stickerHex),
                    strokeWidth: 1.7
                )

                // Bold white-stroked giant campaign headline (Ref 2 "ลดสูงสุด 50%*")
                OutlinedCampaignText(
                    text: dynamicPunch,
                    font: .system(size: height > 155 ? 23 : 19, weight: .black, design: .rounded),
                    fillColor: accentColor,
                    strokeColor: .white,
                    strokeWidth: 2.6
                )

                // Dual angled comic voucher ribbons joined by a bold "+" badge (Ref 2 signature!)
                HStack(spacing: -4) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(FL.t("สิทธิพิเศษ", "PERK"))
                            .font(.system(size: 7.5, weight: .black))
                            .foregroundStyle(Color(hex: 0x093B1F))
                        Text(promo.priceSealNow == "0 บ." || promo.priceSealNow == "฿0"
                             ? FL.t("ฟรี ฿0", "FREE ฿0")
                             : promo.priceSealNow)
                            .font(.system(size: 11.5, weight: .black, design: .rounded))
                            .foregroundStyle(Color(hex: 0x0B2B17))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4.5)
                    .background(Color(hex: 0xFFF259))
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(Color(hex: 0x0C3A1E), lineWidth: 1.6)
                    )
                    .rotationEffect(.degrees(-2))

                    // Bold "+" connector badge
                    Text("+")
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(width: 19, height: 19)
                        .background(Color(hex: 0x16241B))
                        .clipShape(Circle())
                        .overlay(Circle().stroke(Color.white, lineWidth: 1.6))
                        .zIndex(2)

                    VStack(alignment: .leading, spacing: 0) {
                        Text(promo.secondaryPerk)
                            .font(.system(size: 7.5, weight: .black))
                            .foregroundStyle(Color.white.opacity(0.92))
                            .lineLimit(1)
                        Text(liveMetric ?? promo.offerTag)
                            .font(.system(size: 10.5, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4.5)
                    .background(Color(hex: 0xFF5A1F))
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(Color.white, lineWidth: 1.6)
                    )
                    .rotationEffect(.degrees(1.5))
                }
                .shadow(color: Color.black.opacity(0.22), radius: 5, y: 2)

                Spacer(minLength: 2)

                // Vibrant bottom-left CTA button
                let ctaPill = HStack(spacing: 4) {
                    Text(promo.cta)
                        .font(.system(size: 11.5, weight: .black, design: .rounded))
                    Image(systemName: "arrow.right")
                        .font(.system(size: 9.5, weight: .black))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6.5)
                .background(Color(hex: promo.ctaTintHex))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Color.white, lineWidth: 1.6))

                Group {
                    if isActiveCard {
                        ctaPill.shimmerSweep()
                    } else {
                        ctaPill
                    }
                }
                .shadow(color: Color.black.opacity(0.22), radius: 5, y: 2)
            }
            .padding(.leading, 13)
            .padding(.vertical, height > 155 ? 12 : 9)
            .frame(width: width * 0.57, height: height, alignment: .leading)
        }
    }

    // MARK: Style 4 — Luminous Emerald & Sunlit Gold 3D Community Impact Showcase

    private var megaPerkStackPoster: some View {
        let deepTint = Color(hex: promo.secondaryBloomHex)
        let richBrand = Color(hex: promo.gradientHexes.first ?? 0x066B36)
        let warmGold = Color(hex: 0xFFE678)

        return ZStack(alignment: .leading) {
            // 100% uncropped full-bleed emerald-gold 3D Bangkok diorama artwork
            Image(promo.bannerAssetName)
                .resizable()
                .scaledToFill()
                .frame(width: width, height: height)
                .clipped()

            // Bright radiant emerald left tint so sunlit gold & ivory typography glows effortlessly
            LinearGradient(
                stops: [
                    .init(color: deepTint.opacity(0.68), location: 0.0),
                    .init(color: deepTint.opacity(0.32), location: 0.44),
                    .init(color: .clear, location: 0.64)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )

            // Crisp Left Editorial Eco-Impact Stack (harmonious emerald, warm gold & ivory — zero clashing red)
            VStack(alignment: .leading, spacing: height > 155 ? 6 : 4) {
                // Luminous gold-rimmed feature pill
                HStack(spacing: 4) {
                    Image(systemName: promo.stickerSymbol)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(warmGold)
                    Text(promo.stickerBadge)
                        .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.76)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 3.5)
                .background(deepTint.opacity(0.72))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(warmGold.opacity(0.72), lineWidth: 1.1))

                // Bold contoured golden milestone + clean ivory subtitle
                VStack(alignment: .leading, spacing: 1) {
                    OutlinedCampaignText(
                        text: dynamicPunch,
                        font: .system(size: height > 155 ? 24.5 : 19.5, weight: .black, design: .rounded),
                        fillColor: warmGold,
                        strokeColor: deepTint,
                        strokeWidth: 2.2
                    )

                    Text(promo.priceSealNow)
                        .font(.system(size: height > 155 ? 11.5 : 10.5, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.94))
                        .lineLimit(1)
                        .minimumScaleFactor(0.76)
                        .shadow(color: Color.black.opacity(0.32), radius: 2, y: 1)
                }

                // Harmonious frosted eco-telemetry pills (sleek glass + warm gold hairline)
                HStack(spacing: 5.5) {
                    HStack(spacing: 3.5) {
                        Image(systemName: "tree.fill")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(Color(hex: 0x8EF7B7))
                        Text(promo.secondaryPerk)
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                    }
                    .padding(.horizontal, 7.5)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.26))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(warmGold.opacity(0.42), lineWidth: 0.9))

                    HStack(spacing: 3.5) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(warmGold)
                        Text(promo.priceSealWas)
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                    }
                    .padding(.horizontal, 7.5)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.26))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(warmGold.opacity(0.42), lineWidth: 0.9))
                }

                Spacer(minLength: 2)

                // Crisp luminous warm-white CTA button with deep-emerald label (matches carousel consistency)
                let ctaPill = HStack(spacing: 4.5) {
                    Text(promo.cta)
                        .font(.system(size: 11.5, weight: .heavy, design: .rounded))
                    Image(systemName: "arrow.right")
                        .font(.system(size: 9.5, weight: .black))
                }
                .foregroundStyle(richBrand)
                .padding(.horizontal, 13)
                .padding(.vertical, 6.5)
                .background(
                    LinearGradient(
                        colors: [.white, Color(hex: 0xFFFCEB)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .clipShape(Capsule())
                .overlay(Capsule().stroke(warmGold.opacity(0.85), lineWidth: 1.2))

                Group {
                    if isActiveCard {
                        ctaPill.shimmerSweep()
                    } else {
                        ctaPill
                    }
                }
                .shadow(color: Color.black.opacity(0.26), radius: 6, y: 2.5)
            }
            .padding(.leading, 14)
            .padding(.vertical, height > 155 ? 12 : 9)
            .frame(width: width * 0.56, height: height, alignment: .leading)
        }
    }
}

// MARK: - Auto-Scrolling & Manual Scroll-Back Campaign Spotlight Carousel (GrabFood-Inspired Editorial Design)

private struct CarouselLoopSlot: Identifiable {
    let slotIndex: Int
    let logicalIndex: Int
    let promotion: FoodLoopPromotion

    var id: Int { slotIndex }
}

private struct CarouselScrollPhaseModifier: ViewModifier {
    let onDragStateChanged: (Bool) -> Void
    let onSettledIdle: () -> Void

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onScrollPhaseChange { _, newPhase in
                switch newPhase {
                case .interacting, .decelerating:
                    onDragStateChanged(true)
                case .idle:
                    onDragStateChanged(false)
                    onSettledIdle()
                case .tracking, .animating:
                    break
                }
            }
        } else {
            content
        }
    }
}

private struct CarouselProgressCapsule: View {
    let startDate: Date
    let duration: Double
    let isFrozen: Bool
    let frozenFraction: CGFloat

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule()
                .fill(FoodLoopColors.forest.opacity(0.20))
                .frame(width: 22, height: 4.5)

            if isFrozen {
                Capsule()
                    .fill(FoodLoopColors.forest)
                    .frame(width: max(5, 22 * frozenFraction), height: 4.5)
            } else {
                TimelineView(.periodic(from: startDate, by: 1.0 / 24.0)) { context in
                    let elapsed = context.date.timeIntervalSince(startDate)
                    let fraction = min(1.0, max(0.0, elapsed / max(0.5, duration)))
                    Capsule()
                        .fill(FoodLoopColors.forest)
                        .frame(width: max(5, 22 * CGFloat(fraction)), height: 4.5)
                }
            }
        }
    }
}

public struct DiscoverPromotionsCarousel: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let promotions: [FoodLoopPromotion]
    let allListings: [FoodListing]
    let partnerCount: Int
    let cityRescuedUnits: Int
    let initialSlideIndex: Int
    let onTriggerAction: (PromotionAction) -> Void
    let onOpenAllPromotions: () -> Void
    let onOpenCouponVault: () -> Void

    @State private var couponStore = FoodLoopCouponStore.shared
    @State private var scrolledSlot: Int?
    @State private var frozenProgress: CGFloat = 0
    @State private var slideStartDate: Date = Date()
    @State private var activeDwellSeconds: Double = 3.8
    @State private var isUserDragging: Bool = false
    @State private var programmaticTargetSlot: Int?
    @State private var didApplyInitialSlot: Bool = false
    @State private var settleTask: Task<Void, Never>?

    private let autoAdvanceSeconds: Double = 3.8
    private let manualResumeCooldownSeconds: Double = 6.5

    private var isStaticPreviewMode: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains(where: { $0.hasPrefix("--preview-promo") })
        #else
        return false
        #endif
    }

    public init(
        promotions: [FoodLoopPromotion] = FoodLoopPromotionCatalog.bannerPromotions,
        allListings: [FoodListing],
        partnerCount: Int,
        cityRescuedUnits: Int = 0,
        initialSlideIndex: Int = 0,
        onTriggerAction: @escaping (PromotionAction) -> Void,
        onOpenAllPromotions: @escaping () -> Void,
        onOpenCouponVault: (() -> Void)? = nil
    ) {
        self.promotions = promotions
        self.allListings = allListings
        self.partnerCount = partnerCount
        self.cityRescuedUnits = cityRescuedUnits
        self.initialSlideIndex = initialSlideIndex
        self.onTriggerAction = onTriggerAction
        self.onOpenAllPromotions = onOpenAllPromotions
        self.onOpenCouponVault = onOpenCouponVault ?? onOpenAllPromotions
        let startSlot = PromotionCarouselNavigator.initialSlot(
            forLogicalIndex: initialSlideIndex,
            count: promotions.count
        )
        _scrolledSlot = State(initialValue: startSlot)
    }

    private var loopSlots: [CarouselLoopSlot] {
        guard !promotions.isEmpty else { return [] }
        let total = PromotionCarouselNavigator.loopSlotCount(for: promotions.count)
        return (0..<total).map { slot in
            let logical = PromotionCarouselNavigator.logicalIndex(forSlot: slot, count: promotions.count)
            return CarouselLoopSlot(
                slotIndex: slot,
                logicalIndex: logical,
                promotion: promotions[logical]
            )
        }
    }

    private var currentSlot: Int {
        let total = PromotionCarouselNavigator.loopSlotCount(for: promotions.count)
        guard total > 0 else { return 0 }
        let fallback = PromotionCarouselNavigator.initialSlot(
            forLogicalIndex: initialSlideIndex,
            count: promotions.count
        )
        return min(max(0, scrolledSlot ?? fallback), total - 1)
    }

    private var activeIndex: Int {
        PromotionCarouselNavigator.logicalIndex(forSlot: currentSlot, count: promotions.count)
    }

    public var body: some View {
        VStack(spacing: 8) {
            GeometryReader { geo in
                let viewportWidth = max(320, geo.size.width)
                let cardWidth = min(max(296, viewportWidth - 40), 460)
                let sideMargin = max(16, (viewportWidth - cardWidth) / 2)
                let cardSpacing: CGFloat = 12

                ScrollViewReader { scrollProxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: cardSpacing) {
                            ForEach(loopSlots) { slot in
                                campaignSpotlightSlide(
                                    slot.promotion,
                                    width: cardWidth,
                                    isActiveCard: slot.slotIndex == currentSlot
                                )
                                .id(slot.slotIndex)
                                .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                                    content
                                        .scaleEffect(phase.isIdentity ? 1.0 : 0.985)
                                        .opacity(phase.isIdentity ? 1.0 : 0.92)
                                }
                            }
                        }
                        .scrollTargetLayout()
                    }
                    .contentMargins(.horizontal, sideMargin, for: .scrollContent)
                    .scrollTargetBehavior(.viewAligned)
                    .scrollPosition(id: $scrolledSlot, anchor: .center)
                    .scrollClipDisabled()
                    .modifier(
                        CarouselScrollPhaseModifier(
                            onDragStateChanged: { dragging in
                                if dragging && !isUserDragging {
                                    frozenProgress = currentProgressFraction()
                                } else if !dragging && isUserDragging {
                                    slideStartDate = Date().addingTimeInterval(-Double(frozenProgress) * activeDwellSeconds)
                                }
                                isUserDragging = dragging
                            },
                            onSettledIdle: {
                                programmaticTargetSlot = nil
                                recenterLoopIfNeeded()
                            }
                        )
                    )
                    .onAppear {
                        guard !didApplyInitialSlot else { return }
                        didApplyInitialSlot = true
                        let startSlot = PromotionCarouselNavigator.initialSlot(
                            forLogicalIndex: initialSlideIndex,
                            count: promotions.count
                        )
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                            var tx = Transaction()
                            tx.disablesAnimations = true
                            programmaticTargetSlot = startSlot
                            withTransaction(tx) {
                                scrollProxy.scrollTo(startSlot, anchor: .center)
                                scrolledSlot = startSlot
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.10) {
                                if programmaticTargetSlot == startSlot {
                                    programmaticTargetSlot = nil
                                }
                            }
                        }
                    }
                }
            }
            .frame(height: 266)

            // Compact Navigation & Auto-Scroll Bar: Back / Forward + Live Progress Dots + "See All"
            HStack(spacing: 7) {
                HStack(spacing: 4) {
                    stepArrowButton(
                        systemImage: "chevron.left",
                        label: FL.t("รายการก่อนหน้า", "Previous campaign")
                    ) {
                        stepBy(-1, userInitiated: true)
                    }

                    stepArrowButton(
                        systemImage: "chevron.right",
                        label: FL.t("รายการถัดไป", "Next campaign")
                    ) {
                        stepBy(1, userInitiated: true)
                    }
                }

                // Isolated Live Filling Progress Indicators (zero card re-render overhead)
                HStack(spacing: 4.5) {
                    ForEach(0..<promotions.count, id: \.self) { idx in
                        let isSelected = idx == activeIndex
                        Button {
                            let nearest = PromotionCarouselNavigator.nearestSlot(
                                from: currentSlot,
                                toLogicalIndex: idx,
                                count: promotions.count
                            )
                            scrollToSlot(nearest, userInitiated: true)
                        } label: {
                            Group {
                                if isSelected {
                                    let isFrozen = reduceMotion || isUserDragging || isStaticPreviewMode
                                    let frozenVal: CGFloat = {
                                        if isStaticPreviewMode { return 0.65 }
                                        if reduceMotion { return 1.0 }
                                        return frozenProgress
                                    }()
                                    CarouselProgressCapsule(
                                        startDate: slideStartDate,
                                        duration: activeDwellSeconds,
                                        isFrozen: isFrozen,
                                        frozenFraction: frozenVal
                                    )
                                } else {
                                    Capsule()
                                        .fill(FoodLoopColors.forest.opacity(0.14))
                                        .frame(width: 5, height: 4.5)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        .buttonStyle(.plain)
                        .animation(FoodLoopSpring.snappy, value: activeIndex)
                    }
                }

                Spacer(minLength: 4)

                Button {
                    FoodLoopHaptics.lightTap()
                    onOpenAllPromotions()
                } label: {
                    HStack(spacing: 3) {
                        Text(FL.t("ทั้งหมด (\(FoodLoopPromotionCatalog.allPromotions.count))", "See All (\(FoodLoopPromotionCatalog.allPromotions.count))"))
                            .flSingleLineMeta(size: 12, weight: .semibold)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9.5, weight: .semibold))
                    }
                    .foregroundStyle(FoodLoopColors.forest)
                    .fixedSize()
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 18)

            // Interactive Collectible Discount Vouchers + Quick Promo Discovery Shortcuts
            DiscoverCouponAndPromoStrip(
                onOpenCouponVault: onOpenCouponVault,
                onTriggerAction: onTriggerAction
            )
            .padding(.top, 6)
        }
        .onDisappear {
            settleTask?.cancel()
            settleTask = nil
        }
        .onChange(of: scrolledSlot) { _, newValue in
            guard let newValue else { return }
            if let expected = programmaticTargetSlot, newValue == expected {
                return
            }
            programmaticTargetSlot = nil
            resetAutoProgress(duration: manualResumeCooldownSeconds)
            scheduleFallbackRecenter(expectedSlot: newValue, delayMs: 650)
        }
        .task {
            guard promotions.count > 1, !isStaticPreviewMode else { return }

            resetAutoProgress(duration: autoAdvanceSeconds)

            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(220))
                guard !Task.isCancelled else { break }
                guard !reduceMotion, !isUserDragging else { continue }

                if Date().timeIntervalSince(slideStartDate) >= activeDwellSeconds {
                    stepBy(1, userInitiated: false)
                }
            }
        }
    }

    private func currentProgressFraction() -> CGFloat {
        let elapsed = Date().timeIntervalSince(slideStartDate)
        return CGFloat(min(1.0, max(0.0, elapsed / max(0.5, activeDwellSeconds))))
    }

    private func resetAutoProgress(duration: Double) {
        activeDwellSeconds = duration
        slideStartDate = Date()
        frozenProgress = 0
    }

    private func stepBy(_ delta: Int, userInitiated: Bool) {
        let total = PromotionCarouselNavigator.loopSlotCount(for: promotions.count)
        guard total > 1 else { return }

        var baseSlot = currentSlot
        if (baseSlot + delta < 0 || baseSlot + delta >= total),
           let recentered = PromotionCarouselNavigator.recenteredSlotIfNeeded(for: baseSlot, count: promotions.count)
        {
            var tx = Transaction()
            tx.disablesAnimations = true
            programmaticTargetSlot = recentered
            withTransaction(tx) {
                scrolledSlot = recentered
            }
            baseSlot = recentered
        }

        let target = min(max(0, baseSlot + delta), total - 1)
        scrollToSlot(target, userInitiated: userInitiated)
    }

    private func scrollToSlot(_ target: Int, userInitiated: Bool) {
        if userInitiated {
            FoodLoopHaptics.selectionTick()
        }
        programmaticTargetSlot = target
        resetAutoProgress(duration: userInitiated ? manualResumeCooldownSeconds : autoAdvanceSeconds)
        withAnimation(.easeInOut(duration: userInitiated ? 0.38 : 0.62)) {
            scrolledSlot = target
        }
        scheduleFallbackRecenter(expectedSlot: target, delayMs: userInitiated ? 480 : 740)
    }

    private func scheduleFallbackRecenter(expectedSlot: Int, delayMs: Int) {
        settleTask?.cancel()
        settleTask = Task {
            try? await Task.sleep(for: .milliseconds(delayMs))
            guard !Task.isCancelled, !isUserDragging, scrolledSlot == expectedSlot else { return }
            programmaticTargetSlot = nil
            recenterLoopIfNeeded()
        }
    }

    private func recenterLoopIfNeeded() {
        guard !isUserDragging,
              let slot = scrolledSlot,
              let recentered = PromotionCarouselNavigator.recenteredSlotIfNeeded(for: slot, count: promotions.count)
        else { return }

        var tx = Transaction()
        tx.disablesAnimations = true
        programmaticTargetSlot = recentered
        withTransaction(tx) {
            scrolledSlot = recentered
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
            if programmaticTargetSlot == recentered {
                programmaticTargetSlot = nil
            }
        }
    }

    private func stepArrowButton(systemImage: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(FoodLoopColors.forest)
                .frame(width: 24, height: 24)
                .background(FoodLoopColors.mint.opacity(0.85))
                .clipShape(Circle())
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.90, enableHaptic: false))
        .accessibilityLabel(label)
    }

    // MARK: - Single Bespoke Commercial Spotlight Slide

    private func campaignSpotlightSlide(
        _ promo: FoodLoopPromotion,
        width: CGFloat,
        isActiveCard: Bool
    ) -> some View {
        let liveMetric = FoodLoopPromotionCatalog.liveBadgeMetric(
            for: promo,
            in: allListings,
            partnerCount: partnerCount,
            cityRescuedUnits: cityRescuedUnits
        )
        let captionDetail = liveMetric ?? promo.subtitle

        return VStack(alignment: .leading, spacing: 8) {
            // 1. Per-Card Bold Action Header ("จองเลย ›" / "เลือกเลย ›") + Live Flash Timer & Voucher Wallet Pill
            HStack(spacing: 6) {
                Text(promo.headerAction)
                    .flSingleLineHeading(size: 17, weight: .bold)
                    .foregroundStyle(FoodLoopColors.inkPrimary)

                Image(systemName: "chevron.right")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 20, height: 20)
                    .background(Color(hex: 0x9CA3AF))
                    .clipShape(Circle())

                Spacer(minLength: 4)

                if promo.audience == .deals {
                    FlashPromoCountdownPill()
                }

                Button {
                    FoodLoopHaptics.lightTap()
                    onOpenCouponVault()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "ticket.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(FoodLoopColors.danger)
                        Text(
                            couponStore.availableClaimedCount > 0
                                ? FL.t("คูปอง (\(couponStore.availableClaimedCount))", "Vouchers (\(couponStore.availableClaimedCount))")
                                : FL.t("เก็บคูปอง", "Vouchers")
                        )
                        .flSingleLineMeta(size: 11, weight: .bold)
                        .foregroundStyle(FoodLoopColors.forest)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4.5)
                    .background(FoodLoopColors.surface)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(FoodLoopColors.forest.opacity(0.24), lineWidth: 1))
                    .shadow(color: Color.black.opacity(0.04), radius: 3, y: 1)
                }
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
            }

            // 2. Bespoke Commercial Poster Artwork (4 distinct agency-grade layouts)
            FoodLoopCampaignPosterArt(
                promo: promo,
                width: width,
                height: 184,
                liveMetric: liveMetric,
                partnerCount: partnerCount,
                cityRescuedUnits: cityRescuedUnits,
                isActiveCard: isActiveCard
            )
            .shadow(
                color: Color(hex: promo.gradientHexes.first ?? 0x176B3A).opacity(0.20),
                radius: 10,
                y: 4
            )

            // 3. Clean Editorial Below-Banner Caption Block (Bold Title + Subtle Source Line)
            VStack(alignment: .leading, spacing: 2) {
                Text(promo.title)
                    .flSingleLineCardTitle(size: 15, weight: .bold, minScale: 0.82)
                    .foregroundStyle(FoodLoopColors.inkPrimary)

                Text("\(promo.captionSource) · \(captionDetail)")
                    .flSingleLineMeta(size: 12.5, weight: .regular, minScale: 0.82)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
            }
            .padding(.horizontal, 2)
        }
        .frame(width: width, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture {
            FoodLoopHaptics.mediumTap()
            onTriggerAction(promo.action)
        }
    }
}

// MARK: - Curated Promotions & Coupon Vault Hub Sheet (`โปรโมชัน & คูปองส่วนลด`)

public enum PromotionsHubTab: String, CaseIterable, Identifiable, Sendable {
    case vouchers
    case campaigns

    public var id: String { rawValue }
}

public struct PromotionsHubSheet: View {
    @Environment(\.dismiss) private var dismiss

    let allListings: [FoodListing]
    let partnerCount: Int
    let cityRescuedUnits: Int
    let onSelectAction: (PromotionAction) -> Void
    let onOpenHowItWorks: () -> Void

    @State private var selectedTab: PromotionsHubTab
    @State private var selectedAudience: PromotionAudience = .all
    @State private var couponStore = FoodLoopCouponStore.shared

    public init(
        allListings: [FoodListing],
        partnerCount: Int,
        cityRescuedUnits: Int = 0,
        initialTab: PromotionsHubTab = .campaigns,
        onSelectAction: @escaping (PromotionAction) -> Void,
        onOpenHowItWorks: @escaping () -> Void
    ) {
        self.allListings = allListings
        self.partnerCount = partnerCount
        self.cityRescuedUnits = cityRescuedUnits
        self._selectedTab = State(initialValue: initialTab)
        self.onSelectAction = onSelectAction
        self.onOpenHowItWorks = onOpenHowItWorks
    }

    private var filteredPromotions: [FoodLoopPromotion] {
        guard selectedAudience != .all else {
            return FoodLoopPromotionCatalog.allPromotions
        }
        return FoodLoopPromotionCatalog.allPromotions.filter {
            $0.audience == selectedAudience
        }
    }

    public var body: some View {
        NavigationStack {
            GeometryReader { geo in
                let posterWidth = max(280, geo.size.width - 52)
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        // Top Segmented Switcher: Discount Vouchers Wallet | All Campaigns
                        HStack(spacing: 6) {
                            hubTabPill(
                                tab: .vouchers,
                                icon: "ticket.fill",
                                title: FL.t("คูปองส่วนลด (\(couponStore.allCoupons.count))", "Vouchers (\(couponStore.allCoupons.count))")
                            )
                            hubTabPill(
                                tab: .campaigns,
                                icon: "sparkles",
                                title: FL.t("แคมเปญ (\(FoodLoopPromotionCatalog.allPromotions.count))", "Campaigns (\(FoodLoopPromotionCatalog.allPromotions.count))")
                            )
                        }
                        .padding(4)
                        .background(FoodLoopColors.mint)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(Color(hex: 0x00B873).opacity(0.20), lineWidth: 1))

                        if selectedTab == .vouchers {
                            FoodLoopCouponVaultContentView { action in
                                dismiss()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                                    onSelectAction(action)
                                }
                            }
                        } else {
                            // Single-line audience & updates filter pills
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 7) {
                                    ForEach(PromotionAudience.allCases) { audience in
                                        let isSelected = selectedAudience == audience
                                        Button {
                                            FoodLoopHaptics.selectionTick()
                                            withAnimation(FoodLoopSpring.snappy) {
                                                selectedAudience = audience
                                            }
                                        } label: {
                                            Text(audience.localizedTitle)
                                                .flSingleLineMeta(size: 12.5, weight: isSelected ? .semibold : .medium)
                                                .foregroundStyle(isSelected ? .white : FoodLoopColors.inkPrimary)
                                                .padding(.horizontal, 13)
                                                .padding(.vertical, 7)
                                                .background(
                                                    Group {
                                                        if isSelected {
                                                            LinearGradient(
                                                                colors: [Color(hex: 0x00B873), Color(hex: 0x06C6A8)],
                                                                startPoint: .leading,
                                                                endPoint: .trailing
                                                            )
                                                        } else {
                                                            FoodLoopColors.surface
                                                        }
                                                    }
                                                )
                                                .clipShape(Capsule())
                                                .overlay(Capsule().stroke(isSelected ? Color.clear : FoodLoopColors.border, lineWidth: 1))
                                                .fixedSize()
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }

                            // Bespoke Commercial Campaign Cards
                            LazyVStack(spacing: 16) {
                                ForEach(filteredPromotions) { promo in
                                    promoHubCampaignCard(promo, posterWidth: posterWidth)
                                }
                            }
                        }

                        // Subtle footer link to How FoodLoop Works
                        Button {
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                onOpenHowItWorks()
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "info.circle")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(FoodLoopColors.forest)
                                Text(FL.t("วิธีการจองและรับอาหาร FoodLoop", "How FoodLoop Pickup & Safety Works"))
                                    .flSingleLineMeta(size: 13, weight: .medium)
                                    .foregroundStyle(FoodLoopColors.inkPrimary)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(FoodLoopColors.mutedInk)
                            }
                            .padding(14)
                            .foodLoopCard()
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 4)
                    }
                    .padding(16)
                }
            }
            .background(FoodLoopColors.canvas)
            .navigationTitle(FL.t("โปรโมชัน & คูปองส่วนลด", "Offers & Vouchers"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(FL.t("ปิด", "Close")) { dismiss() }
                }
            }
        }
    }

    private func hubTabPill(tab: PromotionsHubTab, icon: String, title: String) -> some View {
        let isActive = selectedTab == tab
        return Button {
            FoodLoopHaptics.selectionTick()
            withAnimation(FoodLoopSpring.snappy) {
                selectedTab = tab
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.caption.weight(.bold))
                Text(title)
                    .font(.caption.weight(.bold))
                    .lineLimit(1)
            }
            .foregroundStyle(isActive ? .white : FoodLoopColors.forest)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(
                Group {
                    if isActive {
                        LinearGradient(
                            colors: [Color(hex: 0x00B873), Color(hex: 0x06C6A8)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    } else {
                        Color.clear
                    }
                }
            )
            .clipShape(Capsule())
            .shadow(color: isActive ? Color(hex: 0x00B873).opacity(0.28) : .clear, radius: 5, y: 2)
        }
        .buttonStyle(.plain)
    }

    private func promoHubCampaignCard(_ promo: FoodLoopPromotion, posterWidth: CGFloat) -> some View {
        let metric = FoodLoopPromotionCatalog.liveBadgeMetric(
            for: promo,
            in: allListings,
            partnerCount: partnerCount,
            cityRescuedUnits: cityRescuedUnits
        )

        return Button {
            FoodLoopHaptics.mediumTap()
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                onSelectAction(promo.action)
            }
        } label: {
            VStack(alignment: .leading, spacing: 9) {
                FoodLoopCampaignPosterArt(
                    promo: promo,
                    width: posterWidth,
                    height: 154,
                    liveMetric: metric,
                    partnerCount: partnerCount,
                    cityRescuedUnits: cityRescuedUnits,
                    isActiveCard: false
                )

                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(promo.title)
                            .flSingleLineCardTitle(size: 14.5, weight: .bold, minScale: 0.80)
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                        Text("\(promo.captionSource) · \(metric ?? promo.subtitle)")
                            .flSingleLineMeta(size: 12, weight: .regular)
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                    }

                    Spacer(minLength: 4)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(Color(hex: 0x9CA3AF))
                        .clipShape(Circle())
                }
                .padding(.horizontal, 2)
            }
            .padding(10)
            .foodLoopCard()
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.98, enableHaptic: false))
    }
}
