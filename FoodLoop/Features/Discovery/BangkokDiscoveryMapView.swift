import MapKit
import SwiftUI

/// Interactive Grab/Airbnb-style Bangkok Map Discovery view with:
/// - Floating quick-filter chips (`ทั้งหมด`, `ฟรี ฿0`, `ลดราคา`, `เบเกอรี่`)
/// - Pin selection state that highlights the pin in emerald-gold and syncs the bottom preview carousel
/// - One-tap "Near Me" recenter control + full partner directory trigger
struct BangkokDiscoveryMapView: View {
    let items: [FoodListing]
    let approvedProvidersCount: Int
    @Binding var mapCamera: MapCameraPosition
    let locationService: LocationService
    let activeZone: PilotZone?
    let onSelectListing: (FoodListing) -> Void
    let onOpenAllStores: () -> Void

    @State private var selectedPinId: String?
    @State private var quickFilter: MapQuickFilter = .all

    enum MapQuickFilter: String, CaseIterable, Identifiable {
        case all
        case free
        case discounted
        case bakery

        var id: String { rawValue }

        @MainActor
        var title: String {
            switch self {
            case .all: return FL.t("ทั้งหมด", "All")
            case .free: return FL.t("ฟรี ฿0", "Free ฿0")
            case .discounted: return FL.t("ลดคุ้ม", "Deals")
            case .bakery: return FL.t("เบเกอรี่", "Bakery")
            }
        }

        var icon: String {
            switch self {
            case .all: return "sparkles"
            case .free: return "gift.fill"
            case .discounted: return "flame.fill"
            case .bakery: return "birthday.cake.fill"
            }
        }
    }

    private var filteredItems: [FoodListing] {
        switch quickFilter {
        case .all:
            return items
        case .free:
            return items.filter { $0.priceMode == .free }
        case .discounted:
            return items.filter { $0.priceMode == .discounted }
        case .bakery:
            return items.filter { $0.category == .bakery }
        }
    }

    var body: some View {
        let visibleItems = filteredItems
        let freeLabel = FL.t("ฟรี", "Free")

        ScrollViewReader { carouselProxy in
            ZStack(alignment: .bottom) {
                Map(position: $mapCamera) {
                    ForEach(visibleItems) { listing in
                        let isSelected = selectedPinId == listing.id
                        Annotation(
                            FL.listingTitle(listing.title),
                            coordinate: listing.coordinate.clCoordinate
                        ) {
                            Button {
                                FoodLoopHaptics.selectionTick()
                                withAnimation(FoodLoopSpring.snappy) {
                                    if selectedPinId == listing.id {
                                        onSelectListing(listing)
                                    } else {
                                        selectedPinId = listing.id
                                        carouselProxy.scrollTo(listing.id, anchor: .center)
                                    }
                                }
                            } label: {
                                mapPinView(listing: listing, freeLabel: freeLabel, isSelected: isSelected)
                            }
                            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.92, enableHaptic: false))
                        }
                    }
                }
                .mapControls {
                    MapCompass()
                    MapScaleView()
                }
                .overlay(alignment: .top) {
                    topFloatingControls(visibleCount: visibleItems.count)
                }

                if !visibleItems.isEmpty {
                    bottomSyncedCarousel(items: visibleItems)
                } else {
                    emptyMapFilterBanner
                }
            }
            .onAppear {
                if selectedPinId == nil, let first = visibleItems.first {
                    selectedPinId = first.id
                }
            }
            .onChange(of: quickFilter) { _, _ in
                if let first = filteredItems.first {
                    withAnimation(FoodLoopSpring.snappy) {
                        selectedPinId = first.id
                        carouselProxy.scrollTo(first.id, anchor: .center)
                    }
                } else {
                    selectedPinId = nil
                }
            }
        }
    }

    // MARK: - Pin Badge

    private func mapPinView(listing: FoodListing, freeLabel: String, isSelected: Bool) -> some View {
        let baseTint: Color = listing.priceMode == .free ? FoodLoopColors.leaf : FoodLoopColors.coralFlash

        return VStack(spacing: 1.5) {
            HStack(spacing: 3.5) {
                if isSelected {
                    Image(systemName: "sparkles")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Color(hex: 0xFFE57A))
                }
                Text(listing.priceMode == .free ? freeLabel : THBFormatter.format(satang: listing.offerPriceSatang))
                    .font(.system(size: isSelected ? 12 : 10.5, weight: .heavy))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, isSelected ? 12 : 9.5)
            .padding(.vertical, isSelected ? 7 : 5.5)
            .background {
                if isSelected {
                    FoodLoopColors.emeraldSignatureGradient
                } else {
                    baseTint
                }
            }
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .stroke(isSelected ? Color(hex: 0xFFE57A) : Color.white.opacity(0.85), lineWidth: isSelected ? 2 : 1.2)
            )
            .shadow(color: Color.black.opacity(isSelected ? 0.34 : 0.22), radius: isSelected ? 9 : 5, y: 3)

            Image(systemName: "triangle.fill")
                .flScaledFont(size: isSelected ? 9 : 7.5)
                .rotationEffect(.degrees(180))
                .foregroundStyle(isSelected ? FoodLoopColors.forestDeep : baseTint)
        }
        .scaleEffect(isSelected ? 1.14 : 1.0)
        .zIndex(isSelected ? 10 : 1)
    }

    // MARK: - Floating Top Filter & Recenter Bar

    private func topFloatingControls(visibleCount: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    FoodLoopHaptics.lightTap()
                    onOpenAllStores()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "storefront.fill")
                            .font(.caption.weight(.bold))
                        Text(FL.t("\(approvedProvidersCount) ร้าน · \(visibleCount) จุด", "\(approvedProvidersCount) Stores · \(visibleCount) Pins"))
                            .font(.caption.weight(.bold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(FoodLoopColors.forest)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(FoodLoopColors.surface.opacity(0.96))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(FoodLoopColors.border, lineWidth: 1))
                    .shadow(color: .black.opacity(0.14), radius: 8, y: 3)
                }
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.95, enableHaptic: false))

                Spacer()

                Button {
                    FoodLoopHaptics.lightTap()
                    locationService.requestWhenInUseAndLocate()
                    let fallbackCenter = activeZone.map { GeoCoordinate(latitude: $0.latitude, longitude: $0.longitude) }
                        ?? GeoCoordinate(latitude: 13.7465, longitude: 100.5347)
                    let target = locationService.currentCoordinate ?? fallbackCenter
                    withAnimation(FoodLoopSpring.snappy) {
                        mapCamera = .region(
                            MKCoordinateRegion(
                                center: target.clCoordinate,
                                span: MKCoordinateSpan(latitudeDelta: 0.035, longitudeDelta: 0.035)
                            )
                        )
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "location.fill")
                            .font(.caption.weight(.bold))
                        Text(FL.t("ใกล้ฉัน", "Near Me"))
                            .font(.caption.weight(.bold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(FoodLoopColors.emeraldSignatureGradient)
                    .clipShape(Capsule())
                    .shadow(color: FoodLoopColors.forestDeep.opacity(0.28), radius: 8, y: 3)
                }
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
            }

            // Quick Filter Chips over Map
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(MapQuickFilter.allCases) { chip in
                        let isSelected = quickFilter == chip
                        Button {
                            FoodLoopHaptics.selectionTick()
                            withAnimation(FoodLoopSpring.snappy) {
                                quickFilter = chip
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: chip.icon)
                                    .font(.system(size: 10, weight: .bold))
                                Text(chip.title)
                                    .font(.caption.weight(.bold))
                            }
                            .foregroundStyle(isSelected ? .white : FoodLoopColors.inkPrimary)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6.5)
                            .background {
                                if isSelected {
                                    FoodLoopColors.emeraldSignatureGradient
                                } else {
                                    FoodLoopColors.surface.opacity(0.95)
                                }
                            }
                            .clipShape(Capsule())
                            .overlay(
                                Capsule()
                                    .stroke(isSelected ? Color.clear : FoodLoopColors.border, lineWidth: 1)
                            )
                            .shadow(color: .black.opacity(0.10), radius: 5, y: 2)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(.top, 12)
        .padding(.horizontal, 14)
    }

    // MARK: - Bottom Synced Preview Carousel

    private func bottomSyncedCarousel(items: [FoodListing]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(items) { listing in
                    let isSelected = selectedPinId == listing.id
                    Button {
                        if isSelected {
                            onSelectListing(listing)
                        } else {
                            FoodLoopHaptics.selectionTick()
                            withAnimation(FoodLoopSpring.snappy) {
                                selectedPinId = listing.id
                                mapCamera = .region(
                                    MKCoordinateRegion(
                                        center: listing.coordinate.clCoordinate,
                                        span: MKCoordinateSpan(latitudeDelta: 0.028, longitudeDelta: 0.028)
                                    )
                                )
                            }
                        }
                    } label: {
                        HStack(spacing: 12) {
                            FoodListingImageView(
                                category: listing.category,
                                imagePath: listing.primaryImagePath,
                                height: 78
                            )
                            .frame(width: 78)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    FoodLoopBadge(
                                        listing.priceMode == .free
                                            ? .free
                                            : .discounted(percentOff: listing.verifiedDiscountPercent),
                                        compact: true
                                    )
                                    Spacer()
                                    Text(FL.t("เหลือ \(listing.availableQuantity)", "\(listing.availableQuantity) left"))
                                        .font(.caption2.bold())
                                        .foregroundStyle(listing.availableQuantity <= 2 ? FoodLoopColors.coralFlash : FoodLoopColors.forest)
                                }
                                Text(FL.listingTitle(listing.title))
                                    .font(.subheadline.bold())
                                    .foregroundStyle(FoodLoopColors.inkPrimary)
                                    .lineLimit(1)
                                Text(
                                    FL.t(
                                        "\(listing.providerName) · รับถึง \(BangkokDateFormatter.timeString(listing.pickupEndAt)) น.",
                                        "\(FL.providerName(listing.providerName)) · Until \(FL.timeString(listing.pickupEndAt))"
                                    )
                                )
                                .font(.caption2)
                                .foregroundStyle(FoodLoopColors.inkSecondary)
                                .lineLimit(1)

                                if isSelected {
                                    HStack(spacing: 4) {
                                        Text(FL.t("แตะอีกครั้งเพื่อดูรายละเอียดและจอง →", "Tap again to view & reserve →"))
                                            .font(.system(size: 10.5, weight: .bold))
                                            .foregroundStyle(FoodLoopColors.forest)
                                    }
                                    .padding(.top, 1)
                                }
                            }
                        }
                        .padding(10)
                        .frame(width: 298)
                        .background(FoodLoopColors.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(
                                    isSelected ? FoodLoopColors.forest : FoodLoopColors.border,
                                    lineWidth: isSelected ? 2 : 1
                                )
                        )
                        .shadow(color: Color.black.opacity(isSelected ? 0.16 : 0.08), radius: isSelected ? 14 : 8, y: 5)
                    }
                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
                    .id(listing.id)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
    }

    private var emptyMapFilterBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "map.fill")
                .foregroundStyle(FoodLoopColors.forest)
            Text(FL.t("ไม่มีหมวดนี้ในบริเวณที่เลือก", "No matching pins in this area"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(FoodLoopColors.inkPrimary)
            Spacer()
            Button(FL.t("ดูทั้งหมด", "Show All")) {
                withAnimation(FoodLoopSpring.snappy) { quickFilter = .all }
            }
            .font(.caption.weight(.bold))
            .foregroundStyle(FoodLoopColors.forest)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(FoodLoopColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(FoodLoopColors.border, lineWidth: 1))
        .shadow(color: .black.opacity(0.14), radius: 10, y: 4)
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
    }
}
