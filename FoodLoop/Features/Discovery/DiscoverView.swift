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
    @State private var showRewardsClubSheet: Bool = false
    @State private var showLuckyBoxSheet: Bool = false
    @State private var showReferralInviteSheet: Bool = false
    @State private var showSmartFilterSheet: Bool = false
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
    private let onOpenImpactTab: (() -> Void)?
    @State private var showAllergenGuardSheet: Bool = false
    @State private var mapCamera: MapCameraPosition = .region(
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 13.7563, longitude: 100.5380),
            span: MKCoordinateSpan(latitudeDelta: 0.24, longitudeDelta: 0.24)
        )
    )

    public init(
        session: AppSessionViewModel,
        startInMapMode: Bool = false,
        onOpenImpactTab: (() -> Void)? = nil
    ) {
        self.session = session
        self.onOpenImpactTab = onOpenImpactTab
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

                // Time-Aware Living Bangkok Greeting + Live Meal Counter
                if !showMapMode {
                    livingGreetingStrip
                    pinnedSearchAndFilterBar
                }

                if showMapMode {
                    mapDiscoveryView
                        .transition(.opacity.combined(with: .scale(scale: 0.98)))
                } else {
                    listDiscoveryView
                        .transition(.opacity)
                }
            }
            .background(FoodLoopColors.canvas)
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
            .sheet(isPresented: $showAllergenGuardSheet) {
                if let user = session.currentUser {
                    EditSeekerProfileSheet(session: session, user: user) {
                        showToast(
                            icon: "checkmark.shield.fill",
                            text: "Allergen Guard updated",
                            tint: FoodLoopColors.forest
                        )
                    }
                }
            }
            .sheet(isPresented: $showRewardsClubSheet) {
                RescueRewardsClubSheet(
                    onOpenLuckyBox: {
                        showLuckyBoxSheet = true
                    },
                    onExploreDeals: {
                        applyPromotionAction(.endingSoonDeals)
                    }
                )
            }
            .sheet(isPresented: $showLuckyBoxSheet) {
                DailyLuckyBoxSheet {
                    applyPromotionAction(.endingSoonDeals)
                }
            }
            .sheet(isPresented: $showReferralInviteSheet) {
                FoodLoopReferralInviteSheet()
            }
            .sheet(isPresented: $showSmartFilterSheet) {
                DiscoverSmartFilterSheet(
                    viewModel: viewModel,
                    matchingCount: viewModel.sortedListings(
                        using: session.locationService,
                        personalAllergens: userPersonalAllergens
                    ).count,
                    onRequestLocation: {
                        session.locationService.requestWhenInUseAndLocate()
                    }
                )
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
                if ProcessInfo.processInfo.arguments.contains(where: {
                    ["--preview-promptpay", "--preview-allergen-detail", "--preview-listing-detail", "--preview-restaurant-menu"].contains($0)
                }) {
                    for _ in 0..<25 where viewModel.allCityListings.isEmpty {
                        try? await Task.sleep(for: .milliseconds(150))
                    }
                }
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
                } else if ProcessInfo.processInfo.arguments.contains("--preview-rewards-club"),
                          !showRewardsClubSheet
                {
                    try? await Task.sleep(for: .milliseconds(350))
                    showRewardsClubSheet = true
                } else if ProcessInfo.processInfo.arguments.contains("--preview-lucky-box"),
                          !showLuckyBoxSheet
                {
                    try? await Task.sleep(for: .milliseconds(350))
                    showLuckyBoxSheet = true
                } else if ProcessInfo.processInfo.arguments.contains("--preview-invite-friends"),
                          !showReferralInviteSheet
                {
                    try? await Task.sleep(for: .milliseconds(350))
                    showReferralInviteSheet = true
                } else if ProcessInfo.processInfo.arguments.contains("--preview-smart-filter"),
                          !showSmartFilterSheet
                {
                    try? await Task.sleep(for: .milliseconds(350))
                    showSmartFilterSheet = true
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
                        simStore.syncFromServer(list)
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
                } else if args.contains("--preview-map-mode") {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                        showMapMode = true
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
        .padding(.top, 8)
        .padding(.bottom, 4)
        .background(FoodLoopColors.topAtmosphereGradient)
    }

    /// Bangkok time-aware living greeting + live available meal counter so every visit feels personal and alive.
    private var livingGreetingStrip: some View {
        let hour = Calendar.current.component(.hour, from: Date())
        let (icon, greetingTh, greetingEn): (String, String, String) = {
            switch hour {
            case 5..<11:
                return ("sun.horizon.fill", "อรุณสวัสดิ์! กาแฟ & เบเกอรี่เช้านี้พร้อมแล้ว", "Good morning! Fresh café drops are live")
            case 11..<15:
                return ("sun.max.fill", "มื้อเที่ยงนี้กินอะไรดี? ดีลใกล้คุณมาแล้ว", "Hungry for lunch? Fresh picks nearby")
            case 15..<18:
                return ("cup.and.saucer.fill", "บ่ายนี้พักเบรกหน่อยไหม? เค้ก & มัทฉะลดครึ่งราคา", "Afternoon café break · 50% off pastries")
            case 18..<22:
                return ("sparkles", "โค้งสุดท้ายก่อนร้านปิด! ของอร่อยลดสูงสุด 60%", "Golden closing hour · Up to 60% off")
            default:
                return ("moon.stars.fill", "รอบดึกสุดคุ้ม! รีบจองก่อนร้านปิดไฟ", "Late-night gems before lights out")
            }
        }()
        let liveCount = max(viewModel.allCityListings.count, viewModel.listings.count)

        return HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(FoodLoopColors.accentDeep)
            Text(FL.t(greetingTh, greetingEn))
                .flSingleLineMeta(size: 11.5, weight: .semibold, minScale: 0.78)
                .foregroundStyle(FoodLoopColors.inkSecondary)
            Spacer(minLength: 4)
            if liveCount > 0 {
                HStack(spacing: 4) {
                    PulsingLiveDot(color: FoodLoopColors.leaf, size: 6)
                        .frame(width: 9, height: 9)
                    Text(FL.t("\(liveCount) เมนู", "\(liveCount) live"))
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundStyle(FoodLoopColors.forest)
                }
                .padding(.horizontal, 7.5)
                .padding(.vertical, 2.5)
                .background(FoodLoopColors.mint.opacity(0.9))
                .clipShape(Capsule())
                .fixedSize()
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
        .background(FoodLoopColors.canvas)
    }

    private var activeSmartFilterCount: Int {
        var count = 0
        if viewModel.filter.priceMode != nil { count += 1 }
        if viewModel.filter.category != nil { count += 1 }
        count += viewModel.selectedDietaryTags.count
        if viewModel.sortOption != .endingSoon { count += 1 }
        return count
    }

    private var pinnedSearchAndFilterBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: viewModel.activeSearchIntent.hasStructuredIntent ? "sparkles" : "magnifyingglass")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(viewModel.activeSearchIntent.hasStructuredIntent ? FoodLoopColors.forest : FoodLoopColors.inkSecondary)
                TextField(
                    FL.t("อยากกินอะไรดี? ลองพิมพ์ \"เบเกอรี่ฟรี\"...", "Craving something? Try \"free bakery\"..."),
                    text: Binding(
                        get: { viewModel.searchInputText },
                        set: { viewModel.updateSearchInput($0) }
                    )
                )
                .font(.subheadline)
                .textFieldStyle(.plain)
                if !viewModel.searchInputText.isEmpty {
                    Button {
                        viewModel.clearSearchImmediately()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                    }
                    .accessibilityLabel(FL.t("ล้างคำค้นหา", "Clear search"))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(FoodLoopColors.surface)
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
            .shadow(color: FoodLoopColors.forestDeep.opacity(0.04), radius: 5, y: 2)

            // 1-Tap Smart Filter Sheet Trigger with active filter count badge
            Button {
                FoodLoopHaptics.lightTap()
                showSmartFilterSheet = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 12.5, weight: .bold))
                    if activeSmartFilterCount > 0 {
                        Text("\(activeSmartFilterCount)")
                            .font(.system(size: 11, weight: .heavy, design: .rounded))
                    } else {
                        Text(FL.t("กรอง", "Filter"))
                            .flSingleLineMeta(size: 11.5, weight: .bold)
                    }
                }
                .foregroundStyle(activeSmartFilterCount > 0 ? .white : FoodLoopColors.forest)
                .padding(.horizontal, 11)
                .padding(.vertical, 9.5)
                .background(activeSmartFilterCount > 0 ? FoodLoopColors.forestSolid : FoodLoopColors.surface)
                .clipShape(Capsule())
                .overlay(
                    Capsule().stroke(
                        activeSmartFilterCount > 0 ? Color.clear : FoodLoopColors.border,
                        lineWidth: 1
                    )
                )
                .shadow(color: FoodLoopColors.forestDeep.opacity(0.04), radius: 4, y: 1.5)
                .fixedSize()
            }
            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
            .accessibilityLabel(FL.t("ตัวกรองค้นหาเมนู", "Open meal filters"))

            Button {
                FoodLoopHaptics.lightTap()
                showAllStoresSheet = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "storefront.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                    Text(FL.t("\(viewModel.approvedProviders.count > 0 ? viewModel.approvedProviders.count : 59) ร้าน", "\(viewModel.approvedProviders.count > 0 ? viewModel.approvedProviders.count : 59)"))
                        .flSingleLineMeta(size: 11.5, weight: .bold)
                }
                .foregroundStyle(FoodLoopColors.forest)
                .padding(.horizontal, 10.5)
                .padding(.vertical, 9.5)
                .background(FoodLoopColors.mint)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(FoodLoopColors.forest.opacity(0.16), lineWidth: 1))
                .fixedSize()
            }
            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
            .accessibilityLabel(FL.t("ดูเมนูครบทุกร้านพันธมิตร", "Browse all partner restaurant menus"))
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
        .background(FoodLoopColors.canvas)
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
                    // Focused 80/20 Core Capabilities Strip: Offline Vector Map · Allergen Guard · RealityKit 3D Impact
                    coreRescueSpotlightStrip

                    // Single Clean Category + Price Mode Strip + Active Filter Removable Pills
                    VStack(alignment: .leading, spacing: 8) {
                        categoryChipsStrip

                        if viewModel.filter.priceMode != nil || !viewModel.selectedDietaryTags.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    if let activePrice = viewModel.filter.priceMode {
                                        Button {
                                            FoodLoopHaptics.selectionTick()
                                            withAnimation(FoodLoopSpring.snappy) {
                                                viewModel.filter.priceMode = nil
                                            }
                                        } label: {
                                            HStack(spacing: 5) {
                                                Text(FL.priceMode(activePrice))
                                                    .flSingleLineMeta(size: 11, weight: .bold)
                                                Image(systemName: "xmark.circle.fill")
                                                    .font(.system(size: 10.5))
                                            }
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .background(activePrice == .free ? FoodLoopColors.leaf : FoodLoopColors.coralFlash)
                                            .clipShape(Capsule())
                                        }
                                        .buttonStyle(.plain)
                                    }

                                    ForEach(Array(viewModel.selectedDietaryTags).sorted(by: { $0.rawValue < $1.rawValue })) { tag in
                                        Button {
                                            FoodLoopHaptics.selectionTick()
                                            withAnimation(FoodLoopSpring.snappy) {
                                                _ = viewModel.selectedDietaryTags.remove(tag)
                                            }
                                        } label: {
                                            HStack(spacing: 4.5) {
                                                Image(systemName: tag.systemImage)
                                                    .font(.system(size: 9.5, weight: .bold))
                                                Text(tag.localizedTitle)
                                                    .flSingleLineMeta(size: 11, weight: .bold)
                                                Image(systemName: "xmark.circle.fill")
                                                    .font(.system(size: 10))
                                            }
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .background(FoodLoopColors.forestSolid)
                                            .clipShape(Capsule())
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }

                        if viewModel.activeSearchIntent.hasStructuredIntent {
                            let intent = viewModel.activeSearchIntent
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    Label(FL.t("ค้นหาอัจฉริยะ", "Smart Match"), systemImage: "sparkles")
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
                                            .background(FoodLoopColors.forestSolid)
                                            .clipShape(Capsule())
                                    }
                                    if let cat = intent.category {
                                        Label(FL.category(cat), systemImage: cat.systemImage)
                                            .flScaledFont(size: 10.5, weight: .bold)
                                            .foregroundStyle(FoodLoopColors.forest)
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 4)
                                            .background(FoodLoopColors.surface)
                                            .clipShape(Capsule())
                                            .overlay(Capsule().stroke(FoodLoopColors.forest.opacity(0.28), lineWidth: 1))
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

                    // 1. Real Surplus Food Immediately Above the Fold — Closing Soon Spotlight
                    let spotlightItems = viewModel.endingSoonSpotlight(personalAllergens: userPersonalAllergens)
                    if viewModel.smartSearchQuery.isEmpty && !spotlightItems.isEmpty {
                        endingSoonCarouselSection(items: spotlightItems)
                    }

                    // 2. Verified Partner Stores Across Bangkok
                    if !viewModel.approvedProviders.isEmpty && viewModel.smartSearchQuery.isEmpty {
                        partnerStoresStripSection
                    }

                    // 3. Available Surplus Meals Feed + Sort Menu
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
                        ProgressView(FL.t("กำลังหาของอร่อยใกล้คุณ...", "Finding tasty deals nearby..."))
                            .tint(FoodLoopColors.forest)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 44)
                    } else if let error = viewModel.errorMessage {
                        FoodLoopStateView(
                            icon: "exclamationmark.triangle.fill",
                            title: FL.t("โหลดเมนูไม่ได้ชั่วคราว", "Couldn't Load Menu"),
                            message: error,
                            actionTitle: FL.t("ลองใหม่", "Try Again")
                        ) {
                            Task { await viewModel.observeStream() }
                        }
                    } else if items.isEmpty {
                        FoodLoopStateView(
                            icon: "takeoutbag.and.cup.and.straw",
                            title: FL.t("ยังหาเมนูที่ตรงใจในโซนนี้ไม่เจอเลย", "Nothing matches this filter yet"),
                            message: userAllergens.isEmpty
                                ? FL.t("ลองเปลี่ยนเขตใกล้เคียง หรือกดดูเมนูทั้งหมดทั่วกรุงเทพฯ ดูนะ", "Try another nearby district or browse all of Bangkok")
                                : FL.t("เราคัดเฉพาะเมนูที่ปลอดภัยกับอาการแพ้อาหารของคุณ ลองเปลี่ยนโซนเพื่อดูเมนูเพิ่มได้เลย", "We're only showing meals safe for your allergy profile. Try another district to see more."),
                            actionTitle: FL.t("ดูทุกเขตใน กทม.", "Show All Districts")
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
                        listingGridBlock(items: items, startIndex: 0, userAllergens: userAllergens)

                        // Cursor Pagination Loader / Trigger
                        if viewModel.isLoadingMore {
                            HStack(spacing: 8) {
                                ProgressView()
                                    .tint(FoodLoopColors.forest)
                                Text(FL.t("กำลังโหลดเมนูเพิ่มเติม...", "Loading more dishes..."))
                                    .flSingleLineMeta(size: 12.5, weight: .medium)
                                    .foregroundStyle(FoodLoopColors.inkSecondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                        } else if viewModel.hasMoreListings {
                            Button {
                                FoodLoopHaptics.lightTap()
                                Task { await viewModel.loadNextPage() }
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "arrow.down.circle.fill")
                                        .font(.caption.weight(.bold))
                                    Text(FL.t("โหลดเมนูเพิ่มเติม", "Load More Dishes"))
                                        .flSingleLineMeta(size: 12.5, weight: .semibold)
                                }
                                .foregroundStyle(FoodLoopColors.forest)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 9)
                                .background(FoodLoopColors.mint)
                                .clipShape(Capsule())
                            }
                            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                            .onAppear {
                                Task { await viewModel.loadNextPage() }
                            }
                        }

                        // Evidence-based Bangkok Community Impact Footer Card -> jumps to Impact Tab
                        cityImpactFooterCard
                            .padding(.top, 2)
                            .padding(.bottom, liveActivePickupReservation != nil ? 74 : 0)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable {
                FoodLoopHaptics.lightTap()
                async let feedRefresh: Void = viewModel.refreshFeed()
                async let impactRefresh = try? session.dependencies.impactRepository.fetchCityImpact(cityId: viewModel.filter.cityId)
                _ = await feedRefresh
                if let refreshedImpact = await impactRefresh {
                    cityImpactSummary = refreshedImpact
                }
            }
    }

    /// Clean 3-pill core capabilities strip giving 1-tap access to Offline Map, Allergen Guard, and 3D Eco-Garden.
    private var coreRescueSpotlightStrip: some View {
        let allergens = userPersonalAllergens
        let allergenSubtitle: String = {
            if allergens.isEmpty { return "Set Allergies" }
            if allergens.count == 1 { return "No \(FL.allergen(allergens[0]))" }
            return "\(allergens.count) Protected"
        }()

        return HStack(spacing: 8) {
            spotlightActionTile(
                icon: "map.fill",
                title: "Offline Map",
                subtitle: "59 Stores",
                tint: FoodLoopColors.forest,
                bg: FoodLoopColors.mint.opacity(0.75)
            ) {
                FoodLoopHaptics.selectionTick()
                withAnimation(FoodLoopSpring.snappy) {
                    showMapMode = true
                }
            }

            spotlightActionTile(
                icon: "checkmark.shield.fill",
                title: "Allergy Safe",
                subtitle: allergenSubtitle,
                tint: FoodLoopColors.accentDeep,
                bg: FoodLoopColors.cream
            ) {
                FoodLoopHaptics.lightTap()
                showAllergenGuardSheet = true
            }

            spotlightActionTile(
                icon: "cube.transparent.fill",
                title: "3D Garden",
                subtitle: "\(cityImpactSummary.totalUnits) Saved",
                tint: Color.adaptive(lightHex: 0x0F5132, darkHex: 0x6EE7B7),
                bg: Color.adaptive(lightHex: 0xE6F6EE, darkHex: 0x132B20)
            ) {
                FoodLoopHaptics.lightTap()
                if let onOpenImpactTab {
                    onOpenImpactTab()
                } else {
                    showCityImpact = true
                }
            }
        }
    }

    private func spotlightActionTile(
        icon: String,
        title: String,
        subtitle: String,
        tint: Color,
        bg: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(tint)
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .flSingleLineMeta(size: 11.5, weight: .bold, minScale: 0.72)
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                    Text(subtitle)
                        .flSingleLineMeta(size: 10, weight: .semibold, minScale: 0.72)
                        .foregroundStyle(tint)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8.5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(bg)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(tint.opacity(0.22), lineWidth: 1)
            )
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(subtitle)")
    }

    private func handleSponsoredBannerAction(_ action: SponsoredBannerAction) {
        switch action {
        case .openStore(let providerId):
            if let store = viewModel.approvedProviders.first(where: { $0.id == providerId }) ?? viewModel.approvedProviders.first {
                selectedProvider = store
            } else {
                showAllStoresSheet = true
            }
        case .openCouponVault:
            presentedPromotionsHubTab = .vouchers
        case .openRewardsClub:
            showRewardsClubSheet = true
        case .filterCategory(let cat):
            applyPromotionAction(.category(cat))
        case .filterFreeMeals:
            applyPromotionAction(.freeMeals)
        case .filterFlashDeals:
            applyPromotionAction(.endingSoonDeals)
        case .openInviteSheet:
            showReferralInviteSheet = true
        }
    }

    private func endingSoonCarouselSection(items: [FoodListing]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(FL.t("รีบจองก่อนหมด!", "Going Fast"))
                    .flSingleLineHeading(size: 17, weight: .bold)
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
                                            .background(FoodLoopColors.flashDealGradient)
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
                            .background(FoodLoopColors.surface)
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
                            .background(FoodLoopColors.surface)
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
            if let onOpenImpactTab {
                onOpenImpactTab()
            } else {
                showCityImpact = true
            }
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
                    Text(FL.t("เรื่องดี ๆ ที่ชาวกรุงเทพฯ ทำร่วมกัน", "What Bangkok Saved Together"))
                        .font(.subheadline.bold())
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                    Text(FL.t("ช่วยกันทานอาหารดีไปแล้ว \(cityImpactSummary.totalUnits) มื้อ จาก \(cityImpactSummary.activeProvidersCount) ร้านอร่อยทั่วกรุง", "\(cityImpactSummary.totalUnits) great meals enjoyed across \(cityImpactSummary.activeProvidersCount) local spots"))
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
            .foodLoopCard()
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.98, enableHaptic: false))
    }

    private var categoryChipsStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                categoryChip(label: FL.t("ทุกหมวดหมู่", "All"), icon: "sparkles", category: nil)

                // Quick 1-tap Free Meals toggle pill
                let isFreeActive = viewModel.filter.priceMode == .free
                Button {
                    FoodLoopHaptics.selectionTick()
                    withAnimation(FoodLoopSpring.snappy) {
                        viewModel.filter.priceMode = isFreeActive ? nil : .free
                    }
                } label: {
                    HStack(spacing: 4.5) {
                        Image(systemName: "gift.fill")
                            .font(.caption2.bold())
                        Text("Free ฿0")
                            .font(.caption.weight(isFreeActive ? .bold : .semibold))
                    }
                    .foregroundStyle(isFreeActive ? .white : FoodLoopColors.leaf)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background(isFreeActive ? FoodLoopColors.leaf : FoodLoopColors.surface)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(isFreeActive ? Color.clear : FoodLoopColors.leaf.opacity(0.35), lineWidth: 1))
                }
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))

                // Quick 1-tap Flash Deals toggle pill
                let isDealsActive = viewModel.filter.priceMode == .discounted
                Button {
                    FoodLoopHaptics.selectionTick()
                    withAnimation(FoodLoopSpring.snappy) {
                        viewModel.filter.priceMode = isDealsActive ? nil : .discounted
                    }
                } label: {
                    HStack(spacing: 4.5) {
                        Image(systemName: "bolt.fill")
                            .font(.caption2.bold())
                        Text("Deals -60%")
                            .font(.caption.weight(isDealsActive ? .bold : .semibold))
                    }
                    .foregroundStyle(isDealsActive ? .white : FoodLoopColors.accentDeep)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background(isDealsActive ? FoodLoopColors.accentDeep : FoodLoopColors.surface)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(isDealsActive ? Color.clear : FoodLoopColors.accent.opacity(0.45), lineWidth: 1))
                }
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))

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
                        .fill(FoodLoopColors.forestSolid)
                        .matchedGeometryEffect(id: "activeCatPill", in: categoryNamespace)
                } else {
                    Capsule()
                        .fill(FoodLoopColors.surface)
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
                .foregroundStyle(Color(hex: 0x0B3D22))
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
        if viewModel.filter.priceMode == .free { return FL.t("มื้อฟรีแบ่งปันวันนี้", "Free Meals Shared Today") }
        if viewModel.filter.priceMode == .discounted { return FL.t("ดีลเด็ดลดราคาใกล้คุณ", "Great Deals Nearby") }
        return FL.t("อร่อยคุ้มใกล้ตัวคุณ", "Tasty Picks Near You")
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

    // MARK: - Listing Grid Builder

    private func listingGridBlock(
        items: [FoodListing],
        startIndex: Int,
        userAllergens: [String]
    ) -> some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 300), spacing: 18)],
            spacing: 18
        ) {
            ForEach(Array(items.enumerated()), id: \.element.id) { offset, listing in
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
                .staggeredEntrance(index: startIndex + offset + 2)
                .onAppear {
                    if offset >= max(0, items.count - 3),
                       viewModel.hasMoreListings,
                       !viewModel.isLoadingMore
                    {
                        Task { await viewModel.loadNextPage() }
                    }
                }
            }
        }
    }

    // MARK: - Interactive MapKit Discovery (DISC-02)

    private var mapDiscoveryView: some View {
        BangkokDiscoveryMapView(
            items: viewModel.sortedListings(using: session.locationService, personalAllergens: userPersonalAllergens),
            approvedProvidersCount: viewModel.approvedProviders.count,
            mapCamera: $mapCamera,
            locationService: session.locationService,
            activeZone: activeZone,
            onSelectListing: { listing in
                selectedListing = listing
            },
            onSelectStore: { providerId in
                if let matched = viewModel.approvedProviders.first(where: { $0.id == providerId }) {
                    selectedProvider = matched
                } else {
                    showAllStoresSheet = true
                }
            },
            onOpenAllStores: {
                showAllStoresSheet = true
            }
        )
    }
}
