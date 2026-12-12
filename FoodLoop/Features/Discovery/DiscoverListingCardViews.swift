import SwiftUI

/// Editorial Seeker food card refined with adaptive Light/Midnight-Dark Bangkok Botanical surfaces:
/// Full-bleed culinary photo, vivid top-right discount/free badge, translucent bookmark toggle,
/// store row, distance & pickup window, remaining units, savings & unified CO₂e micro-pills.
public struct SeekerListingCard: View {
    @Environment(\.colorScheme) private var colorScheme
    let listing: FoodListing
    let distanceMeters: Double?
    var travelEstimate: PickupTravelEstimate? = nil
    var allergenAssessment: AllergenSafetyAssessment = .noProfileConfigured
    var isFavorite: Bool = false
    var onToggleFavorite: (() -> Void)? = nil

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                FoodListingImageView(
                    category: listing.category,
                    imagePath: listing.primaryImagePath,
                    height: 186
                )

                // Soft cinematic vignette so badges & heart button stay ultra-legible on any real photo
                LinearGradient(
                    colors: [.black.opacity(0.24), .clear, .black.opacity(0.32)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                VStack {
                    HStack {
                        // Top-left remaining stock pill (vibrant Coral Flash when <= 2 left!)
                        HStack(spacing: 4) {
                            if listing.availableQuantity <= 2 {
                                Image(systemName: "flame.fill")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundStyle(Color(hex: 0xFFE57A))
                            }
                            Text(FL.t("เหลือ \(listing.availableQuantity) ชุด", "\(listing.availableQuantity) left"))
                                .font(.caption2.weight(.heavy))
                                .foregroundStyle(.white)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background {
                            if listing.availableQuantity <= 2 {
                                FoodLoopColors.flashDealGradient
                            } else {
                                Color.black.opacity(0.45)
                            }
                        }
                        .background(listing.availableQuantity <= 2 ? AnyShapeStyle(Color.clear) : AnyShapeStyle(.ultraThinMaterial))
                        .clipShape(Capsule())

                        Spacer()

                        offerHighlightBadge
                    }
                    Spacer()

                    HStack {
                        // Bottom-left store verified chip over photo
                        HStack(spacing: 5) {
                            Image(systemName: "storefront.fill")
                                .font(.caption2)
                            Text(FL.providerName(listing.providerName))
                                .font(.caption2.weight(.bold))
                                .lineLimit(1)
                            Image(systemName: "checkmark.seal.fill")
                                .font(.caption2)
                                .foregroundStyle(Color(hex: 0x7CFF9E))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.black.opacity(0.46))
                        .background(.ultraThinMaterial)
                        .clipShape(Capsule())

                        Spacer()

                        if let onToggleFavorite {
                            FavoriteHeartButton(isFavorite: isFavorite, style: .glassCircle, action: onToggleFavorite)
                        }
                    }
                }
                .padding(12)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(FL.listingTitle(listing.title))
                        .flSingleLineCardTitle(size: 16, weight: .semibold, minScale: 0.80)
                        .foregroundStyle(FoodLoopColors.inkPrimary)

                    Spacer(minLength: 6)

                    // Clean right-aligned price (`฿45 ฿90` or `ฟรี`)
                    if listing.priceMode == .free {
                        Text(FL.t("ฟรี", "Free"))
                            .flSingleLineCardTitle(size: 16.5, weight: .bold)
                            .foregroundStyle(FoodLoopColors.leaf)
                            .fixedSize()
                    } else {
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Text(THBFormatter.format(satang: listing.offerPriceSatang))
                                .flSingleLineCardTitle(size: 16.5, weight: .bold)
                                .foregroundStyle(FoodLoopColors.inkPrimary)
                            if let original = listing.originalPriceSatang, original > listing.offerPriceSatang {
                                Text(THBFormatter.format(satang: original))
                                    .font(.caption)
                                    .strikethrough()
                                    .foregroundStyle(FoodLoopColors.mutedInk)
                            }
                        }
                        .fixedSize()
                    }
                }

                HStack(spacing: 6) {
                    Text(
                        FL.t(
                            "รับถึง \(BangkokDateFormatter.timeString(listing.pickupEndAt)) น.",
                            "Until \(FL.timeString(listing.pickupEndAt))"
                        )
                    )
                    .flSingleLineMeta(size: 12.5, weight: .regular)
                    .foregroundStyle(FoodLoopColors.inkSecondary)

                    Text("·")
                        .foregroundStyle(FoodLoopColors.mutedInk)

                    if let travelEstimate {
                        Text(travelEstimate.localizedCompactBadgeText)
                            .flSingleLineMeta(size: 12.5, weight: .regular)
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                    } else {
                        Text(distanceMeters.map(DistanceFormatter.format) ?? FL.zoneShortName(PilotCity.bangkok.zones.first(where: { $0.id == PilotCity.canonicalZoneId(listing.zoneId) })))
                            .flSingleLineMeta(size: 12.5, weight: .regular)
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                    }

                    Spacer(minLength: 4)

                    // Distinctive Savings & Unified Climate Impact Micro-Pills
                    HStack(spacing: 5) {
                        if listing.priceMode == .discounted,
                           let orig = listing.originalPriceSatang,
                           orig > listing.offerPriceSatang
                        {
                            Text(FL.t("ประหยัด \(THBFormatter.format(satang: orig - listing.offerPriceSatang))", "Save \(THBFormatter.format(satang: orig - listing.offerPriceSatang))"))
                                .font(.system(size: 10, weight: .heavy))
                                .foregroundStyle(FoodLoopColors.accentDeep)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(FoodLoopColors.cream)
                                .clipShape(Capsule())
                        }
                        HStack(spacing: 2.5) {
                            Image(systemName: "leaf.fill")
                                .font(.system(size: 8.5, weight: .bold))
                            Text(FoodLoopImpactMath.compactSavedBadge(forMeals: 1))
                                .font(.system(size: 9.5, weight: .bold))
                        }
                        .foregroundStyle(FoodLoopColors.forest)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 3)
                        .background(FoodLoopColors.mint.opacity(0.85))
                        .clipShape(Capsule())
                    }
                    .fixedSize()
                }

                // Inline Smart Allergen Protection Banner (when user has personal allergens saved)
                allergenAssessmentStrip
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
        }
        .background(FoodLoopColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(
                    allergenAssessment.isDirectConflict
                        ? FoodLoopColors.danger.opacity(0.48)
                        : FoodLoopColors.border,
                    lineWidth: allergenAssessment.isDirectConflict ? 1.4 : 1
                )
        )
        .shadow(
            color: colorScheme == .dark ? Color.black.opacity(0.32) : Color.black.opacity(0.06),
            radius: 14,
            x: 0,
            y: 6
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibleCardSummary)
        .accessibilityHint(FL.t("แตะเพื่อดูรายละเอียดและจองอาหาร", "Double tap to view details and reserve"))
    }

    private var accessibleCardSummary: String {
        let title = FL.listingTitle(listing.title)
        let store = FL.providerName(listing.providerName)
        let price = listing.priceMode == .free
            ? FL.t("แจกฟรี", "Free")
            : THBFormatter.format(satang: listing.offerPriceSatang)
        return FL.t(
            "\(title) จาก \(store), \(price), เหลือ \(listing.availableQuantity) ชุด",
            "\(title) from \(store), \(price), \(listing.availableQuantity) remaining"
        )
    }

    @ViewBuilder
    private var allergenAssessmentStrip: some View {
        switch allergenAssessment {
        case .noProfileConfigured:
            EmptyView()
        case .directConflict(let matched):
            let matchedNames = matched.map(FL.allergen).joined(separator: ", ")
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.shield.fill")
                    .font(.caption2.bold())
                Text(FL.t("ระวังภูมิแพ้ของคุณ: มี \(matchedNames)", "Allergen Alert: Contains \(matchedNames)"))
                    .flScaledFont(size: 11, weight: .bold)
                    .lineLimit(1)
            }
            .foregroundStyle(FoodLoopColors.danger)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(FoodLoopColors.dangerSurface)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        case .unverifiedListing:
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.caption2.bold())
                Text(FL.t("ร้านยังไม่ระบุสารก่อภูมิแพ้ · โปรดสอบถามหน้าร้าน", "Allergens undisclosed · Ask store before eating"))
                    .flScaledFont(size: 10.5, weight: .semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(FoodLoopColors.accentDeep)
            .padding(.horizontal, 10)
            .padding(.vertical, 5.5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(FoodLoopColors.cream)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        case .compatible:
            HStack(spacing: 5) {
                Image(systemName: "checkmark.shield.fill")
                    .flScaledFont(size: 10, weight: .bold)
                Text(FL.t("ไม่พบสารก่อภูมิแพ้ตามโปรไฟล์ของคุณ", "Matches your allergy profile"))
                    .flScaledFont(size: 10.5, weight: .semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(FoodLoopColors.forest)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(FoodLoopColors.mint.opacity(0.65))
            .clipShape(Capsule())
        }
    }

    private var offerHighlightBadge: some View {
        let isFree = listing.priceMode == .free
        let text: String = {
            if isFree {
                return FL.t("แจกฟรี", "Free ฿0")
            }
            if let pct = listing.verifiedDiscountPercent {
                return FL.t("ลด \(pct)%", "-\(pct)%")
            }
            return FL.t("ราคาพิเศษ", "Special")
        }()

        return Text(text)
            .font(.caption.weight(.heavy))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background {
                if isFree {
                    LinearGradient(
                        colors: [FoodLoopColors.leaf, FoodLoopColors.forestSolid],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                } else {
                    FoodLoopColors.flashDealGradient
                }
            }
            .clipShape(Capsule())
            .shadow(color: (isFree ? FoodLoopColors.leaf : FoodLoopColors.coralFlash).opacity(0.38), radius: 6, y: 3)
    }
}

struct HowFoodLoopWorksSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section(FL.t("FoodLoop ใช้งานยังไง?", "How FoodLoop Works")) {
                    Label(
                        FL.t(
                            "1. เลือกดูเมนูอร่อยที่ร้านใกล้คุณปล่อยฟรีหรือลดราคาพิเศษก่อนปิดร้าน",
                            "1. Browse fresh free or discounted meals from neighborhood spots before closing"
                        ),
                        systemImage: "magnifyingglass"
                    )
                    Label(
                        FL.t(
                            "2. เช็กเวลาทำเสร็จ วิธีเก็บ ข้อมูลภูมิแพ้ และเวลารับให้ชัวร์ก่อนกดจอง",
                            "2. Check prep time, storage, allergen info, and pickup window before booking"
                        ),
                        systemImage: "checkmark.shield.fill"
                    )
                    Label(
                        FL.t(
                            "3. กดจองเพื่อรับ QR รับอาหาร (มื้อฟรีไม่ต้องจ่าย / เมนูโปรจ่ายพร้อมเพย์พร้อมใช้โค้ดลดเพิ่มได้)",
                            "3. Reserve to get your pickup QR (free meals cost ฿0; deals support zero-fee PromptPay + vouchers)"
                        ),
                        systemImage: "qrcode"
                    )
                    Label(
                        FL.t(
                            "4. แวะไปรับที่หน้าร้าน ยื่น QR ให้พนักงานสแกน ก็อร่อยคุ้มและช่วยลดขยะอาหารได้ทันที!",
                            "4. Swing by the counter, let staff scan your QR, and enjoy a great meal with less waste!"
                        ),
                        systemImage: "hands.sparkles.fill"
                    )
                }

                Section(FL.t("สบายใจเรื่องความสะอาด", "Food Safety & Care")) {
                    Text(
                        FL.t(
                            "FoodLoop ช่วยเชื่อมคุณกับร้านอาหารและคาเฟ่ในชุมชนที่ผ่านการตรวจสอบแล้ว โดยทางร้านเป็นผู้ดูแลการปรุงและการเก็บรักษาอาหารโดยตรง หากพบปัญหาใด ๆ แจ้งทีมงานผ่านแอปได้ทันทีเลยนะ",
                            "FoodLoop connects you with vetted neighborhood cafés and kitchens, who prepare and store each meal directly. If anything ever looks off, let our team know right in the app."
                        )
                    )
                    .font(.footnote)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                }
            }
            .navigationTitle(FL.t("วิธีการใช้งาน", "How It Works"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(FL.t("เข้าใจแล้ว", "Got It")) { dismiss() }
                }
            }
        }
    }
}
