import MapKit
import SwiftUI

// MARK: - Store-Grouped Map Pin Model & Viewport Filtering Engine

/// Aggregates one or more active surplus listings belonging to the same merchant/store
/// into a single clean pin so dense Bangkok neighborhoods never suffer overlapping dish pins.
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

/// Pure, unit-testable grouping and bounding-box search engine for Bangkok Discovery Map.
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

// MARK: - 100% Offline Bangkok Cartography Data

private enum OfflineBangkokCartography {
    struct Landmark: Identifiable {
        let id: String
        let name: String
        let lat: Double
        let lng: Double
        let isMajor: Bool
    }

    struct ParkPolygon {
        let name: String
        let points: [(Double, Double)]
    }

    /// Geographic centerline of the Chao Phraya River winding through central Bangkok.
    static let chaoPhrayaRiver: [(Double, Double)] = [
        (13.860, 100.495), (13.835, 100.506), (13.812, 100.514),
        (13.790, 100.511), (13.771, 100.501), (13.757, 100.489),
        (13.744, 100.492), (13.733, 100.507), (13.720, 100.514),
        (13.703, 100.498), (13.688, 100.512), (13.672, 100.533),
        (13.662, 100.556), (13.645, 100.580)
    ]

    /// BTS Sukhumvit Line (Light Green) geographic corridor.
    static let btsSukhumvitLine: [(Double, Double)] = [
        (13.830, 100.569), (13.802, 100.554), (13.779, 100.544),
        (13.765, 100.538), (13.756, 100.533), (13.746, 100.534),
        (13.744, 100.548), (13.737, 100.561), (13.724, 100.578),
        (13.706, 100.601), (13.675, 100.608)
    ]

    /// BTS Silom Line (Dark Teal) geographic corridor.
    static let btsSilomLine: [(Double, Double)] = [
        (13.746, 100.529), (13.746, 100.534), (13.739, 100.539),
        (13.729, 100.534), (13.723, 100.529), (13.719, 100.518),
        (13.721, 100.498), (13.720, 100.470)
    ]

    /// MRT Blue Line (Sapphire Blue) geographic loop.
    static let mrtBlueLine: [(Double, Double)] = [
        (13.803, 100.535), (13.802, 100.554), (13.788, 100.574),
        (13.765, 100.569), (13.749, 100.563), (13.737, 100.561),
        (13.725, 100.546), (13.729, 100.536), (13.733, 100.528),
        (13.739, 100.517), (13.744, 100.500), (13.738, 100.483)
    ]

    /// Major arterial roads for authentic urban map texture.
    static let arterialRoads: [[(Double, Double)]] = [
        [(13.750, 100.485), (13.746, 100.535), (13.737, 100.561), (13.710, 100.610)], // Rama I -> Sukhumvit
        [(13.738, 100.516), (13.732, 100.530), (13.725, 100.552), (13.713, 100.585)], // Rama IV
        [(13.756, 100.510), (13.751, 100.545), (13.747, 100.585), (13.744, 100.625)], // Phetchaburi
        [(13.845, 100.562), (13.802, 100.559), (13.773, 100.553), (13.744, 100.548)], // Vibhavadi / Phaholyothin
        [(13.721, 100.514), (13.726, 100.542), (13.733, 100.560)],                   // Sathorn
        [(13.820, 100.530), (13.770, 100.522), (13.725, 100.515), (13.680, 100.502)] // Rama VI / West corridor
    ]

    static let parks: [ParkPolygon] = [
        ParkPolygon(name: "Lumphini Park", points: [
            (13.7345, 100.5385), (13.7345, 100.5450), (13.7275, 100.5450), (13.7275, 100.5385)
        ]),
        ParkPolygon(name: "Benjakitti Park", points: [
            (13.7330, 100.5555), (13.7330, 100.5605), (13.7260, 100.5605), (13.7260, 100.5555)
        ]),
        ParkPolygon(name: "Chatuchak Park", points: [
            (13.8120, 100.5510), (13.8120, 100.5595), (13.8030, 100.5595), (13.8030, 100.5510)
        ])
    ]

    static let landmarks: [Landmark] = [
        Landmark(id: "siam", name: "Siam", lat: 13.7465, lng: 100.5347, isMajor: true),
        Landmark(id: "samyan", name: "Samyan", lat: 13.7330, lng: 100.5285, isMajor: true),
        Landmark(id: "silom", name: "Silom · Sathorn", lat: 13.7260, lng: 100.5320, isMajor: true),
        Landmark(id: "asok", name: "Asok · Sukhumvit", lat: 13.7375, lng: 100.5610, isMajor: true),
        Landmark(id: "thonglor", name: "Thonglor", lat: 13.7245, lng: 100.5785, isMajor: true),
        Landmark(id: "ari", name: "Ari · Phaya Thai", lat: 13.7795, lng: 100.5445, isMajor: true),
        Landmark(id: "chatuchak", name: "Chatuchak", lat: 13.8025, lng: 100.5540, isMajor: true),
        Landmark(id: "bangrak", name: "Bang Rak", lat: 13.7235, lng: 100.5170, isMajor: false),
        Landmark(id: "oldtown", name: "Phra Nakhon", lat: 13.7565, lng: 100.4995, isMajor: false),
        Landmark(id: "thonburi", name: "Thon Buri", lat: 13.7240, lng: 100.4860, isMajor: false),
        Landmark(id: "rama9", name: "Rama IX", lat: 13.7580, lng: 100.5660, isMajor: false),
        Landmark(id: "onnut", name: "On Nut", lat: 13.7060, lng: 100.6010, isMajor: false)
    ]
}

// MARK: - 100% Offline Interactive Bangkok Discovery Map View

/// Interactive 100% offline Bangkok Vector Map Discovery view with:
/// - Custom SwiftUI Canvas rendering Bangkok's Chao Phraya River, parks, BTS/MRT transit corridors, and districts
/// - Smooth pan & pinch-to-zoom plus floating `+` / `−` / recenter controls (zero network tile requests)
/// - Merchant/store-grouped pins (1 clean pin per partner store showing best price + dish count)
/// - Floating "Search this area" button triggered when panning/zooming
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

    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedStoreId: String?
    @State private var quickFilter: MapQuickFilter = .all
    @State private var currentRegion: MKCoordinateRegion = Self.defaultCentralBangkokRegion
    @State private var baselineRegion: MKCoordinateRegion = Self.defaultCentralBangkokRegion
    @State private var searchedRegion: MKCoordinateRegion?
    @State private var showSearchThisAreaButton: Bool = false

    // Active drag & pinch gesture baselines
    @State private var dragStartCenter: CLLocationCoordinate2D?
    @State private var pinchStartSpan: MKCoordinateSpan?

    private static let defaultCentralBangkokRegion = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 13.7440, longitude: 100.5260),
        span: MKCoordinateSpan(latitudeDelta: 0.095, longitudeDelta: 0.095)
    )

    private static let fullBangkokRegion = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 13.7520, longitude: 100.5380),
        span: MKCoordinateSpan(latitudeDelta: 0.16, longitudeDelta: 0.16)
    )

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

    private func project(
        lat: Double,
        lng: Double,
        in size: CGSize,
        region: MKCoordinateRegion
    ) -> CGPoint {
        let aspect = max(0.35, size.width / max(1, size.height))
        let latSpan = max(0.012, region.span.latitudeDelta)
        let lngSpan = max(0.012, latSpan * aspect)
        let nx = (lng - (region.center.longitude - lngSpan * 0.5)) / lngSpan
        let ny = ((region.center.latitude + latSpan * 0.5) - lat) / latSpan
        return CGPoint(x: nx * size.width, y: ny * size.height)
    }

    var body: some View {
        let storeGroups = visibleStoreGroups
        let freeLabel = FL.t("ฟรี", "Free")

        ScrollViewReader { carouselProxy in
            ZStack(alignment: .bottom) {
                GeometryReader { geo in
                    let size = geo.size
                    let isDark = colorScheme == .dark

                    ZStack {
                        // 1. Offline Bangkok Vector Cartography Canvas
                        Canvas { context, canvasSize in
                            let bgColor = isDark ? Color(hex: 0x0C1712) : Color(hex: 0xEFECE2)
                            context.fill(Path(CGRect(origin: .zero, size: canvasSize)), with: .color(bgColor))

                            // Subtle geographic coordinate grid
                            let gridColor = isDark ? Color(hex: 0x162920) : Color(hex: 0xE5E0D3)
                            let gridStep = 0.02
                            let minLat = floor((currentRegion.center.latitude - currentRegion.span.latitudeDelta) / gridStep) * gridStep
                            let maxLat = ceil((currentRegion.center.latitude + currentRegion.span.latitudeDelta) / gridStep) * gridStep
                            let minLng = floor((currentRegion.center.longitude - currentRegion.span.longitudeDelta) / gridStep) * gridStep
                            let maxLng = ceil((currentRegion.center.longitude + currentRegion.span.longitudeDelta) / gridStep) * gridStep

                            var gridPath = Path()
                            var lat = minLat
                            while lat <= maxLat {
                                let p1 = project(lat: lat, lng: minLng, in: canvasSize, region: currentRegion)
                                let p2 = project(lat: lat, lng: maxLng, in: canvasSize, region: currentRegion)
                                gridPath.move(to: p1)
                                gridPath.addLine(to: p2)
                                lat += gridStep
                            }
                            var lng = minLng
                            while lng <= maxLng {
                                let p1 = project(lat: minLat, lng: lng, in: canvasSize, region: currentRegion)
                                let p2 = project(lat: maxLat, lng: lng, in: canvasSize, region: currentRegion)
                                gridPath.move(to: p1)
                                gridPath.addLine(to: p2)
                                lng += gridStep
                            }
                            context.stroke(gridPath, with: .color(gridColor), lineWidth: 0.7)

                            // Parks (Lumphini, Benjakitti, Chatuchak)
                            let parkFill = isDark ? Color(hex: 0x143323) : Color(hex: 0xCDEBD6)
                            let parkStroke = isDark ? Color(hex: 0x1F4D35) : Color(hex: 0xA8DAB9)
                            for park in OfflineBangkokCartography.parks {
                                var p = Path()
                                for (idx, pt) in park.points.enumerated() {
                                    let screenPt = project(lat: pt.0, lng: pt.1, in: canvasSize, region: currentRegion)
                                    if idx == 0 { p.move(to: screenPt) } else { p.addLine(to: screenPt) }
                                }
                                p.closeSubpath()
                                context.fill(p, with: .color(parkFill))
                                context.stroke(p, with: .color(parkStroke), lineWidth: 1.0)
                            }

                            // Chao Phraya River
                            var riverPath = Path()
                            for (idx, pt) in OfflineBangkokCartography.chaoPhrayaRiver.enumerated() {
                                let screenPt = project(lat: pt.0, lng: pt.1, in: canvasSize, region: currentRegion)
                                if idx == 0 { riverPath.move(to: screenPt) } else { riverPath.addLine(to: screenPt) }
                            }
                            let riverWidth = max(14, min(32, CGFloat(1.9 / max(0.04, currentRegion.span.latitudeDelta))))
                            context.stroke(
                                riverPath,
                                with: .color(isDark ? Color(hex: 0x112E3D) : Color(hex: 0xB8DFF0)),
                                style: StrokeStyle(lineWidth: riverWidth, lineCap: .round, lineJoin: .round)
                            )
                            context.stroke(
                                riverPath,
                                with: .color(isDark ? Color(hex: 0x183E52) : Color(hex: 0xCEEAF7)),
                                style: StrokeStyle(lineWidth: riverWidth * 0.48, lineCap: .round, lineJoin: .round)
                            )

                            // Major Arterial Roads
                            let roadColor = isDark ? Color(hex: 0x1E3328) : Color(hex: 0xDDD7C7)
                            for road in OfflineBangkokCartography.arterialRoads {
                                var rPath = Path()
                                for (idx, pt) in road.enumerated() {
                                    let screenPt = project(lat: pt.0, lng: pt.1, in: canvasSize, region: currentRegion)
                                    if idx == 0 { rPath.move(to: screenPt) } else { rPath.addLine(to: screenPt) }
                                }
                                context.stroke(
                                    rPath,
                                    with: .color(roadColor),
                                    style: StrokeStyle(lineWidth: 3.0, lineCap: .round, lineJoin: .round)
                                )
                            }

                            // Transit Corridors (BTS Sukhumvit, BTS Silom, MRT Blue)
                            let transitLines: [([(Double, Double)], Color)] = [
                                (OfflineBangkokCartography.mrtBlueLine, isDark ? Color(hex: 0x3B82F6).opacity(0.50) : Color(hex: 0x2563EB).opacity(0.45)),
                                (OfflineBangkokCartography.btsSilomLine, isDark ? Color(hex: 0x14B8A6).opacity(0.55) : Color(hex: 0x0F766E).opacity(0.48)),
                                (OfflineBangkokCartography.btsSukhumvitLine, isDark ? Color(hex: 0x22C55E).opacity(0.58) : Color(hex: 0x15803D).opacity(0.50))
                            ]
                            for (coords, color) in transitLines {
                                var tPath = Path()
                                for (idx, pt) in coords.enumerated() {
                                    let screenPt = project(lat: pt.0, lng: pt.1, in: canvasSize, region: currentRegion)
                                    if idx == 0 { tPath.move(to: screenPt) } else { tPath.addLine(to: screenPt) }
                                }
                                context.stroke(
                                    tPath,
                                    with: .color(color),
                                    style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round, dash: [6, 3])
                                )
                            }

                            // Bangkok District / Neighborhood Labels
                            for lm in OfflineBangkokCartography.landmarks {
                                let pt = project(lat: lm.lat, lng: lm.lng, in: canvasSize, region: currentRegion)
                                guard pt.x >= -40 && pt.x <= canvasSize.width + 40 && pt.y >= 70 && pt.y <= canvasSize.height - 90 else {
                                    continue
                                }
                                let dotRect = CGRect(x: pt.x - 2.5, y: pt.y - 2.5, width: 5, height: 5)
                                context.fill(
                                    Path(ellipseIn: dotRect),
                                    with: .color(isDark ? Color.white.opacity(0.32) : Color(hex: 0x4D5E54).opacity(0.45))
                                )
                                let text = Text(lm.name)
                                    .font(.system(size: lm.isMajor ? 11 : 9.5, weight: lm.isMajor ? .bold : .semibold, design: .rounded))
                                    .foregroundStyle(isDark ? Color(hex: 0x9BB3A5).opacity(0.75) : Color(hex: 0x4A5C51).opacity(0.80))
                                context.draw(text, at: CGPoint(x: pt.x, y: pt.y + 11), anchor: .top)
                            }
                        }

                        // 2. Interactive Store-Grouped Map Pins
                        ForEach(storeGroups) { group in
                            let pos = project(
                                lat: group.coordinate.latitude,
                                lng: group.coordinate.longitude,
                                in: size,
                                region: currentRegion
                            )
                            if pos.x >= -50 && pos.x <= size.width + 50 && pos.y >= 70 && pos.y <= size.height - 80 {
                                let isSelected = selectedStoreId == group.id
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
                                .position(x: pos.x, y: pos.y)
                                .zIndex(isSelected ? 20 : 2)
                                .accessibilityLabel(
                                    "\(FL.providerName(group.providerName)), \(group.priceBadgeText(freeLabel: freeLabel)), \(group.dishCount) dishes"
                                )
                            }
                        }
                    }
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 4)
                            .onChanged { value in
                                if dragStartCenter == nil {
                                    dragStartCenter = currentRegion.center
                                }
                                guard let startCenter = dragStartCenter else { return }
                                let aspect = max(0.35, size.width / max(1, size.height))
                                let latSpan = max(0.012, currentRegion.span.latitudeDelta)
                                let lngSpan = max(0.012, latSpan * aspect)
                                let dLat = (Double(value.translation.height) / max(1, Double(size.height))) * latSpan
                                let dLng = -(Double(value.translation.width) / max(1, Double(size.width))) * lngSpan
                                let newLat = min(13.95, max(13.58, startCenter.latitude + dLat))
                                let newLng = min(100.78, max(100.34, startCenter.longitude + dLng))
                                currentRegion = MKCoordinateRegion(
                                    center: CLLocationCoordinate2D(latitude: newLat, longitude: newLng),
                                    span: currentRegion.span
                                )
                            }
                            .onEnded { _ in
                                dragStartCenter = nil
                                evaluateRegionMoved()
                            }
                    )
                    .simultaneousGesture(
                        MagnifyGesture()
                            .onChanged { value in
                                if pinchStartSpan == nil {
                                    pinchStartSpan = currentRegion.span
                                }
                                guard let startSpan = pinchStartSpan else { return }
                                let scale = max(0.35, min(3.5, Double(value.magnification)))
                                let newDelta = min(0.28, max(0.018, startSpan.latitudeDelta / scale))
                                currentRegion = MKCoordinateRegion(
                                    center: currentRegion.center,
                                    span: MKCoordinateSpan(latitudeDelta: newDelta, longitudeDelta: newDelta)
                                )
                            }
                            .onEnded { _ in
                                pinchStartSpan = nil
                                evaluateRegionMoved()
                            }
                    )
                }
                .clipped()
                .overlay(alignment: .top) {
                    topFloatingControls(
                        storeCount: storeGroups.count,
                        dishCount: storeGroups.reduce(0) { $0 + $1.dishCount },
                        carouselProxy: carouselProxy
                    )
                }
                .overlay(alignment: .trailing) {
                    offlineMapZoomControls(carouselProxy: carouselProxy)
                }

                if !storeGroups.isEmpty {
                    bottomSyncedStoreCarousel(groups: storeGroups)
                } else {
                    emptyMapFilterBanner
                }
            }
            .onAppear {
                if let zone = activeZone {
                    let focused = MKCoordinateRegion(
                        center: CLLocationCoordinate2D(latitude: zone.latitude, longitude: zone.longitude),
                        span: MKCoordinateSpan(latitudeDelta: 0.068, longitudeDelta: 0.068)
                    )
                    currentRegion = focused
                    baselineRegion = focused
                } else {
                    currentRegion = Self.defaultCentralBangkokRegion
                    baselineRegion = Self.defaultCentralBangkokRegion
                }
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

    private func evaluateRegionMoved() {
        let anchor = searchedRegion ?? baselineRegion
        let moved = MapPinGroupingEngine.hasRegionSignificantlyChanged(from: anchor, to: currentRegion)
        withAnimation(FoodLoopSpring.snappy) {
            showSearchThisAreaButton = moved
        }
    }

    private func adjustZoom(factor: Double) {
        FoodLoopHaptics.selectionTick()
        let nextDelta = min(0.28, max(0.018, currentRegion.span.latitudeDelta * factor))
        withAnimation(FoodLoopSpring.snappy) {
            currentRegion = MKCoordinateRegion(
                center: currentRegion.center,
                span: MKCoordinateSpan(latitudeDelta: nextDelta, longitudeDelta: nextDelta)
            )
            mapCamera = .region(currentRegion)
        }
        evaluateRegionMoved()
    }

    private func offlineMapZoomControls(carouselProxy: ScrollViewProxy) -> some View {
        VStack(spacing: 8) {
            VStack(spacing: 0) {
                Button {
                    adjustZoom(factor: 0.72)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                        .frame(width: 36, height: 34)
                }
                .accessibilityLabel("Zoom in map")

                Divider().frame(width: 24)

                Button {
                    adjustZoom(factor: 1.38)
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                        .frame(width: 36, height: 34)
                }
                .accessibilityLabel("Zoom out map")
            }
            .background(FoodLoopColors.surface.opacity(0.96))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(FoodLoopColors.border, lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.14), radius: 8, y: 3)

            Button {
                clearAreaFilter(carouselProxy: carouselProxy)
            } label: {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(FoodLoopColors.forest)
                    .frame(width: 36, height: 36)
                    .background(FoodLoopColors.surface.opacity(0.96))
                    .clipShape(Circle())
                    .overlay(Circle().stroke(FoodLoopColors.border, lineWidth: 1))
                    .shadow(color: .black.opacity(0.14), radius: 8, y: 3)
            }
            .accessibilityLabel("Reset Bangkok map view")
        }
        .padding(.trailing, 14)
        .padding(.bottom, 120)
    }

    private func openStoreOrLeadDish(_ group: StoreMapPinGroup) {
        if group.dishCount > 1, let onSelectStore {
            onSelectStore(group.providerId)
        } else {
            onSelectListing(group.leadListing)
        }
    }

    private func applySearchThisArea(carouselProxy: ScrollViewProxy) {
        FoodLoopHaptics.mediumTap()
        let latest = currentRegion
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
        let bkkRegion = Self.fullBangkokRegion
        withAnimation(FoodLoopSpring.snappy) {
            searchedRegion = nil
            currentRegion = bkkRegion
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
                    let fallbackCenter = activeZone.map { GeoCoordinate(latitude: $0.latitude, longitude: $0.longitude) }
                        ?? GeoCoordinate(latitude: 13.7465, longitude: 100.5347)
                    let target = locationService.currentCoordinate ?? fallbackCenter
                    let nearRegion = MKCoordinateRegion(
                        center: target.clCoordinate,
                        span: MKCoordinateSpan(latitudeDelta: 0.042, longitudeDelta: 0.042)
                    )
                    withAnimation(FoodLoopSpring.snappy) {
                        currentRegion = nearRegion
                        mapCamera = .region(nearRegion)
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

            // Quick Filter Chips over Map + Offline Transit Legend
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

                    // Offline Vector Map Badge
                    HStack(spacing: 4) {
                        Image(systemName: "tram.fill")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(FoodLoopColors.forest)
                        Text("Offline Bangkok Map")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6.5)
                    .background(FoodLoopColors.surface.opacity(0.92))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(FoodLoopColors.border, lineWidth: 1))
                }
            }

            // Floating "Search this area" Pill when the user pans/zooms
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
                            let focused = MKCoordinateRegion(
                                center: group.coordinate.clCoordinate,
                                span: MKCoordinateSpan(latitudeDelta: 0.042, longitudeDelta: 0.042)
                            )
                            withAnimation(FoodLoopSpring.snappy) {
                                selectedStoreId = group.id
                                currentRegion = focused
                                mapCamera = .region(focused)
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
