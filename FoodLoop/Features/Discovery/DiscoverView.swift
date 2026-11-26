import MapKit
import SwiftUI
import TipKit

/// 02 · Discover screen refined to match UX/UI Concept Pack v1.0 (Page 2)
/// with charming editorial illustrations, pastel circular filter bubbles, tactile spring
/// choreography, MapKit + List discovery, and manual Zone fallback (T-11).
public struct DiscoverView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Bindable var session: AppSessionViewModel
    @State private var viewModel: DiscoveryViewModel
    @State private var showMapMode: Bool = false
    @State private var showHowItWorks: Bool = false
    @State private var selectedListing: FoodListing?
    @State private var selectedProvider: ProviderProfile?
    @State private var showAllStoresSheet: Bool = false
    @State private var presentedPromotionsHubTab: PromotionsHubTab?
    @State private var showDistrictPicker: Bool = false
    @State private var simulationBannerTarget: Reservation?
    @State private var previewPromptPayListing: FoodListing?
    @State private var simStore = FoodPreparationSimulationStore.shared
    @State private var showCityImpact: Bool = false
    @State private var cityImpactSummary: ImpactSummary = .empty
    @State private var activeReservations: [Reservation] = []
    @State private var quickPass: PickupPass?
    @State private var quickFallbackRes: Reservation?
    @State private var toastMessage: (icon: String, text: String, tint: Color)?
    @Namespace private var categoryNamespace
    @State private var mapCamera: MapCameraPosition = .region(
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 13.7563, longitude: 100.5380),
            span: MKCoordinateSpan(latitudeDelta: 0.24, longitudeDelta: 0.24)
        )
    )

    public init(session: AppSessionViewModel, startInMapMode: Bool = false) {
        self.session = session
        _viewModel = State(
            initialValue: DiscoveryViewModel(
                listingRepository: session.dependencies.listingRepository,
                providerRepository: session.dependencies.providerRepository
            )
        )
        _showMapMode = State(initialValue: startInMapMode)
    }

    private var activeZone: PilotZone? {
        guard let z = viewModel.filter.zoneId else { return nil }
        return PilotCity.zone(cityId: viewModel.filter.cityId, zoneId: z)
    }

    private var userPersonalAllergens: [String] {
        session.currentUser?.personalAllergens ?? []
    }

    /// Only surfaces the floating pickup notification bar while an order is genuinely active
    /// and awaiting collection — hides immediately once delivery/pickup is finalized (`.pickedUp` or `.handedOver`).
    private var liveActivePickupReservation: Reservation? {
        activeReservations.first { res in
            res.status == .confirmed && simStore.stage(for: res) != .handedOver
        }
    }

    private var storeCountsByZone: [String: Int] {
        var counts: [String: Int] = [:]
        for prov in viewModel.approvedProviders {
            let key = PilotCity.canonicalZoneId(prov.zoneId)
            counts[key, default: 0] += 1
        }
        return counts
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if session.isOfflineRestricted {
                    OfflineBannerView()
                }

                // Clean Header matching Screen 2 (`กรุงเทพมหานคร ⌄` + Map toggle + Tips bell)
                topLocationHeader

                if showMapMode {
                    mapDiscoveryView
                        .transition(.opacity.combined(with: .scale(scale: 0.98)))
                } else {
                    listDiscoveryView
                        .transition(.opacity)
                }
            }
            .background(Color(hex: 0xFAFBF9))
            .navigationBarHidden(true)
            .overlay(alignment: .top) {
                if let toast = toastMessage {
                    FoodLoopToastBanner(icon: toast.icon, message: toast.text, tint: toast.tint)
                        .padding(.top, 58)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .overlay(alignment: .bottom) {
                if let activeRes = liveActivePickupReservation, !showMapMode {
                    activePickupBanner(activeRes)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 10)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(FoodLoopSpring.snappy, value: liveActivePickupReservation?.id)
            .navigationDestination(item: $selectedListing) { listing in
                ListingDetailView(listing: listing, session: session)
            }
            .navigationDestination(item: $quickPass) { pass in
                PickupPassView(pass: pass, session: session)
            }
            .navigationDestination(item: $quickFallbackRes) { res in
                PickupPassView(reservation: res, rawPickupToken: nil, session: session)
            }
            .navigationDestination(isPresented: $showCityImpact) {
                ImpactDashboardView(session: session, scope: .city(cityId: viewModel.filter.cityId))
            }
            .sheet(isPresented: $showHowItWorks) {
                HowFoodLoopWorksSheet()
            }
            .sheet(item: $presentedPromotionsHubTab) { initialTab in
                PromotionsHubSheet(
                    allListings: viewModel.allCityListings.isEmpty ? viewModel.listings : viewModel.allCityListings,
                    partnerCount: max(5, viewModel.approvedProviders.count),
                    cityRescuedUnits: cityImpactSummary.totalUnits,
                    initialTab: initialTab,
                    onSelectAction: { action in
                        applyPromotionAction(action)
                    },
                    onOpenHowItWorks: {
                        showHowItWorks = true
                    }
                )
            }
            .sheet(item: $selectedProvider) { provider in
                PartnerRestaurantMenuSheet(
                    provider: provider,
                    listings: viewModel.allListingsForProvider(provider.id),
                    session: session,
                    onSelectListing: { chosen in
                        selectedProvider = nil
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                            selectedListing = chosen
                        }
                    }
                )
            }
            .sheet(isPresented: $showAllStoresSheet) {
                AllRestaurantsDirectorySheet(
                    providers: viewModel.approvedProviders,
                    allListingsForProvider: { viewModel.allListingsForProvider($0) },
                    session: session,
                    initialZoneId: viewModel.filter.zoneId
                )
            }
            .sheet(isPresented: $showDistrictPicker) {
                BangkokDistrictPickerSheet(
                    title: FL.t("เลือกเขตในกรุงเทพฯ (50 เขต)", "Choose Bangkok District (50)"),
                    allowAllDistricts: true,
                    selectedZoneId: viewModel.filter.zoneId,
                    storeCountsByZone: storeCountsByZone
                ) { chosenZone in
                    withAnimation(FoodLoopSpring.snappy) {
                        viewModel.filter.zoneId = chosenZone?.id
                    }
                    if let chosenZone {
                        mapCamera = .region(MKCoordinateRegion(
                            center: chosenZone.coordinate,
                            span: MKCoordinateSpan(latitudeDelta: 0.04, longitudeDelta: 0.04)
                        ))
                    } else {
                        mapCamera = .region(MKCoordinateRegion(
                            center: CLLocationCoordinate2D(latitude: 13.7563, longitude: 100.5380),
                            span: MKCoordinateSpan(latitudeDelta: 0.24, longitudeDelta: 0.24)
                        ))
                    }
                    Task { await session.selectCity(PilotCity.bangkok.id, zoneId: chosenZone?.id) }
                }
            }
            .task(id: viewModel.filter) {
                await viewModel.observeStream()
            }
            .task(id: viewModel.filter.cityId) {
                await viewModel.loadProviders(cityId: viewModel.filter.cityId)
                cityImpactSummary = (try? await session.dependencies.impactRepository.fetchCityImpact(cityId: viewModel.filter.cityId)) ?? .empty
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("--preview-districts") && !showDistrictPicker {
                    try? await Task.sleep(for: .milliseconds(300))
                    showDistrictPicker = true
                } else if ProcessInfo.processInfo.arguments.contains("--preview-promptpay"),
                          previewPromptPayListing == nil,
                          let discounted = viewModel.allCityListings.first(where: { $0.priceMode == .discounted && $0.isBookable() })
                {
                    try? await Task.sleep(for: .milliseconds(350))
                    previewPromptPayListing = discounted
                } else if ProcessInfo.processInfo.arguments.contains("--preview-allergen-detail"),
                          selectedListing == nil
                {
                    let personal = session.currentUser?.personalAllergens ?? ["ถั่วลิสง"]
                    let match = viewModel.allCityListings.first(where: {
                        $0.isBookable() && AllergenSafetyEngine.assess(listing: $0, personalAllergens: personal).isDirectConflict
                    }) ?? viewModel.allCityListings.first(where: { $0.isBookable() })
                    if let match {
                        try? await Task.sleep(for: .milliseconds(350))
                        selectedListing = match
                    }
                } else if ProcessInfo.processInfo.arguments.contains("--preview-listing-detail"),
                          selectedListing == nil
                {
                    let match = viewModel.allCityListings.first(where: { $0.id == "list_samyan_shortcake" })
                        ?? viewModel.allCityListings.first(where: { $0.isBookable() })
                    if let match {
                        try? await Task.sleep(for: .milliseconds(350))
                        selectedListing = match
                    }
                } else if ProcessInfo.processInfo.arguments.contains("--preview-restaurant-menu"),
                          selectedProvider == nil
                {
                    let match = viewModel.approvedProviders.first(where: { $0.id == "prov_samyan_bake" })
                        ?? viewModel.approvedProviders.first
                    if let match {
                        try? await Task.sleep(for: .milliseconds(350))
                        selectedProvider = match
                    }
                } else if ProcessInfo.processInfo.arguments.contains("--preview-all-restaurants"),
                          !showAllStoresSheet
                {
                    try? await Task.sleep(for: .milliseconds(350))
                    showAllStoresSheet = true
                } else if ProcessInfo.processInfo.arguments.contains("--preview-promo-hub"),
                          presentedPromotionsHubTab == nil
                {
                    try? await Task.sleep(for: .milliseconds(350))
                    presentedPromotionsHubTab = .campaigns
                } else if ProcessInfo.processInfo.arguments.contains("--preview-coupon-vault"),
                          presentedPromotionsHubTab == nil
                {
                    try? await Task.sleep(for: .milliseconds(350))
                    presentedPromotionsHubTab = .vouchers
                }
                #endif
            }
            .task(id: session.currentUser?.id) {
                guard let uid = session.currentUser?.id else {
                    activeReservations = []
                    return
                }
                do {
                    for try await list in session.dependencies.reservationRepository.observeMyReservations(seekerUid: uid) {
                        withAnimation(FoodLoopSpring.bouncy) {
                            activeReservations = list
                        }
                        #if DEBUG
                        if ProcessInfo.processInfo.arguments.contains("--preview-simulation"),
                           simulationBannerTarget == nil,
                           let firstActive = list.first(where: { $0.status == .confirmed })
                        {
                            simulationBannerTarget = firstActive
                        } else if ProcessInfo.processInfo.arguments.contains("--preview-pickup-pass"),
                                  quickPass == nil,
                                  let firstActive = list.first(where: { $0.status == .confirmed })
                        {
                            let token = await session.dependencies.reservationRepository.cachedPickupToken(for: firstActive.id) ?? "demo_offline_qr_token_\(firstActive.id)"
                            let coord = viewModel.allCityListings.first(where: { $0.id == firstActive.listingId })?.coordinate
                            let pass = PickupPass(reservation: firstActive, rawPickupToken: token, isIdempotentReplay: false)
                            OfflinePickupPassCache.shared.save(pass: pass, coordinate: coord)
                            quickPass = pass
                        }
                        #endif
                    }
                } catch {}
            }
            .onAppear {
                viewModel.filter.cityId = session.selectedCityId
                viewModel.filter.zoneId = session.selectedZoneId
                #if DEBUG
                let args = ProcessInfo.processInfo.arguments
                if args.contains("--preview-districts") {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        showDistrictPicker = true
                    }
                } else if args.contains("--preview-impact-3d") {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                        showCityImpact = true
                    }
                }
                #endif
            }
            .sheet(item: $previewPromptPayListing) { discounted in
                PromptPayCheckoutSheet(
                    listing: discounted,
                    quantity: 1,
                    requestId: UUID().uuidString,
                    session: session
                ) { pass, _ in
                    quickPass = pass
                }
            }
            .sheet(item: $simulationBannerTarget) { res in
                let matchedListing = viewModel.allCityListings.first(where: { $0.id == res.listingId })
                FoodHandoverSimulationSheet(
                    reservation: res,
                    rawPickupToken: nil,
                    storageMethod: matchedListing?.storageMethod ?? .chilledBelow5C,
                    perspective: .seeker,
                    listing: matchedListing,
                    listingRepository: session.dependencies.listingRepository,
                    userCoordinate: session.locationService.currentCoordinate,
                    fallbackZoneId: session.selectedZoneId,
                    onCommitRealHandover: nil,
                    onReleaseReservation: {
                        await releaseReservationForNeighbors(res)
                    }
                )
            }
        }
    }

    // MARK: - Top Header (PDF Screen 2)

    private var topLocationHeader: some View {
        let useStackedHeader = dynamicTypeSize.isAccessibilitySize || dynamicTypeSize >= .xxLarge
        return Group {
            if useStackedHeader {
                VStack(alignment: .leading, spacing: 8) {
                    districtSelectorButton
                    HStack(spacing: 8) {
                        mapModeToggleButton
                        JudgeRoleQuickSwitchPill(session: session)
                        Spacer(minLength: 4)
                        FoodLoopLanguageTogglePill(compact: true)
                    }
                }
            } else {
                HStack(spacing: 6) {
                    districtSelectorButton
                    Spacer(minLength: 4)
                    mapModeToggleButton
                    JudgeRoleQuickSwitchPill(session: session)
                    FoodLoopLanguageTogglePill(compact: true)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color(hex: 0xFAFBF9))
    }

    private var districtSelectorButton: some View {
        Button {
            FoodLoopHaptics.selectionTick()
            showDistrictPicker = true
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "mappin.and.ellipse")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(FoodLoopColors.forest)
                Text(FL.zoneShortName(activeZone))
                    .flSingleLineHeading(size: 16, weight: .semibold, minScale: 0.80)
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(FoodLoopColors.forest)
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(FL.t("เลือกเขตในกรุงเทพมหานคร ทั้งหมด 50 เขต", "Choose among all 50 Bangkok districts"))
    }

    private var mapModeToggleButton: some View {
        Button {
            FoodLoopHaptics.selectionTick()
            withAnimation(FoodLoopSpring.snappy) {
                showMapMode.toggle()
            }
        } label: {
            Image(systemName: showMapMode ? "list.bullet" : "map.fill")
                .font(.caption.weight(.bold))
                .foregroundStyle(FoodLoopColors.forest)
                .frame(width: 32, height: 32)
                .background(FoodLoopColors.mint)
                .clipShape(Circle())
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
        .accessibilityLabel(showMapMode ? FL.t("สลับเป็นมุมมองรายการ", "Switch to list view") : FL.t("สลับเป็นมุมมองแผนที่", "Switch to map view"))
    }

    // MARK: - List Discovery

    private var listDiscoveryView: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                // Full-bleed GrabFood-style Auto-Scrolling & Manual Scroll-Back Campaign Spotlight Carousel
                heroBannerCard
                    .staggeredEntrance(index: 0, offsetY: 14)

                LazyVStack(alignment: .leading, spacing: 16) {
                    // Streamlined Search-First + 1-Tap Utility Filter Dock (faster access & brings real dishes above the fold)
                    VStack(alignment: .leading, spacing: 9) {
                        // Row 1: Smart NaturalLanguage Search Bar + 1-Tap All Partner Menus Shortcut
                        HStack(spacing: 8) {
                            HStack(spacing: 8) {
                                Image(systemName: viewModel.activeSearchIntent.hasStructuredIntent ? "sparkles" : "magnifyingglass")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(viewModel.activeSearchIntent.hasStructuredIntent ? FoodLoopColors.forest : FoodLoopColors.inkSecondary)
                                TextField(
                                    FL.t("ค้นหาเมนู ร้าน หรือ \"เบเกอรี่ฟรี ไม่ใส่ถั่ว\"...", "Search dish, store or \"free bakery no peanuts\"..."),
                                    text: $viewModel.smartSearchQuery
                                )
                                .font(.subheadline)
                                .textFieldStyle(.plain)
                                if !viewModel.smartSearchQuery.isEmpty {
                                    Button {
                                        viewModel.smartSearchQuery = ""
                                        viewModel.filter.searchQuery = ""
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundStyle(FoodLoopColors.inkSecondary)
                                    }
                                    .accessibilityLabel(FL.t("ล้างคำค้นหา", "Clear search"))
                                }
                            }
                            .padding(.horizontal, 13)
                            .padding(.vertical, 10)
                            .background(Color.white)
                            .clipShape(Capsule())
                            .overlay(
                                Capsule()
                                    .stroke(
                                        viewModel.activeSearchIntent.hasStructuredIntent
                                            ? FoodLoopColors.forest.opacity(0.45)
                                            : FoodLoopColors.border,
                                        lineWidth: viewModel.activeSearchIntent.hasStructuredIntent ? 1.3 : 1
                                    )
                            )
                            .shadow(color: Color.black.opacity(0.03), radius: 4, y: 2)

                            Button {
                                FoodLoopHaptics.lightTap()
                                showAllStoresSheet = true
                            } label: {
                                HStack(spacing: 4.5) {
                                    Image(systemName: "storefront.fill")
                                        .font(.system(size: 12, weight: .semibold))
                                    Text(FL.t("\(max(5, viewModel.approvedProviders.count)) ร้าน", "\(max(5, viewModel.approvedProviders.count)) Stores"))
                                        .flSingleLineMeta(size: 12, weight: .bold)
                                }
                                .foregroundStyle(FoodLoopColors.forest)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(FoodLoopColors.mint.opacity(0.92))
                                .clipShape(Capsule())
                                .overlay(Capsule().stroke(FoodLoopColors.forest.opacity(0.14), lineWidth: 1))
                                .fixedSize()
                            }
                            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
                            .accessibilityLabel(FL.t("ดูเมนูครบทุกร้านพันธมิตร", "Browse all partner restaurant menus"))
                        }

                        // Row 2: Food Category Chips
                        categoryChipsStrip

                        // Row 3: Dietary & Religious Preference Filter Strip (Halal, Vegetarian, Vegan/Jay, Pork-Free, Beef-Free)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 7) {
                                ForEach(DietaryTag.allCases) { tag in
                                    let isChosen = viewModel.selectedDietaryTags.contains(tag)
                                    Button {
                                        FoodLoopHaptics.selectionTick()
                                        withAnimation(FoodLoopSpring.snappy) {
                                            if isChosen {
                                                viewModel.selectedDietaryTags.remove(tag)
                                            } else {
                                                viewModel.selectedDietaryTags.insert(tag)
                                            }
                                        }
                                    } label: {
                                        HStack(spacing: 4.5) {
                                            Image(systemName: tag.systemImage)
                                                .flScaledFont(size: 10, weight: .bold)
                                            Text(tag.localizedTitle)
                                                .flScaledFont(size: 11.5, weight: isChosen ? .bold : .semibold)
                                                .lineLimit(1)
                                        }
                                        .foregroundStyle(isChosen ? .white : FoodLoopColors.forest)
                                        .padding(.horizontal, 10.5)
                                        .padding(.vertical, 6)
                                        .background(isChosen ? FoodLoopColors.forest : Color.white)
                                        .clipShape(Capsule())
                                        .overlay(
                                            Capsule().stroke(
                                                isChosen ? Color.clear : FoodLoopColors.forest.opacity(0.18),
                                                lineWidth: 1
                                            )
                                        )
                                    }
                                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.95, enableHaptic: false))
                                    .accessibilityAddTraits(isChosen ? [.isSelected] : [])
                                }
                            }
                        }

                        if let activePrice = viewModel.filter.priceMode {
                            HStack(spacing: 6) {
                                Button {
                                    FoodLoopHaptics.selectionTick()
                                    withAnimation(FoodLoopSpring.snappy) {
                                        viewModel.filter.priceMode = nil
                                    }
                                } label: {
                                    HStack(spacing: 5) {
                                        Text(FL.priceMode(activePrice))
                                            .flSingleLineMeta(size: 11.5, weight: .bold)
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 11))
                                    }
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(activePrice == .free ? FoodLoopColors.leaf : FoodLoopColors.accentDeep)
                                    .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                                Spacer()
                            }
                        }

                        if viewModel.activeSearchIntent.hasStructuredIntent {
                            let intent = viewModel.activeSearchIntent
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    Label(FL.t("NaturalLanguage", "NaturalLanguage"), systemImage: "sparkles")
                                        .flScaledFont(size: 10, weight: .heavy)
                                        .foregroundStyle(FoodLoopColors.forest)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(FoodLoopColors.mint)
                                        .clipShape(Capsule())

                                    if let price = intent.priceMode {
                                        Text(FL.priceMode(price))
                                            .flScaledFont(size: 10.5, weight: .bold)
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 4)
                                            .background(FoodLoopColors.forest)
                                            .clipShape(Capsule())
                                    }
                                    if let cat = intent.category {
                                        Label(FL.category(cat), systemImage: cat.systemImage)
                                            .flScaledFont(size: 10.5, weight: .bold)
                                            .foregroundStyle(FoodLoopColors.forest)
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 4)
                                            .background(Color.white)
                                            .clipShape(Capsule())
                                            .overlay(Capsule().stroke(FoodLoopColors.forest.opacity(0.22), lineWidth: 1))
                                    }
                                    ForEach(intent.excludedAllergens, id: \.self) { excluded in
                                        Label(FL.t("ไม่ใส่ \(excluded)", "No \(FL.allergen(excluded))"), systemImage: "checkmark.shield.fill")
                                            .flScaledFont(size: 10.5, weight: .bold)
                                            .foregroundStyle(FoodLoopColors.danger)
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 4)
                                            .background(FoodLoopColors.dangerSurface)
                                            .clipShape(Capsule())
                                    }
                                }
                            }
                        }
                    }

                    // Compact single-line location fallback hint if denied (T-11)
                    if session.locationService.lastErrorMessage != nil {
                        HStack(spacing: 6) {
                            Image(systemName: "location.slash.fill")
                                .font(.caption2)
                                .foregroundStyle(FoodLoopColors.accentDeep)
                            Text(FL.t(
                                "แสดงผลตามเขตที่คุณเลือก (ไม่ได้รับสิทธิ์ตำแหน่ง)",
                                "Showing your selected district (location unavailable)"
                            ))
                            .flSingleLineMeta(size: 11.5, weight: .medium, minScale: 0.80)
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7.5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(FoodLoopColors.cream)
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    }

                // Horizontal "รับด่วนใกล้หมด" Spotlight Carousel (automatically filtered to safe consumable dishes)
                let spotlightItems = viewModel.endingSoonSpotlight(personalAllergens: userPersonalAllergens)
                if viewModel.smartSearchQuery.isEmpty && !spotlightItems.isEmpty {
                    endingSoonCarouselSection(items: spotlightItems)
                }

                // Horizontal "ร้านค้าพันธมิตรในกรุงเทพฯ" Verified Partner Stores Strip
                if !viewModel.approvedProviders.isEmpty && viewModel.smartSearchQuery.isEmpty {
                    partnerStoresStripSection
                }

                // Section header (`รายการใกล้คุณ` + Interactive Sort Menu)
                let userAllergens = userPersonalAllergens
                let items = viewModel.sortedListings(using: session.locationService, personalAllergens: userAllergens)
                HStack(alignment: .center) {
                    Text("\(sectionTitle) (\(items.count))")
                        .flSingleLineHeading(size: 17, weight: .semibold)
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                    Spacer()

                    Menu {
                        ForEach(DiscoverySortOption.allCases) { opt in
                            Button {
                                FoodLoopHaptics.selectionTick()
                                withAnimation(FoodLoopSpring.snappy) {
                                    viewModel.sortOption = opt
                                    viewModel.filter.nearbyOnly = (opt == .nearest)
                                    if opt == .nearest {
                                        session.locationService.requestWhenInUseAndLocate()
                                    }
                                }
                            } label: {
                                Label(opt.localizedTitle, systemImage: viewModel.sortOption == opt ? "checkmark" : "")
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.up.arrow.down")
                                .font(.system(size: 10, weight: .semibold))
                            Text(viewModel.sortOption.localizedTitle)
                                .flSingleLineMeta(size: 12.5, weight: .semibold)
                        }
                        .foregroundStyle(FoodLoopColors.forest)
                        .fixedSize()
                    }
                }

                // Feed States
                if viewModel.isLoading {
                    ProgressView(FL.t("กำลังโหลดรายการอาหาร...", "Loading surplus dishes..."))
                        .tint(FoodLoopColors.forest)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 44)
                } else if let error = viewModel.errorMessage {
                    FoodLoopStateView(
                        icon: "exclamationmark.triangle.fill",
                        title: FL.t("โหลดรายการไม่สำเร็จ", "Couldn't Load Dishes"),
                        message: error,
                        actionTitle: FL.t("ลองใหม่", "Try Again")
                    ) {
                        Task { await viewModel.observeStream() }
                    }
                } else if items.isEmpty {
                    FoodLoopStateView(
                        icon: "takeoutbag.and.cup.and.straw",
                        title: FL.t("ยังไม่มีรายการอาหารที่เหมาะกับคุณในตัวกรองนี้", "No matching safe dishes in this filter"),
                        message: userAllergens.isEmpty
                            ? FL.t("ลองเปลี่ยนโซนหรือดูรายการทั้งหมดในกรุงเทพมหานคร", "Try changing your district or viewing all Bangkok dishes")
                            : FL.t("ระบบคัดกรองเฉพาะเมนูที่ปลอดภัยตามโปรไฟล์ภูมิแพ้ของคุณ ลองเปลี่ยนโซนเพื่อดูเมนูเพิ่มเติม", "Only dishes safe for your allergy profile are shown. Try another district to see more options."),
                        actionTitle: FL.t("แสดงทุกเขต", "Show All Districts")
                    ) {
                        withAnimation(FoodLoopSpring.snappy) {
                            viewModel.filter.zoneId = nil
                            viewModel.filter.priceMode = nil
                            viewModel.filter.category = nil
                            viewModel.filter.searchQuery = ""
                            viewModel.smartSearchQuery = ""
                            viewModel.filter.nearbyOnly = false
                        }
                    }
                } else {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 300), spacing: 18)],
                        spacing: 18
                    ) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, listing in
                            let travelEst = PickupNavigationService.estimate(
                                from: session.locationService.currentCoordinate,
                                fallbackZone: activeZone,
                                to: listing.coordinate
                            )
                            let allergenState = AllergenSafetyEngine.assess(
                                listing: listing,
                                personalAllergens: userAllergens
                            )
                            Button {
                                selectedListing = listing
                            } label: {
                                SeekerListingCard(
                                    listing: listing,
                                    distanceMeters: travelEst?.distanceMeters,
                                    travelEstimate: travelEst,
                                    allergenAssessment: allergenState,
                                    isFavorite: session.favoritesStore.isFavorite(listing.id),
                                    onToggleFavorite: {
                                        let wasFav = session.favoritesStore.isFavorite(listing.id)
                                        session.favoritesStore.toggle(listing.id)
                                        showToast(
                                            icon: wasFav ? "heart.slash.fill" : "heart.fill",
                                            text: wasFav
                                                ? FL.t("นำออกจากรายการโปรดแล้ว", "Removed from Saved")
                                                : FL.t("บันทึก \"\(listing.title)\" ในรายการโปรดแล้ว", "Saved \"\(FL.listingTitle(listing.title))\""),
                                            tint: wasFav ? FoodLoopColors.inkSecondary : Color(hex: 0xFF4D58)
                                        )
                                    }
                                )
                            }
                            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97))
                            .accessibilityElement(children: .ignore)
                            .accessibilityAddTraits(.isButton)
                            .accessibilityLabel(
                                FoodLoopAccessibilityText.listingCardSummary(
                                    listing: listing,
                                    travelEstimate: travelEst,
                                    allergenAssessment: allergenState
                                )
                            )
                            .accessibilityHint(FL.t("แตะสองครั้งเพื่อดูรายละเอียดและจองอาหาร", "Double tap to view dish details and reserve"))
                            .accessibilityAction(
                                named: session.favoritesStore.isFavorite(listing.id)
                                    ? FL.t("ลบออกจากรายการโปรด", "Remove from Saved")
                                    : FL.t("บันทึกในรายการโปรด", "Save Dish")
                            ) {
                                session.favoritesStore.toggle(listing.id)
                            }
                            .scrollTransition(.interactive, axis: .vertical) { content, phase in
                                content
                                    .scaleEffect(phase.isIdentity ? 1.0 : 0.955)
                                    .opacity(phase.isIdentity ? 1.0 : 0.88)
                            }
                            .staggeredEntrance(index: index + 2)
                        }
                    }

                    // Evidence-based Bangkok Pilot Community Impact Callout Card
                    cityImpactFooterCard
                        .padding(.top, 6)
                        .padding(.bottom, liveActivePickupReservation != nil ? 74 : 0)
                }
                }
                .padding(.horizontal, 18)
            }
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private func endingSoonCarouselSection(items: [FoodListing]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(FL.t("รับด่วนใกล้หมด", "Ending Soon"))
                    .flSingleLineHeading(size: 17, weight: .semibold)
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                Spacer()
            }

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(items) { item in
                        Button {
                            selectedListing = item
                        } label: {
                            VStack(alignment: .leading, spacing: 0) {
                                ZStack(alignment: .topLeading) {
                                    FoodListingImageView(category: item.category, imagePath: item.primaryImagePath, height: 112)
                                    HStack {
                                        Text(FL.t("เหลือ \(item.availableQuantity) ชุด", "\(item.availableQuantity) left"))
                                            .font(.caption2.weight(.heavy))
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background(FoodLoopColors.accentDeep)
                                            .clipShape(Capsule())
                                        Spacer()
                                        Text(item.priceMode == .free ? FL.t("ฟรี", "Free") : THBFormatter.format(satang: item.offerPriceSatang))
                                            .font(.caption2.weight(.heavy))
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background(item.priceMode == .free ? FoodLoopColors.leaf : FoodLoopColors.forest)
                                            .clipShape(Capsule())
                                    }
                                    .padding(8)
                                }

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(FL.listingTitle(item.title))
                                        .font(.caption.bold())
                                        .foregroundStyle(FoodLoopColors.inkPrimary)
                                        .lineLimit(1)
                                    Text(FL.providerName(item.providerName))
                                        .font(.caption2)
                                        .foregroundStyle(FoodLoopColors.inkSecondary)
                                        .lineLimit(1)
                                    HStack(spacing: 4) {
                                        Image(systemName: "clock.fill")
                                            .flScaledFont(size: 9)
                                            .foregroundStyle(FoodLoopColors.forest)
                                        Text(FL.t("รับถึง \(BangkokDateFormatter.timeString(item.pickupEndAt)) น.", "Until \(FL.timeString(item.pickupEndAt))"))
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(FoodLoopColors.forest)
                                    }
                                    .padding(.top, 1)
                                }
                                .padding(10)
                            }
                            .frame(width: 210)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 18).stroke(FoodLoopColors.border, lineWidth: 1))
                            .shadow(color: .black.opacity(0.05), radius: 8, y: 4)
                        }
                        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96))
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private var partnerStoresStripSection: some View {
        let stores = viewModel.providersFilteredBySelectedZone()
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(FL.t("ร้านค้าพันธมิตร", "Partner Stores"))
                    .flSingleLineHeading(size: 17, weight: .semibold)
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                Spacer()
                Button {
                    FoodLoopHaptics.lightTap()
                    showAllStoresSheet = true
                } label: {
                    HStack(spacing: 3) {
                        Text(FL.t("ดูทั้งหมด (\(viewModel.approvedProviders.count))", "See All (\(viewModel.approvedProviders.count))"))
                            .flSingleLineMeta(size: 12.5, weight: .semibold)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(FoodLoopColors.forest)
                    .fixedSize()
                }
                .buttonStyle(.plain)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(stores) { provider in
                        let allStoreMenus = viewModel.allListingsForProvider(provider.id)
                        let storeMenus = allStoreMenus.filter { $0.isBookable() }
                        let featured = storeMenus.first ?? allStoreMenus.first
                        let hasFree = storeMenus.contains(where: { $0.priceMode == .free })
                        let maxDiscount = storeMenus.compactMap(\.verifiedDiscountPercent).max()
                        let totalAvailable = storeMenus.reduce(0) { $0 + $1.availableQuantity }

                        Button {
                            FoodLoopHaptics.lightTap()
                            selectedProvider = provider
                        } label: {
                            VStack(alignment: .leading, spacing: 0) {
                                // Signature dish storefront header photo
                                ZStack(alignment: .topLeading) {
                                    FoodListingImageView(
                                        category: featured?.category ?? .cookedMeal,
                                        imagePath: featured?.primaryImagePath,
                                        height: 90
                                    )
                                    .frame(width: 214)

                                    LinearGradient(
                                        colors: [Color.black.opacity(0.05), Color.black.opacity(0.45)],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )

                                    HStack {
                                        if hasFree {
                                            Text(FL.t("มีแจกฟรี", "Free Meals"))
                                                .flScaledFont(size: 10, weight: .heavy)
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.8)
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 8)
                                                .padding(.vertical, 3.5)
                                                .background(FoodLoopColors.leaf)
                                                .clipShape(Capsule())
                                        } else if let maxDiscount {
                                            Text(FL.t("ลดสูงสุด \(maxDiscount)%", "Up to -\(maxDiscount)%"))
                                                .flScaledFont(size: 10, weight: .heavy)
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.8)
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 8)
                                                .padding(.vertical, 3.5)
                                                .background(FoodLoopColors.accent)
                                                .clipShape(Capsule())
                                        }

                                        Spacer()

                                        HStack(spacing: 3) {
                                            Image(systemName: "checkmark.seal.fill")
                                                .flScaledFont(size: 10)
                                                .foregroundStyle(Color(hex: 0x7CFF9E))
                                            Text(FL.t("\(allStoreMenus.count) เมนู", "\(allStoreMenus.count) \(allStoreMenus.count == 1 ? "dish" : "dishes")"))
                                                .flScaledFont(size: 10, weight: .bold)
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.8)
                                                .foregroundStyle(.white)
                                        }
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3.5)
                                        .background(Color.black.opacity(0.55))
                                        .clipShape(Capsule())
                                    }
                                    .padding(8)
                                }
                                .frame(width: 214, height: 90)
                                .clipped()

                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 4) {
                                        Text(FL.providerName(provider.name))
                                            .font(.caption.bold())
                                            .foregroundStyle(FoodLoopColors.inkPrimary)
                                            .lineLimit(1)
                                        Image(systemName: "checkmark.seal.fill")
                                            .font(.caption2)
                                            .foregroundStyle(FoodLoopColors.leaf)
                                    }

                                    Label(
                                        FL.zoneDisplayName(cityId: provider.cityId, zoneId: provider.zoneId),
                                        systemImage: "mappin.circle.fill"
                                    )
                                    .font(.caption2)
                                    .foregroundStyle(FoodLoopColors.inkSecondary)
                                    .lineLimit(1)

                                    HStack {
                                        Text(
                                            totalAvailable > 0
                                                ? FL.t("พร้อมรับ \(totalAvailable) ชุดวันนี้", "\(totalAvailable) left today")
                                                : FL.t("ดูข้อมูลร้าน", "View Store")
                                        )
                                            .flScaledFont(size: 10.5, weight: .bold)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.8)
                                            .foregroundStyle(FoodLoopColors.forest)
                                        Spacer()
                                        if !provider.openingHours.isEmpty {
                                            Text(provider.openingHours.components(separatedBy: " ").first ?? "")
                                                .flScaledFont(size: 10)
                                                .foregroundStyle(FoodLoopColors.mutedInk)
                                        }
                                    }
                                }
                                .padding(10)
                            }
                            .frame(width: 214, alignment: .leading)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(FoodLoopColors.border, lineWidth: 1))
                            .shadow(color: .black.opacity(0.05), radius: 8, y: 4)
                        }
                        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))
                    }
                }
                .padding(.vertical, 3)
            }
        }
    }

    private var cityImpactFooterCard: some View {
        Button {
            FoodLoopHaptics.lightTap()
            showCityImpact = true
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(FoodLoopColors.mint)
                        .frame(width: 48, height: 48)
                    Image(systemName: "chart.bar.fill")
                        .font(.title3)
                        .foregroundStyle(FoodLoopColors.forest)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(FL.t("ผลกระทบร่วมกันในกรุงเทพฯ", "Bangkok Community Impact"))
                        .font(.subheadline.bold())
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                    Text(FL.t("ส่งมอบสำเร็จแล้ว \(cityImpactSummary.totalUnits) ชุด (ยืนยัน QR จริงจาก \(cityImpactSummary.activeProvidersCount) ร้านพันธมิตร)", "\(cityImpactSummary.totalUnits) meals rescued (QR-verified across \(cityImpactSummary.activeProvidersCount) partners)"))
                        .font(.caption2)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                        .lineLimit(2)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(FoodLoopColors.forest)
            }
            .padding(14)
            .foodLoopCard(background: Color.white)
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.98, enableHaptic: false))
    }

    private var categoryChipsStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                categoryChip(label: FL.t("ทุกหมวดหมู่", "All Categories"), icon: "sparkles", category: nil)
                ForEach(FoodCategory.allCases) { cat in
                    categoryChip(label: FL.category(cat), icon: cat.systemImage, category: cat)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func categoryChip(label: String, icon: String, category: FoodCategory?) -> some View {
        let isSelected = viewModel.filter.category == category
        return Button {
            FoodLoopHaptics.selectionTick()
            withAnimation(FoodLoopSpring.snappy) {
                viewModel.filter.category = category
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.caption2.bold())
                Text(label)
                    .font(.caption.weight(isSelected ? .bold : .semibold))
            }
            .foregroundStyle(isSelected ? .white : FoodLoopColors.inkPrimary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background {
                if isSelected {
                    Capsule()
                        .fill(FoodLoopColors.forest)
                        .matchedGeometryEffect(id: "activeCatPill", in: categoryNamespace)
                } else {
                    Capsule()
                        .fill(Color.white)
                        .overlay(Capsule().stroke(FoodLoopColors.border, lineWidth: 1))
                }
            }
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
        .accessibilityLabel(label)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .accessibilityHint(FL.t("แตะสองครั้งเพื่อกรองหมวดหมู่อาหาร", "Double tap to filter by category"))
    }

    private func activePickupBanner(_ res: Reservation) -> some View {
        let stage = simStore.stage(for: res)
        let isLiveIslandPinned = PickupLiveActivityManager.shared.isTracking(reservationId: res.id)
        return HStack(spacing: 10) {
            Button {
                FoodLoopHaptics.mediumTap()
                Task {
                    if let token = await session.dependencies.reservationRepository.cachedPickupToken(for: res.id)
                        ?? OfflinePickupPassCache.shared.cachedPass(forReservationId: res.id)?.rawPickupToken
                    {
                        quickPass = PickupPass(reservation: res, rawPickupToken: token, isIdempotentReplay: false)
                    } else {
                        quickFallbackRes = res
                    }
                }
            } label: {
                HStack(spacing: 10) {
                    PulsingLiveDot(color: Color(hex: 0x6BFF8E), size: 8.5)
                        .frame(width: 16, height: 16)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Text("\(FL.prepStageBadge(stage)): \(FL.listingTitle(res.listingTitle))")
                                .font(.caption.bold())
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            if isLiveIslandPinned {
                                Image(systemName: "platter.filled.top.iphone")
                                    .flScaledFont(size: 9.5, weight: .bold)
                                    .foregroundStyle(Color(hex: 0x6BFF8E))
                                    .accessibilityLabel(FL.t("กำลังแสดงบน Dynamic Island", "Pinned to Dynamic Island"))
                            }
                        }
                        Text(FL.t("รับได้ถึง \(BangkokDateFormatter.timeString(res.pickupEndAt)) น. · \(res.providerName)", "Until \(FL.timeString(res.pickupEndAt)) · \(FL.providerName(res.providerName))"))
                            .font(.caption2)
                            .foregroundStyle(Color.white.opacity(0.84))
                            .lineLimit(1)
                    }
                }
            }
            .buttonStyle(.plain)

            Spacer(minLength: 4)

            Button {
                FoodLoopHaptics.mediumTap()
                simulationBannerTarget = res
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "clock.arrow.circlepath")
                        .flScaledFont(size: 10, weight: .bold)
                    Text(FL.t("สถานะ", "Track"))
                        .font(.caption2.bold())
                }
                .foregroundStyle(Color(hex: 0xFFF3D1))
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.18))
                .clipShape(Capsule())
            }
            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))

            Button {
                FoodLoopHaptics.mediumTap()
                Task {
                    if let token = await session.dependencies.reservationRepository.cachedPickupToken(for: res.id)
                        ?? OfflinePickupPassCache.shared.cachedPass(forReservationId: res.id)?.rawPickupToken
                    {
                        quickPass = PickupPass(reservation: res, rawPickupToken: token, isIdempotentReplay: false)
                    } else {
                        quickFallbackRes = res
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "qrcode")
                    Text("QR")
                }
                .font(.caption.bold())
                .foregroundStyle(FoodLoopColors.forest)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.white)
                .clipShape(Capsule())
            }
            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            LinearGradient(
                colors: [FoodLoopColors.forest, Color(hex: 0x1F7E46)],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
        .clipShape(Capsule())
        .shadow(color: FoodLoopColors.forest.opacity(0.32), radius: 14, y: 6)
    }

    private func releaseReservationForNeighbors(_ res: Reservation) async -> Reservation? {
        guard let updated = try? await session.dependencies.reservationRepository.cancelReservation(
            id: res.id,
            reason: FL.t("ติดธุระ ปล่อยสิทธิ์ให้คนใกล้ร้านรับแทน", "Running late — released meal for nearby neighbor"),
            requestId: UUID().uuidString
        ) else {
            return nil
        }
        OfflinePickupPassCache.shared.remove(reservationId: res.id)
        PickupNotificationManager.shared.cancelReminders(forReservationId: res.id)
        await PickupLiveActivityManager.shared.endActivity(
            forReservationId: res.id,
            finalStatus: .cancelled,
            immediate: true
        )
        if updated.stockReturned {
            _ = PromptPayPaymentManager.shared.processAutoRefund(
                forReservationId: res.id,
                reason: FL.t("ปล่อยสิทธิ์ก่อนเวลาเริ่มรับอาหาร (คืนเงินพร้อมเพย์อัตโนมัติ)", "Released before pickup started (PromptPay auto-refund)")
            )
        }
        return updated
    }

    private func showToast(icon: String, text: String, tint: Color) {
        withAnimation(FoodLoopSpring.bouncy) {
            toastMessage = (icon, text, tint)
        }
        Task {
            try? await Task.sleep(for: .seconds(1.8))
            withAnimation(FoodLoopSpring.snappy) {
                if toastMessage?.text == text {
                    toastMessage = nil
                }
            }
        }
    }

    private var sectionTitle: String {
        if viewModel.filter.priceMode == .free { return FL.t("อาหารแจกฟรีวันนี้", "Free Surplus Meals Today") }
        if viewModel.filter.priceMode == .discounted { return FL.t("อาหารราคาพิเศษใกล้คุณ", "Discounted Meals Nearby") }
        return FL.t("รายการใกล้คุณ", "Surplus Food Near You")
    }

    private var initialPromoPreviewSlide: Int {
        #if DEBUG
        for arg in ProcessInfo.processInfo.arguments where arg.hasPrefix("--preview-promo-slide=") {
            if let value = Int(arg.replacingOccurrences(of: "--preview-promo-slide=", with: "")) {
                return value
            }
        }
        #endif
        return 0
    }

    /// Multi-audience Promotions & Tailored Offers Banner Carousel catering to every FoodLoop user group,
    /// backed by live inventory counts and real 1-tap filter actions.
    private var heroBannerCard: some View {
        DiscoverPromotionsCarousel(
            allListings: viewModel.allCityListings.isEmpty ? viewModel.listings : viewModel.allCityListings,
            partnerCount: max(5, viewModel.approvedProviders.count),
            cityRescuedUnits: cityImpactSummary.totalUnits,
            initialSlideIndex: initialPromoPreviewSlide,
            onTriggerAction: { action in
                applyPromotionAction(action)
            },
            onOpenAllPromotions: {
                presentedPromotionsHubTab = .campaigns
            },
            onOpenCouponVault: {
                presentedPromotionsHubTab = .vouchers
            }
        )
    }

    private func applyPromotionAction(_ action: PromotionAction) {
        withAnimation(FoodLoopSpring.bouncy) {
            switch action {
            case .endingSoonDeals:
                viewModel.filter.priceMode = .discounted
                viewModel.filter.category = nil
                viewModel.filter.nearbyOnly = false
                viewModel.selectedDietaryTags.removeAll()
                viewModel.sortOption = .endingSoon
                showToast(
                    icon: "bolt.fill",
                    text: FL.t("แสดงโปรโค้งสุดท้ายใกล้ปิดรับแล้ว", "Showing Last-Hour Flash Deals"),
                    tint: FoodLoopColors.accentDeep
                )
            case .freeMeals:
                viewModel.filter.priceMode = .free
                viewModel.filter.category = nil
                viewModel.filter.nearbyOnly = false
                viewModel.selectedDietaryTags.removeAll()
                showToast(
                    icon: "gift.fill",
                    text: FL.t("แสดงอาหารแบ่งปันฟรีทั้งหมดแล้ว", "Showing All Free Community Meals"),
                    tint: FoodLoopColors.leaf
                )
            case .category(let cat):
                viewModel.filter.priceMode = nil
                viewModel.filter.category = cat
                viewModel.filter.nearbyOnly = false
                viewModel.selectedDietaryTags.removeAll()
                showToast(
                    icon: cat.systemImage,
                    text: FL.t("กรองหมวด \(cat.displayNameTh) แล้ว", "Filtered to \(FL.category(cat))"),
                    tint: FoodLoopColors.forest
                )
            case .dietary(let tag):
                viewModel.filter.priceMode = nil
                viewModel.filter.category = nil
                viewModel.filter.nearbyOnly = false
                viewModel.selectedDietaryTags = [tag]
                showToast(
                    icon: tag.systemImage,
                    text: FL.t("กรองเมนู \(tag.localizedTitle) แล้ว", "Filtered to \(tag.localizedTitle) Picks"),
                    tint: FoodLoopColors.forest
                )
            case .allStoresDirectory:
                showAllStoresSheet = true
            case .cityImpact3D:
                showCityImpact = true
            case .nearbyMapRadar:
                showMapMode = true
                session.locationService.requestWhenInUseAndLocate()
            }
        }
    }

    // MARK: - MapKit Discovery (DISC-02)

    private var mapDiscoveryView: some View {
        let items = viewModel.sortedListings(using: session.locationService, personalAllergens: userPersonalAllergens)
        let freeLabel = FL.t("ฟรี", "Free")
        let localizedTitles = Dictionary(uniqueKeysWithValues: items.map { ($0.id, FL.listingTitle($0.title)) })
        return ZStack(alignment: .bottom) {
            Map(position: $mapCamera) {
                ForEach(items) { listing in
                    Annotation(localizedTitles[listing.id] ?? listing.title, coordinate: listing.coordinate.clCoordinate) {
                        Button {
                            selectedListing = listing
                        } label: {
                            VStack(spacing: 2) {
                                Text(listing.priceMode == .free ? freeLabel : THBFormatter.format(satang: listing.offerPriceSatang))
                                    .font(.caption2.bold())
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(listing.priceMode == .free ? FoodLoopColors.leaf : FoodLoopColors.accent)
                                    .clipShape(Capsule())
                                    .shadow(color: .black.opacity(0.2), radius: 5, y: 3)
                                Image(systemName: "triangle.fill")
                                    .flScaledFont(size: 8)
                                    .rotationEffect(.degrees(180))
                                    .foregroundStyle(listing.priceMode == .free ? FoodLoopColors.leaf : FoodLoopColors.accent)
                            }
                        }
                        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.92))
                    }
                }
            }
            .mapControls {
                MapCompass()
                MapScaleView()
            }
            .overlay(alignment: .topLeading) {
                Button {
                    FoodLoopHaptics.lightTap()
                    showAllStoresSheet = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "storefront.fill")
                            .font(.caption.weight(.bold))
                        Text(FL.t("เมนูทุกร้าน (\(viewModel.approvedProviders.count))", "All Menus (\(viewModel.approvedProviders.count))"))
                            .font(.caption.weight(.bold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(FoodLoopColors.forest)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.95))
                    .clipShape(Capsule())
                    .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
                }
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.95, enableHaptic: false))
                .padding(.top, 12)
                .padding(.leading, 14)
            }

            if !items.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(items) { listing in
                            Button {
                                selectedListing = listing
                            } label: {
                                HStack(spacing: 12) {
                                    FoodListingImageView(category: listing.category, imagePath: listing.primaryImagePath, height: 74)
                                        .frame(width: 74)
                                        .clipShape(RoundedRectangle(cornerRadius: 14))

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
                                                .foregroundStyle(FoodLoopColors.forest)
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
                                    }
                                }
                                .padding(10)
                                .frame(width: 286)
                                .foodLoopCard()
                            }
                            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97))
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                }
            }
        }
    }
}

/// Editorial Seeker food card refined to match PDF Page 2 (`02 · Discover`):
/// Full-bleed culinary photo, vivid top-right discount/free badge, translucent bookmark toggle,
/// store row, distance & pickup window, remaining units, and satang-formatted pricing.
public struct SeekerListingCard: View {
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
                        // Top-left remaining stock frosted pill (Pickup Certainty)
                        Text(FL.t("เหลือ \(listing.availableQuantity) ชุด", "\(listing.availableQuantity) left"))
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.black.opacity(0.45))
                            .background(.ultraThinMaterial)
                            .clipShape(Capsule())

                        Spacer()

                        offerHighlightBadge
                    }
                    Spacer()

                    HStack {
                        // Bottom-left store verified chip over photo (Too Good To Go style)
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

                    Spacer(minLength: 0)
                }

                // Inline Smart Allergen Protection Banner (when user has personal allergens saved)
                allergenAssessmentStrip
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
        }
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(
                    allergenAssessment.isDirectConflict
                        ? FoodLoopColors.danger.opacity(0.42)
                        : FoodLoopColors.border.opacity(0.85),
                    lineWidth: allergenAssessment.isDirectConflict ? 1.4 : 1
                )
        )
        .shadow(color: Color.black.opacity(0.06), radius: 14, x: 0, y: 6)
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
        let (text, bg): (String, Color) = {
            if listing.priceMode == .free {
                return (FL.t("แจกฟรี", "Free ฿0"), FoodLoopColors.leaf)
            }
            if let pct = listing.verifiedDiscountPercent {
                return (FL.t("ลด \(pct)%", "-\(pct)%"), FoodLoopColors.leaf)
            }
            return (FL.t("ราคาพิเศษ", "Special"), FoodLoopColors.accent)
        }()

        return Text(text)
            .font(.caption.weight(.heavy))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(bg)
            .clipShape(Capsule())
            .shadow(color: bg.opacity(0.35), radius: 6, y: 3)
    }
}

private struct HowFoodLoopWorksSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section(FL.t("ขั้นตอนการใช้งาน FoodLoop", "How FoodLoop Works")) {
                    Label(
                        FL.t(
                            "1. ค้นหาอาหารฟรีหรือราคาพิเศษจากร้านค้าพันธมิตรในโซนของคุณ",
                            "1. Browse free or discounted surplus meals from verified partner stores in your district"
                        ),
                        systemImage: "magnifyingglass"
                    )
                    Label(
                        FL.t(
                            "2. ตรวจสอบเวลาเตรียม วิธีเก็บรักษา สารก่อภูมิแพ้ และช่วงเวลารับก่อนจอง",
                            "2. Review prep time, storage method, allergen disclosure, and pickup window before booking"
                        ),
                        systemImage: "checkmark.shield.fill"
                    )
                    Label(
                        FL.t(
                            "3. กดจองเพื่อรับ QR Code แบบใช้ครั้งเดียว (ฟรี = ไม่มีค่าใช้จ่าย / ราคาพิเศษ = จ่ายตรงกับร้าน ณ จุดรับ)",
                            "3. Reserve to receive a single-use QR pass (Free = ฿0 / Deals = PromptPay QR or pay at pickup)"
                        ),
                        systemImage: "qrcode"
                    )
                    Label(
                        FL.t(
                            "4. ไปรับอาหารที่หน้าร้านและให้ร้านสแกน QR เพื่อยืนยันรับมอบสำเร็จ",
                            "4. Pick up at the store counter and let staff scan your QR to complete handover"
                        ),
                        systemImage: "hands.sparkles.fill"
                    )
                }

                Section(FL.t("หมายเหตุด้านความปลอดภัยอาหาร", "Food Safety Notice")) {
                    Text(
                        FL.t(
                            "FoodLoop เป็นแพลตฟอร์มช่วยเชื่อมต่อการส่งต่ออาหารส่วนเกินจากร้านค้าที่ผ่านการตรวจสอบเบื้องต้น ไม่ใช่ผู้รับรองความปลอดภัยอาหาร ผู้ประกอบการเป็นผู้รับผิดชอบการเตรียมและเก็บรักษาอาหาร หากพบปัญหาสามารถกดรายงานได้ทันที",
                            "FoodLoop connects people with surplus meals from vetted partner stores and does not certify food safety. Merchants remain responsible for food preparation and storage. Report any issue immediately in-app."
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
