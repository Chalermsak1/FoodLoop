import MapKit
import SwiftUI

// MARK: - Store-Grouped Map Pin Model & Viewport Filtering Engine

/// Aggregates one or more active surplus listings belonging to the same merchant/store
/// into a single clean MapKit pin so dense Bangkok neighborhoods never suffer overlapping dish pins.
public struct StoreMapPinGroup: Identifiable, Equatable, Sendable {
    public let id: String
    public let providerId: String
    public let providerName: String
    public let coordinate: GeoCoordinate
    public let listings: [FoodListing]

    public init(
        providerId: String,
        providerName: String,
        coordinate: GeoCoordinate,
        listings: [FoodListing]
    ) {
        self.id = providerId
        self.providerId = providerId
        self.providerName = providerName
        self.coordinate = coordinate
        self.listings = listings
    }

    public var leadListing: FoodListing {
        listings[0]
    }

    public var dishCount: Int {
        listings.count
    }

    public var totalAvailableUnits: Int {
        listings.reduce(0) { $0 + max(0, $1.availableQuantity) }
    }

    public var hasFreeMeal: Bool {
        listings.contains { $0.priceMode == .free }
    }

    public var lowestOfferSatang: Int {
        listings.map(\.offerPriceSatang).min() ?? 0
    }

    public var earliestPickupEndAt: Date {
        listings.map(\.pickupEndAt).min() ?? leadListing.pickupEndAt
    }

    public func priceBadgeText(freeLabel: String) -> String {
        if hasFreeMeal {
            return freeLabel
        }
        return THBFormatter.format(satang: lowestOfferSatang)
    }
}

/// Pure, unit-testable MapKit grouping and bounding-box search engine for Bangkok Discovery Map.
public enum MapPinGroupingEngine {
    /// Checks whether a coordinate falls inside the visible `MKCoordinateRegion` (with slight edge buffer).
    public static func region(
        _ region: MKCoordinateRegion,
        contains coordinate: GeoCoordinate,
        edgePaddingRatio: Double = 0.06
    ) -> Bool {
        let halfLat = (abs(region.span.latitudeDelta) * 0.5) * (1.0 + edgePaddingRatio)
        let halfLng = (abs(region.span.longitudeDelta) * 0.5) * (1.0 + edgePaddingRatio)
        let latDiff = abs(coordinate.latitude - region.center.latitude)
        let lngDiff = abs(coordinate.longitude - region.center.longitude)
        return latDiff <= halfLat && lngDiff <= halfLng
    }

    /// Detects meaningful user pan or zoom so "Search This Area" appears without jittery false positives.
    public static func hasRegionSignificantlyChanged(
        from baseline: MKCoordinateRegion,
        to current: MKCoordinateRegion
    ) -> Bool {
        let latShift = abs(current.center.latitude - baseline.center.latitude)
        let lngShift = abs(current.center.longitude - baseline.center.longitude)
        let latThreshold = max(0.0015, abs(baseline.span.latitudeDelta) * 0.12)
        let lngThreshold = max(0.0015, abs(baseline.span.longitudeDelta) * 0.12)
        if latShift > latThreshold || lngShift > lngThreshold {
            return true
        }
        let latZoomRatio = abs(current.span.latitudeDelta - baseline.span.latitudeDelta) / max(0.0001, abs(baseline.span.latitudeDelta))
        let lngZoomRatio = abs(current.span.longitudeDelta - baseline.span.longitudeDelta) / max(0.0001, abs(baseline.span.longitudeDelta))
        return latZoomRatio > 0.20 || lngZoomRatio > 0.20
    }

    /// Groups listings by `providerId` (optionally filtered to a visible map region) and orders
    /// each store's dishes deterministically (free/lowest price first, then soonest pickup cutoff).
    public static func groupByStore(
        _ listings: [FoodListing],
        within region: MKCoordinateRegion? = nil
    ) -> [StoreMapPinGroup] {
        let scoped: [FoodListing]
        if let region {
            scoped = listings.filter { Self.region(region, contains: $0.coordinate) }
        } else {
            scoped = listings
        }

        var buckets: [String: [FoodListing]] = [:]
        for item in scoped {
            buckets[item.providerId, default: []].append(item)
        }

        var groups: [StoreMapPinGroup] = []
        groups.reserveCapacity(buckets.count)

        for (providerId, rawItems) in buckets {
            let sortedDishes = rawItems.sorted { lhs, rhs in
                let lFree = lhs.priceMode == .free
                let rFree = rhs.priceMode == .free
                if lFree != rFree { return lFree && !rFree }
                if lhs.offerPriceSatang != rhs.offerPriceSatang {
                    return lhs.offerPriceSatang < rhs.offerPriceSatang
                }
                if lhs.pickupEndAt != rhs.pickupEndAt {
                    return lhs.pickupEndAt < rhs.pickupEndAt
                }
                return lhs.id < rhs.id
            }
            guard let lead = sortedDishes.first else { continue }
            groups.append(
                StoreMapPinGroup(
                    providerId: providerId,
                    providerName: lead.providerName,
                    coordinate: lead.coordinate,
                    listings: sortedDishes
                )
            )
        }

        return groups.sorted { lhs, rhs in
            if lhs.hasFreeMeal != rhs.hasFreeMeal {
                return lhs.hasFreeMeal && !rhs.hasFreeMeal
            }
            if lhs.lowestOfferSatang != rhs.lowestOfferSatang {
                return lhs.lowestOfferSatang < rhs.lowestOfferSatang
            }
            if lhs.earliestPickupEndAt != rhs.earliestPickupEndAt {
                return lhs.earliestPickupEndAt < rhs.earliestPickupEndAt
            }
            return lhs.providerName < rhs.providerName
        }
    }
}

// MARK: - Interactive Bangkok Discovery Map View

/// Interactive Grab/Airbnb-style Bangkok Map Discovery view with:
/// - Merchant/store-grouped pins (1 clean pin per partner store showing best price + dish count)
/// - Floating "ค้นหาในบริเวณนี้" ("Search This Area") button triggered when panning/zooming
/// - Floating quick-filter chips (`ทั้งหมด`, `ฟรี ฿0`, `ลดคุ้ม`, `เบเกอรี่`)
/// - Synced bottom store preview carousel with direct access to Dish Detail or Full Store Menu
struct BangkokDiscoveryMapView: View {
    let items: [FoodListing]
    let approvedProvidersCount: Int
    @Binding var mapCamera: MapCameraPosition
    let locationService: LocationService
    let activeZone: PilotZone?
    let onSelectListing: (FoodListing) -> Void
    let onSelectStore: ((String) -> Void)?
    let onOpenAllStores: () -> Void

    @State private var selectedStoreId: String?
    @State private var quickFilter: MapQuickFilter = .all
    @State private var visibleRegion: MKCoordinateRegion?
    @State private var baselineRegion: MKCoordinateRegion?
    @State private var searchedRegion: MKCoordinateRegion?
    @State private var showSearchThisAreaButton: Bool = false

    init(
        items: [FoodListing],
        approvedProvidersCount: Int,
        mapCamera: Binding<MapCameraPosition>,
        locationService: LocationService,
        activeZone: PilotZone?,
        onSelectListing: @escaping (FoodListing) -> Void,
        onSelectStore: ((String) -> Void)? = nil,
        onOpenAllStores: @escaping () -> Void
    ) {
        self.items = items
        self.approvedProvidersCount = approvedProvidersCount
        self._mapCamera = mapCamera
        self.locationService = locationService
        self.activeZone = activeZone
        self.onSelectListing = onSelectListing
        self.onSelectStore = onSelectStore
        self.onOpenAllStores = onOpenAllStores
    }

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

    private var visibleStoreGroups: [StoreMapPinGroup] {
        MapPinGroupingEngine.groupByStore(filteredItems, within: searchedRegion)
    }

    var body: some View {
        let storeGroups = visibleStoreGroups
        let freeLabel = FL.t("ฟรี", "Free")

        ScrollViewReader { carouselProxy in
            ZStack(alignment: .bottom) {
                Map(position: $mapCamera) {
                    ForEach(storeGroups) { group in
                        let isSelected = selectedStoreId == group.id
                        Annotation(
                            FL.providerName(group.providerName),
                            coordinate: group.coordinate.clCoordinate
                        ) {
                            Button {
                                FoodLoopHaptics.selectionTick()
                                withAnimation(FoodLoopSpring.snappy) {
                                    if selectedStoreId == group.id {
                                        openStoreOrLeadDish(group)
                                    } else {
                                        selectedStoreId = group.id
                                        carouselProxy.scrollTo(group.id, anchor: .center)
                                    }
                                }
                            } label: {
                                storePinView(group: group, freeLabel: freeLabel, isSelected: isSelected)
                            }
                            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.92, enableHaptic: false))
                            .accessibilityLabel(
                                FL.t(
                                    "ร้าน \(group.providerName) \(group.priceBadgeText(freeLabel: freeLabel)) มี \(group.dishCount) เมนู",
                                    "\(FL.providerName(group.providerName)), \(group.priceBadgeText(freeLabel: freeLabel)), \(group.dishCount) dishes"
                                )
                            )
                        }
                    }
                }
                .onMapCameraChange(frequency: .onEnd) { context in
                    let latest = context.region
                    visibleRegion = latest
                    if let anchor = searchedRegion ?? baselineRegion {
                        let moved = MapPinGroupingEngine.hasRegionSignificantlyChanged(from: anchor, to: latest)
                        withAnimation(FoodLoopSpring.snappy) {
                            showSearchThisAreaButton = moved
                        }
                    } else {
                        baselineRegion = latest
                    }
                }
                .mapControls {
                    MapCompass()
                    MapScaleView()
                }
                .overlay(alignment: .top) {
                    topFloatingControls(storeCount: storeGroups.count, dishCount: storeGroups.reduce(0) { $0 + $1.dishCount }, carouselProxy: carouselProxy)
                }

                if !storeGroups.isEmpty {
                    bottomSyncedStoreCarousel(groups: storeGroups)
                } else {
                    emptyMapFilterBanner
                }
            }
            .onAppear {
                if selectedStoreId == nil, let first = storeGroups.first {
                    selectedStoreId = first.id
                }
            }
            .onChange(of: quickFilter) { _, _ in
                if let first = visibleStoreGroups.first {
                    withAnimation(FoodLoopSpring.snappy) {
                        selectedStoreId = first.id
                        carouselProxy.scrollTo(first.id, anchor: .center)
                    }
                } else {
                    selectedStoreId = nil
                }
            }
        }
    }

    private func openStoreOrLeadDish(_ group: StoreMapPinGroup) {
        if group.dishCount > 1, let onSelectStore {
            onSelectStore(group.providerId)
        } else {
            onSelectListing(group.leadListing)
        }
    }

    private func applySearchThisArea(carouselProxy: ScrollViewProxy) {
        guard let latest = visibleRegion else { return }
        FoodLoopHaptics.mediumTap()
        withAnimation(FoodLoopSpring.snappy) {
            searchedRegion = latest
            baselineRegion = latest
            showSearchThisAreaButton = false
        }
        let updatedGroups = MapPinGroupingEngine.groupByStore(filteredItems, within: latest)
        if let first = updatedGroups.first {
            withAnimation(FoodLoopSpring.snappy) {
                selectedStoreId = first.id
                carouselProxy.scrollTo(first.id, anchor: .center)
            }
        } else {
            selectedStoreId = nil
        }
    }

    private func clearAreaFilter(carouselProxy: ScrollViewProxy) {
        FoodLoopHaptics.selectionTick()
        let bkkRegion = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 13.7563, longitude: 100.5380),
            span: MKCoordinateSpan(latitudeDelta: 0.24, longitudeDelta: 0.24)
        )
        withAnimation(FoodLoopSpring.snappy) {
            searchedRegion = nil
            baselineRegion = bkkRegion
            showSearchThisAreaButton = false
            mapCamera = .region(bkkRegion)
        }
        if let first = MapPinGroupingEngine.groupByStore(filteredItems, within: nil).first {
            selectedStoreId = first.id
            carouselProxy.scrollTo(first.id, anchor: .center)
        }
    }

    // MARK: - Merchant-Grouped Pin Badge

    private func storePinView(group: StoreMapPinGroup, freeLabel: String, isSelected: Bool) -> some View {
        let baseTint: Color = group.hasFreeMeal ? FoodLoopColors.leaf : FoodLoopColors.coralFlash

        return VStack(spacing: 1.5) {
            HStack(spacing: 4) {
                if isSelected {
                    Image(systemName: "storefront.fill")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(Color(hex: 0xFFE57A))
                }
                Text(group.priceBadgeText(freeLabel: freeLabel))
                    .font(.system(size: isSelected ? 12 : 10.5, weight: .heavy))
                    .foregroundStyle(.white)
                if group.dishCount > 1 {
                    Text("\(group.dishCount)")
                        .font(.system(size: isSelected ? 9.5 : 8.5, weight: .black, design: .rounded))
                        .foregroundStyle(isSelected ? Color(hex: 0x0B3D22) : baseTint)
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 1.5)
                        .background(isSelected ? Color(hex: 0xFFE57A) : Color.white.opacity(0.95))
                        .clipShape(Capsule())
                }
            }
            .padding(.horizontal, isSelected ? 11 : 9)
            .padding(.vertical, isSelected ? 6.5 : 5)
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
                    .stroke(isSelected ? Color(hex: 0xFFE57A) : Color.white.opacity(0.88), lineWidth: isSelected ? 2 : 1.2)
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

    // MARK: - Floating Top Filter, "Search This Area" & Recenter Bar

    private func topFloatingControls(storeCount: Int, dishCount: Int, carouselProxy: ScrollViewProxy) -> some View {
        VStack(alignment: .center, spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    FoodLoopHaptics.lightTap()
                    onOpenAllStores()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "storefront.fill")
                            .font(.caption.weight(.bold))
                        Text(
                            searchedRegion != nil
                                ? FL.t("ในบริเวณนี้ · \(storeCount) ร้าน (\(dishCount))", "In area · \(storeCount) stores (\(dishCount))")
                                : FL.t("\(storeCount) ร้าน · \(dishCount) เมนู", "\(storeCount) Stores · \(dishCount) Dishes")
                        )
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

                if searchedRegion != nil {
                    Button {
                        clearAreaFilter(carouselProxy: carouselProxy)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                            .frame(width: 30, height: 30)
                            .background(FoodLoopColors.surface.opacity(0.96))
                            .clipShape(Circle())
                            .overlay(Circle().stroke(FoodLoopColors.border, lineWidth: 1))
                            .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
                    }
                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.92, enableHaptic: false))
                    .accessibilityLabel(FL.t("ล้างขอบเขตแผนที่", "Clear map area filter"))
                }

                Spacer()

                Button {
                    FoodLoopHaptics.lightTap()
                    locationService.requestWhenInUseAndLocate()
                    let fallbackCenter = activeZone.map { GeoCoordinate(latitude: $0.latitude, longitude: $0.longitude) }
                        ?? GeoCoordinate(latitude: 13.7465, longitude: 100.5347)
                    let target = locationService.currentCoordinate ?? fallbackCenter
                    let nearRegion = MKCoordinateRegion(
                        center: target.clCoordinate,
                        span: MKCoordinateSpan(latitudeDelta: 0.035, longitudeDelta: 0.035)
                    )
                    withAnimation(FoodLoopSpring.snappy) {
                        mapCamera = .region(nearRegion)
                        visibleRegion = nearRegion
                        baselineRegion = nearRegion
                        searchedRegion = nearRegion
                        showSearchThisAreaButton = false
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

            // Floating "ค้นหาในบริเวณนี้" ("Search This Area") Pill when the user pans/zooms
            if showSearchThisAreaButton {
                Button {
                    applySearchThisArea(carouselProxy: carouselProxy)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.caption.weight(.bold))
                        Text(FL.t("ค้นหาในบริเวณนี้", "Search this area"))
                            .font(.caption.weight(.bold))
                    }
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(FoodLoopColors.surface.opacity(0.98))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(FoodLoopColors.forest.opacity(0.45), lineWidth: 1.3))
                    .shadow(color: Color.black.opacity(0.18), radius: 10, y: 4)
                }
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .padding(.top, 12)
        .padding(.horizontal, 14)
    }

    // MARK: - Bottom Synced Store Preview Carousel

    private func bottomSyncedStoreCarousel(groups: [StoreMapPinGroup]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(groups) { group in
                    let listing = group.leadListing
                    let isSelected = selectedStoreId == group.id
                    Button {
                        if isSelected {
                            openStoreOrLeadDish(group)
                        } else {
                            FoodLoopHaptics.selectionTick()
                            withAnimation(FoodLoopSpring.snappy) {
                                selectedStoreId = group.id
                                mapCamera = .region(
                                    MKCoordinateRegion(
                                        center: group.coordinate.clCoordinate,
                                        span: MKCoordinateSpan(latitudeDelta: 0.026, longitudeDelta: 0.026)
                                    )
                                )
                            }
                        }
                    } label: {
                        HStack(spacing: 12) {
                            ZStack(alignment: .bottomLeading) {
                                FoodListingImageView(
                                    category: listing.category,
                                    imagePath: listing.primaryImagePath,
                                    height: 82
                                )
                                .frame(width: 80)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                                if group.dishCount > 1 {
                                    Text(FL.t("\(group.dishCount) เมนู", "\(group.dishCount) dishes"))
                                        .font(.system(size: 9.5, weight: .heavy))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2.5)
                                        .background(Color.black.opacity(0.72))
                                        .clipShape(Capsule())
                                        .padding(5)
                                }
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 5) {
                                    FoodLoopBadge(
                                        group.hasFreeMeal
                                            ? .free
                                            : .discounted(percentOff: listing.verifiedDiscountPercent),
                                        compact: true
                                    )
                                    Spacer()
                                    Text(FL.t("เหลือ \(group.totalAvailableUnits)", "\(group.totalAvailableUnits) left"))
                                        .font(.caption2.bold())
                                        .foregroundStyle(group.totalAvailableUnits <= 2 ? FoodLoopColors.coralFlash : FoodLoopColors.forest)
                                }

                                HStack(spacing: 4) {
                                    Text(FL.providerName(group.providerName))
                                        .font(.subheadline.bold())
                                        .foregroundStyle(FoodLoopColors.inkPrimary)
                                        .lineLimit(1)
                                    Image(systemName: "checkmark.seal.fill")
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(FoodLoopColors.leaf)
                                }

                                Text(
                                    FL.t(
                                        "\(listing.title) · ถึง \(BangkokDateFormatter.timeString(group.earliestPickupEndAt)) น.",
                                        "\(FL.listingTitle(listing.title)) · Until \(FL.timeString(group.earliestPickupEndAt))"
                                    )
                                )
                                .font(.caption2)
                                .foregroundStyle(FoodLoopColors.inkSecondary)
                                .lineLimit(1)

                                if isSelected {
                                    HStack(spacing: 4) {
                                        Text(
                                            group.dishCount > 1
                                                ? FL.t("แตะอีกครั้งเพื่อดูครบ \(group.dishCount) เมนูของร้าน →", "Tap again to view all \(group.dishCount) store dishes →")
                                                : FL.t("แตะอีกครั้งเพื่อดูรายละเอียดและจอง →", "Tap again to view & reserve →")
                                        )
                                        .font(.system(size: 10.5, weight: .bold))
                                        .foregroundStyle(FoodLoopColors.forest)
                                    }
                                    .padding(.top, 1)
                                }
                            }
                        }
                        .padding(10)
                        .frame(width: 306)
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
                    .id(group.id)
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
            Text(
                searchedRegion != nil
                    ? FL.t("ยังไม่มีร้านเปิดรับในบริเวณแผนที่นี้", "No open stores in this map area")
                    : FL.t("ไม่มีหมวดนี้ในบริเวณที่เลือก", "No matching pins in this area")
            )
            .font(.caption.weight(.semibold))
            .foregroundStyle(FoodLoopColors.inkPrimary)
            Spacer()
            Button(FL.t("ดูทั้งหมด", "Show All")) {
                withAnimation(FoodLoopSpring.snappy) {
                    quickFilter = .all
                    searchedRegion = nil
                    showSearchThisAreaButton = false
                }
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
