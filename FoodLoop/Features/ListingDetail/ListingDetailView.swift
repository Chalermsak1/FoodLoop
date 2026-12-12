import SwiftUI

/// 03 · Food Detail screen refined to match UX/UI Concept Pack v1.0 (Page 2)
/// with edge-to-edge hero art, animated heart favorite, split pickup/distance pill,
/// animated numeric stepper, shimmer pill CTA, and full Food Safety & Allergen disclosures (T-12).
public struct ListingDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var liveListing: FoodListing
    @Bindable var session: AppSessionViewModel

    @State private var quantity: Int = 1
    @State private var activeRequestId: String = UUID().uuidString
    @State private var isReserving: Bool = false
    @State private var justSucceeded: Bool = false
    @State private var errorMessage: String?
    @State private var liveStockNotice: String?
    @State private var createdPass: PickupPass?
    @State private var showPromptPayCheckout: Bool = false
    @State private var showAuthSheet: Bool = false
    @State private var showReportSheet: Bool = false
    @State private var sheetAppeared: Bool = false
    @State private var showNavigationOptions: Bool = false
    @State private var showAllergenConflictConfirm: Bool = false
    @State private var engagement = DinerEngagementStore.shared
    @State private var automationStore = MerchantAutomationStore.shared
    @State private var couponStore = FoodLoopCouponStore.shared
    @State private var basket = SameStoreBasketStore.shared
    @State private var showBasketSheet: Bool = false
    @State private var showBasketStoreSwitchAlert: Bool = false
    @State private var bringOwnContainer: Bool = DinerEngagementStore.shared.defaultBYOCEnabled
    @State private var storeProvider: ProviderProfile?
    @State private var storeMenuListings: [FoodListing] = []
    @State private var showStoreMenuSheet: Bool = false
    @State private var selectedSiblingListing: FoodListing?

    public init(listing: FoodListing, session: AppSessionViewModel) {
        _liveListing = State(initialValue: listing)
        self.session = session
    }

    private var listing: FoodListing {
        liveListing
    }

    private var maxOrderable: Int {
        max(1, min(listing.availableQuantity, PilotPolicy.maxUnitsPerReservation))
    }

    private var resolvedProvider: ProviderProfile {
        if let storeProvider {
            return storeProvider
        }
        return ProviderProfile(
            id: listing.providerId,
            ownerUid: listing.providerOwnerUid,
            name: listing.providerName,
            contactName: "",
            phone: "",
            cityId: listing.cityId,
            zoneId: listing.zoneId,
            pickupAddress: listing.pickupAddress,
            pickupInstructions: listing.pickupInstructions,
            openingHours: "",
            coordinate: listing.coordinate,
            verificationStatus: .approved,
            verificationNotes: nil,
            approvedAt: nil,
            createdAt: listing.createdAt
        )
    }

    private var effectiveStoreMenuListings: [FoodListing] {
        storeMenuListings.isEmpty ? [listing] : storeMenuListings
    }

    private var siblingStoreListings: [FoodListing] {
        storeMenuListings.filter { $0.id != listing.id }
    }

    private var userPersonalAllergens: [String] {
        session.currentUser?.personalAllergens ?? []
    }

    private var allergenAssessment: AllergenSafetyAssessment {
        AllergenSafetyEngine.assess(listing: listing, personalAllergens: userPersonalAllergens)
    }

    private var travelEstimate: PickupTravelEstimate? {
        PickupNavigationService.estimate(
            from: session.locationService.currentCoordinate,
            fallbackZone: PilotCity.bangkok.zones.first(where: { $0.id == session.selectedZoneId ?? listing.zoneId }),
            to: listing.coordinate
        )
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                // Elastic Pull-Down Stretchy Parallax Hero Photo
                GeometryReader { geo in
                    let minY = geo.frame(in: .global).minY
                    let stretch = max(0, minY)
                    ZStack(alignment: .bottomTrailing) {
                        FoodListingImageView(
                            category: listing.category,
                            imagePath: listing.primaryImagePath,
                            height: 300 + stretch
                        )
                        .frame(width: geo.size.width, height: 300 + stretch)
                        .clipped()

                        LinearGradient(
                            colors: [.black.opacity(0.32), .clear, .black.opacity(0.24)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 300 + stretch)

                        heroOfferPill
                            .padding(.trailing, 18)
                            .padding(.bottom, 38)
                    }
                    .offset(y: minY > 0 ? -minY : minY * 0.25)
                }
                .frame(height: 300)

                // Overlapping rounded white sheet container — clean, single-line editorial typography
                VStack(alignment: .leading, spacing: 16) {
                    // 1. Full-Width Single-Line Dish Title + Calm Inline Metadata (Zero Redundant Badges)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(FL.listingTitle(listing.title))
                            .flSingleLineTitle(size: 21, weight: .bold, minScale: 0.72)
                            .foregroundStyle(FoodLoopColors.inkPrimary)

                        // Single clean inline status & dietary metadata line (replaces competing stock pill + pill clutter + progress bar)
                        let dietaryTags = DietaryTag.inferredTags(for: listing)
                        let clearance = automationStore.clearanceOffer(for: listing)
                        HStack(spacing: 6) {
                            Circle()
                                .fill(listing.availableQuantity <= 2 ? FoodLoopColors.accentDeep : FoodLoopColors.leaf)
                                .frame(width: 6.5, height: 6.5)

                            Text(
                                listing.availableQuantity > 0
                                    ? FL.t("เหลือ \(listing.availableQuantity) ชุด", "\(listing.availableQuantity) left")
                                    : FL.t("จองเต็มแล้ว", "Sold out")
                            )
                            .flSingleLineMeta(size: 13, weight: .semibold)
                            .contentTransition(.numericText())
                            .foregroundStyle(listing.availableQuantity <= 2 ? FoodLoopColors.accentDeep : FoodLoopColors.forest)

                            if let clearance {
                                Text("·")
                                    .foregroundStyle(FoodLoopColors.mutedInk)
                                Text(clearance.badgeText)
                                    .flSingleLineMeta(size: 12.5, weight: .semibold)
                                    .foregroundStyle(FoodLoopColors.accentDeep)
                            } else if !dietaryTags.isEmpty {
                                Text("·")
                                    .foregroundStyle(FoodLoopColors.mutedInk)
                                Text(dietaryTags.prefix(3).map(\.localizedTitle).joined(separator: " · "))
                                    .flSingleLineMeta(size: 12.5, weight: .regular)
                                    .foregroundStyle(FoodLoopColors.inkSecondary)
                            }

                            Spacer(minLength: 0)
                        }

                        if let liveStockNotice {
                            HStack(spacing: 6) {
                                PulsingLiveDot(
                                    color: listing.availableQuantity == 0 ? FoodLoopColors.danger : FoodLoopColors.accentDeep,
                                    size: 6
                                )
                                Text(liveStockNotice)
                                    .flSingleLineMeta(size: 11.5, weight: .semibold)
                                    .foregroundStyle(listing.availableQuantity == 0 ? FoodLoopColors.danger : FoodLoopColors.accentDeep)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(listing.availableQuantity == 0 ? FoodLoopColors.dangerSurface : FoodLoopColors.cream)
                            .clipShape(Capsule())
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }

                    // 2. Minimalist Tappable Partner Restaurant Row (Single-Line Store Name + 1-Tap Full Menu)
                    partnerRestaurantCard

                    // Above-the-fold Critical Personal Allergen Conflict Alert (when directly matched)
                    if allergenAssessment.isDirectConflict {
                        personalAllergenBanner
                    }

                    // Signature Split Pickup Time & Distance Bar matching PDF Screen 3!
                    splitPickupDistanceBar

                    // Price & Pay-at-Pickup clarity (Spec Section 5.1)
                    priceHighlightRow

                    // Warm Description
                    Text(listing.description)
                        .font(.subheadline)
                        .foregroundStyle(FoodLoopColors.inkPrimary.opacity(0.88))
                        .lineSpacing(3)

                    // Personal Allergen Cross-Check Banner for non-conflict states (compatible / unknown)
                    if !allergenAssessment.isDirectConflict {
                        personalAllergenBanner
                    }

                    // Trust & Food Safety Disclosure rows (Spec 5.2, 12.1, T-12 + Screen 3 inline layout)
                    foodSafetySection

                    // Bring-Your-Own-Container (BYOC) Eco Toggle — clean single-line row
                    HStack(spacing: 11) {
                        Image(systemName: "arrow.3.trianglepath")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(FoodLoopColors.forest)
                            .frame(width: 24)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(FL.t("นำกล่องหรือถุงผ้ามาเอง", "Bring Own Container"))
                                .flSingleLineCardTitle(size: 13.5, weight: .semibold)
                                .foregroundStyle(FoodLoopColors.inkPrimary)
                            Text(FL.t("แจ้งครัวล่วงหน้าเพื่อลดพลาสติก", "Notifies kitchen to save plastic"))
                                .flSingleLineMeta(size: 11.5)
                                .foregroundStyle(FoodLoopColors.inkSecondary)
                        }
                        Spacer(minLength: 4)
                        Toggle("", isOn: $bringOwnContainer)
                            .labelsHidden()
                            .tint(FoodLoopColors.forest)
                            .onChange(of: bringOwnContainer) { _, newValue in
                                engagement.defaultBYOCEnabled = newValue
                            }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(Color.adaptive(lightHex: 0xF7FAF8, darkHex: 0x16251C))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(FoodLoopColors.border.opacity(0.8), lineWidth: 1))

                    // More Dishes from This Partner Restaurant
                    if !siblingStoreListings.isEmpty {
                        moreFromStoreSection
                    }

                    // Cancellation & Pickup policy note (Spec 5.6)
                    VStack(alignment: .leading, spacing: 6) {
                        Label(
                            FL.t("เงื่อนไขการรับอาหารและการยกเลิก", "Pickup & Cancellation Policy"),
                            systemImage: "info.circle.fill"
                        )
                            .font(.caption.weight(.bold))
                            .foregroundStyle(FoodLoopColors.forest)
                        Text(
                            FL.t(
                                "• รับอาหารด้วยตนเองที่หน้าร้าน ที่อยู่เต็มและคำแนะนำจุดรับจะแสดงทันทีหลังยืนยันการจอง",
                                "• Self-pickup at the store counter. Full address and pickup directions appear right after booking."
                            )
                        )
                            .font(.caption)
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                        Text(
                            FL.t(
                                "• ยกเลิกได้ก่อนเวลาเริ่มรับ (\(BangkokDateFormatter.timeString(listing.pickupStartAt)) น.) เพื่อให้ระบบคืนจำนวนให้ผู้อื่นอัตโนมัติ",
                                "• Cancel before pickup starts (\(FL.timeString(listing.pickupStartAt))) to automatically return stock for others."
                            )
                        )
                            .font(.caption)
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(FoodLoopColors.canvas)
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                    if let errorMessage {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                            Text(errorMessage)
                                .font(.caption.weight(.medium))
                        }
                        .foregroundStyle(FoodLoopColors.danger)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(FoodLoopColors.dangerSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 22)
                .padding(.bottom, 28)
                .background(FoodLoopColors.surface)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .offset(y: -26)
                .opacity(sheetAppeared ? 1 : 0)
                .offset(y: sheetAppeared ? 0 : 18)
            }
        }
        .ignoresSafeArea(edges: .top)
        .background(FoodLoopColors.surface)
        .overlay(alignment: .top) {
            // Persistent floating top navigation controls above stretchy hero
            HStack(spacing: 10) {
                Button {
                    FoodLoopHaptics.lightTap()
                    dismiss()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.headline.bold())
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                        .frame(width: 40, height: 40)
                        .background(FoodLoopColors.surface.opacity(0.92))
                        .clipShape(Circle())
                        .shadow(color: .black.opacity(0.16), radius: 8, y: 3)
                }
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.9, enableHaptic: false))
                .accessibilityLabel(FL.t("ย้อนกลับ", "Back"))

                Spacer()

                Button {
                    showReportSheet = true
                } label: {
                    Image(systemName: "flag")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .background(Color.black.opacity(0.36))
                        .background(.ultraThinMaterial)
                        .clipShape(Circle())
                }
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.9))
                .accessibilityLabel(FL.t("รายงานปัญหาอาหารหรือร้านค้า", "Report food or store issue"))

                FavoriteHeartButton(
                    isFavorite: session.favoritesStore.isFavorite(listing.id),
                    style: .glassCircle
                ) {
                    session.favoritesStore.toggle(listing.id)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 54)
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .tabBar)
        .safeAreaInset(edge: .bottom) {
            stickyReserveDock
        }
        .task(id: liveListing.id) {
            withAnimation(FoodLoopSpring.gentle) {
                sheetAppeared = true
            }
            async let storeTask: Void = loadPartnerRestaurantMenu()
            async let liveStockTask: Void = observeLiveListingUpdates()
            _ = await (storeTask, liveStockTask)
        }
        .sheet(isPresented: $showStoreMenuSheet) {
            PartnerRestaurantMenuSheet(
                provider: resolvedProvider,
                listings: effectiveStoreMenuListings,
                session: session,
                onSelectListing: { chosen in
                    showStoreMenuSheet = false
                    guard chosen.id != listing.id else { return }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        selectedSiblingListing = chosen
                    }
                }
            )
        }
        .navigationDestination(item: $selectedSiblingListing) { sibling in
            ListingDetailView(listing: sibling, session: session)
        }
        .sheet(isPresented: $showPromptPayCheckout) {
            PromptPayCheckoutSheet(
                listing: listing,
                quantity: quantity,
                requestId: activeRequestId,
                session: session
            ) { pass, _ in
                engagement.setBYOC(bringOwnContainer, forReservationId: pass.reservation.id)
                OfflinePickupPassCache.shared.save(pass: pass, coordinate: listing.coordinate)
                let etaWalk = travelEstimate?.walkingMinutes
                let smartPlan = SmartPickupAssistantEngine.makeLeaveNowPlan(
                    reservation: pass.reservation,
                    stage: .orderReceived,
                    travelEstimate: travelEstimate
                )
                Task {
                    await PickupNotificationManager.shared.schedulePickupReminders(for: pass.reservation)
                    await PickupNotificationManager.shared.scheduleSmartDepartureAndLateCheckAlerts(
                        for: pass.reservation,
                        plan: smartPlan
                    )
                    await PickupLiveActivityManager.shared.startOrUpdate(
                        for: pass.reservation,
                        stage: .orderReceived,
                        etaMinutes: etaWalk
                    )
                }
                createdPass = pass
            }
        }
        .sheet(isPresented: $showAuthSheet) {
            AuthSheetView(session: session)
        }
        .sheet(isPresented: $showBasketSheet) {
            SameStoreBasketCheckoutSheet(session: session) { primaryPass in
                createdPass = primaryPass
            }
        }
        .alert(FL.t("เปลี่ยนตะกร้าเป็นร้านนี้หรือไม่?", "Switch Store Basket?"), isPresented: $showBasketStoreSwitchAlert) {
            Button(FL.t("ยกเลิก", "Keep Current"), role: .cancel) {}
            Button(FL.t("เริ่มตะกร้าร้านนี้", "Switch Store"), role: .destructive) {
                FoodLoopHaptics.mediumTap()
                withAnimation(FoodLoopSpring.snappy) {
                    basket.replaceBasket(with: listing, quantity: quantity)
                }
                showBasketSheet = true
            }
        } message: {
            Text(
                FL.t(
                    "ตะกร้าของคุณมีอาหารจากร้าน \"\(basket.activeProviderName ?? "")\" อยู่แล้ว ต้องการเปลี่ยนมาสั่งรวมหลายเมนูจากร้าน \"\(listing.providerName)\" แทนไหม?",
                    "Your basket already has dishes from \"\(FL.providerName(basket.activeProviderName ?? ""))\". Replace it to bundle meals from \"\(FL.providerName(listing.providerName))\"?"
                )
            )
        }
        .sheet(isPresented: $showReportSheet) {
            ReportIssueSheet(
                session: session,
                targetType: "listing",
                targetId: listing.id,
                targetName: FL.listingTitle(listing.title)
            )
        }
        .confirmationDialog(
            FL.t("นำทางไปยัง \(listing.providerName)", "Directions to \(FL.providerName(listing.providerName))"),
            isPresented: $showNavigationOptions,
            titleVisibility: .visible
        ) {
            let walkEta = travelEstimate.map {
                FL.t($0.walkingETAText, "~\($0.walkingMinutes) min walk")
            } ?? FL.t("เดิน", "Walk")
            let driveEta = travelEstimate.map {
                FL.t($0.drivingETAText, "~\($0.drivingMinutes) min ride")
            } ?? FL.t("ขับรถ", "Drive")
            let areaText = FL.t(
                listing.approximateAreaText,
                "\(FL.zoneDisplayName(cityId: listing.cityId, zoneId: listing.zoneId)), \(FL.cityName(listing.cityId))"
            )
            let storeName = FL.providerName(listing.providerName)
            Button(FL.t("Apple Maps · เดินเท้า (\(walkEta))", "Apple Maps · Walk (\(walkEta))")) {
                PickupNavigationService.openInAppleMaps(
                    coordinate: listing.coordinate,
                    placeName: storeName,
                    address: areaText,
                    walking: true
                )
            }
            Button(FL.t("Apple Maps · ขับรถ/มอเตอร์ไซค์ (\(driveEta))", "Apple Maps · Drive / Ride (\(driveEta))")) {
                PickupNavigationService.openInAppleMaps(
                    coordinate: listing.coordinate,
                    placeName: storeName,
                    address: areaText,
                    walking: false
                )
            }
            Button(FL.t("เปิดใน Google Maps", "Open in Google Maps")) {
                PickupNavigationService.openInGoogleMaps(
                    coordinate: listing.coordinate,
                    walking: travelEstimate?.prefersWalking ?? true
                )
            }
            Button(FL.t("ยกเลิก", "Cancel"), role: .cancel) {}
        } message: {
            let areaText = FL.t(
                listing.approximateAreaText,
                "\(FL.zoneDisplayName(cityId: listing.cityId, zoneId: listing.zoneId)), \(FL.cityName(listing.cityId))"
            )
            Text(
                FL.t(
                    "\(listing.approximateAreaText) · ที่อยู่หน้าร้านเต็มจะแสดงบนบัตร QR หลังจอง",
                    "\(areaText) · Exact store address appears on your QR pass after booking"
                )
            )
        }
        .alert(FL.t("แจ้งเตือนสารก่อภูมิแพ้ส่วนตัว", "Personal Allergen Alert"), isPresented: $showAllergenConflictConfirm) {
            Button(FL.t("ยกเลิก", "Cancel"), role: .cancel) {}
            Button(FL.t("ยืนยันจองต่อ (รับทราบความเสี่ยง)", "Continue Anyway (Acknowledge Risk)"), role: .destructive) {
                proceedWithBookingFlow()
            }
        } message: {
            let matchedList = allergenAssessment.matchedAllergens.map(FL.allergen).joined(separator: ", ")
            Text(
                FL.t(
                    "เมนู \"\(listing.title)\" มีส่วนผสมของ \(matchedList) ซึ่งตรงกับรายการที่คุณระบุว่าแพ้ในโปรไฟล์ คุณยืนยันที่จะจองต่อหรือไม่ (เช่น จองให้ผู้อื่น)?",
                    "\"\(FL.listingTitle(listing.title))\" contains \(matchedList), matching your allergy profile. Continue reserving anyway?"
                )
            )
        }
        .onAppear {
            if case .directConflict(let matched) = allergenAssessment {
                let list = matched.map(FL.allergen).joined(separator: ", ")
                FoodLoopSpeechAccessibilityManager.announce(
                    FL.t("คำเตือนภูมิแพ้ เมนูนี้มี \(list)", "Allergen warning: this dish contains \(list)")
                )
            }
        }
        .onDisappear {
            FoodLoopSpeechAccessibilityManager.shared.stop()
        }
        .navigationDestination(item: $createdPass) { pass in
            PickupPassView(pass: pass, session: session)
        }
    }

    private var heroOfferPill: some View {
        let (label, bg): (String, Color) = {
            if listing.priceMode == .free { return (FL.t("แจกฟรี", "Free ฿0"), FoodLoopColors.leaf) }
            if let pct = listing.verifiedDiscountPercent { return (FL.t("ลด \(pct)%", "-\(pct)%"), FoodLoopColors.leaf) }
            return (FL.t("ราคาพิเศษ", "Special"), FoodLoopColors.accent)
        }()

        return Text(label)
            .font(.subheadline.weight(.heavy))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(bg)
            .clipShape(Capsule())
            .shadow(color: bg.opacity(0.38), radius: 8, y: 4)
    }

    private func observeLiveListingUpdates() async {
        let targetId = liveListing.id
        do {
            for try await updated in session.dependencies.listingRepository.observeListing(id: targetId) {
                let previousQty = liveListing.availableQuantity
                let previousStatus = liveListing.status
                withAnimation(FoodLoopSpring.snappy) {
                    liveListing = updated
                    let newMax = max(1, min(updated.availableQuantity, PilotPolicy.maxUnitsPerReservation))
                    if quantity > newMax {
                        quantity = newMax
                        activeRequestId = UUID().uuidString
                    }
                    if updated.availableQuantity != previousQty || updated.status != previousStatus {
                        if updated.availableQuantity <= 0 || !updated.isBookable() {
                            liveStockNotice = FL.t("รายการนี้เพิ่งถูกจองเต็มเมื่อสักครู่", "This dish just sold out")
                        } else if updated.availableQuantity < previousQty {
                            liveStockNotice = FL.t(
                                "อัปเดตสด: เหลือ \(updated.availableQuantity) ชุดแล้ว",
                                "Live update: only \(updated.availableQuantity) left"
                            )
                        } else if updated.availableQuantity > previousQty {
                            liveStockNotice = FL.t(
                                "อัปเดตสด: มีจำนวนว่างเพิ่มเป็น \(updated.availableQuantity) ชุด",
                                "Live update: \(updated.availableQuantity) available now"
                            )
                        }
                    }
                }
            }
        } catch is CancellationError {
            // Normal dismissal
        } catch {}
    }

    private func loadPartnerRestaurantMenu() async {
        if let providers = try? await session.dependencies.providerRepository.fetchApprovedProviders(cityId: listing.cityId),
           let matched = providers.first(where: { $0.id == listing.providerId })
        {
            storeProvider = matched
        }
        var cityFilter = ListingFilter()
        cityFilter.cityId = listing.cityId
        do {
            for try await items in session.dependencies.listingRepository.observeListings(filter: cityFilter) {
                let storeItems = RestaurantMenuCatalog.filter(
                    listings: items.filter { $0.providerId == listing.providerId },
                    tab: .all
                )
                storeMenuListings = storeItems
                break
            }
        } catch {}
    }

    /// Clean single-row Partner Restaurant card: untruncated single-line store name, calm metadata,
    /// subtle Follow bell toggle, and direct 1-tap access to the restaurant's full menu.
    private var partnerRestaurantCard: some View {
        let trust = engagement.storeTrustSummary(forProviderId: listing.providerId)
        let isFollowingStore = engagement.isFollowing(providerId: listing.providerId)
        let totalMenuCount = effectiveStoreMenuListings.count
        let zoneLabel = FL.zoneDisplayName(cityId: listing.cityId, zoneId: listing.zoneId)

        return HStack(alignment: .center, spacing: 10) {
            Button {
                FoodLoopHaptics.lightTap()
                showStoreMenuSheet = true
            } label: {
                HStack(alignment: .center, spacing: 10) {
                    Image(systemName: "storefront")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(FoodLoopColors.forest)
                        .frame(width: 22)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Text(FL.providerName(listing.providerName))
                                .flSingleLineCardTitle(size: 15, weight: .semibold, minScale: 0.78)
                                .foregroundStyle(FoodLoopColors.inkPrimary)
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 11.5))
                                .foregroundStyle(FoodLoopColors.leaf)
                                .accessibilityLabel(FL.t("ร้านค้าผ่านการตรวจสอบแล้ว", "Verified partner store"))
                        }

                        Text("★ \(trust.formattedScore) · \(zoneLabel)")
                            .flSingleLineMeta(size: 12, weight: .regular)
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                    }

                    Spacer(minLength: 4)

                    HStack(spacing: 3) {
                        Text(
                            totalMenuCount > 1
                                ? FL.t("ดูเมนู (\(totalMenuCount))", "Menu (\(totalMenuCount))")
                                : FL.t("ดูเมนู", "Menu")
                        )
                        .flSingleLineMeta(size: 12.5, weight: .semibold)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(FoodLoopColors.forest)
                    .fixedSize()
                }
            }
            .buttonStyle(.plain)

            Divider()
                .frame(height: 22)
                .overlay(FoodLoopColors.border.opacity(0.8))

            Button {
                FoodLoopHaptics.mediumTap()
                withAnimation(FoodLoopSpring.snappy) {
                    _ = engagement.toggleFollow(providerId: listing.providerId)
                }
            } label: {
                Image(systemName: isFollowingStore ? "bell.fill" : "bell")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(isFollowingStore ? FoodLoopColors.forest : FoodLoopColors.inkSecondary)
                    .frame(width: 30, height: 30)
                    .background(isFollowingStore ? FoodLoopColors.mint : Color.clear)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isFollowingStore ? FL.t("เลิกติดตามร้าน", "Unfollow store") : FL.t("ติดตามร้าน", "Follow store"))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Color.adaptive(lightHex: 0xFAFBF9, darkHex: 0x16251C))
        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .stroke(FoodLoopColors.border.opacity(0.85), lineWidth: 1)
        )
    }

    /// Minimal horizontal shelf showcasing other dishes from the same partner restaurant.
    private var moreFromStoreSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(FL.t("เมนูอื่นจากร้านนี้", "More from This Store"))
                    .flSingleLineHeading(size: 15.5, weight: .semibold)
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                Spacer(minLength: 6)
                Button {
                    FoodLoopHaptics.lightTap()
                    showStoreMenuSheet = true
                } label: {
                    HStack(spacing: 3) {
                        Text(FL.t("ทั้งหมด (\(effectiveStoreMenuListings.count))", "All (\(effectiveStoreMenuListings.count))"))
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
                HStack(spacing: 11) {
                    ForEach(siblingStoreListings.prefix(6)) { sibling in
                        let isOpen = sibling.isBookable()
                        let isWaitlisted = engagement.isWaitlisted(listingId: sibling.id)
                        Button {
                            FoodLoopHaptics.lightTap()
                            if isOpen {
                                selectedSiblingListing = sibling
                            } else {
                                showStoreMenuSheet = true
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 0) {
                                ZStack(alignment: .topLeading) {
                                    FoodListingImageView(
                                        category: sibling.category,
                                        imagePath: sibling.primaryImagePath,
                                        height: 92
                                    )
                                    .frame(width: 174, height: 92)
                                    .saturation(isOpen ? 1.0 : 0.28)

                                    if !isOpen {
                                        Text(isWaitlisted ? FL.t("ตั้งเตือนแล้ว", "Waitlisted") : FL.t("จองเต็ม", "Sold Out"))
                                            .flScaledFont(size: 9.5, weight: .bold)
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 3)
                                            .background(isWaitlisted ? FoodLoopColors.forest : Color.black.opacity(0.68))
                                            .clipShape(Capsule())
                                            .padding(7)
                                    } else if sibling.priceMode == .free {
                                        Text(FL.t("ฟรี", "Free"))
                                            .flScaledFont(size: 9.5, weight: .bold)
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 3)
                                            .background(FoodLoopColors.leaf)
                                            .clipShape(Capsule())
                                            .padding(7)
                                    } else if let pct = sibling.verifiedDiscountPercent {
                                        Text("-\(pct)%")
                                            .flScaledFont(size: 9.5, weight: .bold)
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 3)
                                            .background(FoodLoopColors.accentDeep)
                                            .clipShape(Capsule())
                                            .padding(7)
                                    }
                                }
                                .frame(width: 174, height: 92)
                                .clipped()

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(FL.listingTitle(sibling.title))
                                        .flSingleLineCardTitle(size: 13, weight: .semibold, minScale: 0.84)
                                        .foregroundStyle(FoodLoopColors.inkPrimary)

                                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                                        Text(sibling.priceMode == .free ? FL.t("ฟรี", "Free") : THBFormatter.format(satang: sibling.offerPriceSatang))
                                            .flSingleLineMeta(size: 12.5, weight: .bold)
                                            .foregroundStyle(sibling.priceMode == .free ? FoodLoopColors.leaf : FoodLoopColors.forest)
                                        if let orig = sibling.originalPriceSatang, orig > sibling.offerPriceSatang {
                                            Text(THBFormatter.format(satang: orig))
                                                .flScaledFont(size: 10.5)
                                                .strikethrough()
                                                .foregroundStyle(FoodLoopColors.mutedInk)
                                        }
                                        Spacer(minLength: 2)
                                        Text(isOpen ? FL.t("เหลือ \(sibling.availableQuantity)", "\(sibling.availableQuantity) left") : FL.t("แจ้งเตือน", "Notify"))
                                            .flSingleLineMeta(size: 10.5, weight: .medium)
                                            .foregroundStyle(isOpen ? FoodLoopColors.inkSecondary : FoodLoopColors.forest)
                                    }
                                }
                                .padding(9)
                            }
                            .frame(width: 174, alignment: .leading)
                            .background(FoodLoopColors.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(FoodLoopColors.border, lineWidth: 1))
                        }
                        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    /// Clean unified Pickup Time & Tappable Distance/Maps bar (combines ETA + 1-tap navigation without duplicate cards)
    private var splitPickupDistanceBar: some View {
        HStack(spacing: 0) {
            HStack(spacing: 9) {
                Image(systemName: "clock")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(FoodLoopColors.forest)
                VStack(alignment: .leading, spacing: 2) {
                    Text(FL.t("รับได้ถึง", "Pick up by"))
                        .flSingleLineMeta(size: 11, weight: .regular)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                    Text(FL.t(BangkokDateFormatter.pickupUntilString(listing.pickupEndAt), "Today \(FL.timeString(listing.pickupEndAt))"))
                        .flSingleLineCardTitle(size: 14, weight: .semibold, minScale: 0.82)
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            Rectangle()
                .fill(FoodLoopColors.border)
                .frame(width: 1, height: 32)

            Button {
                FoodLoopHaptics.lightTap()
                showNavigationOptions = true
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: travelEstimate?.primarySymbolName ?? "location.north")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(FoodLoopColors.forest)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(travelEstimate?.localizedPrimaryETAText ?? FL.t("เส้นทาง", "Route"))
                            .flSingleLineMeta(size: 11, weight: .medium)
                            .foregroundStyle(FoodLoopColors.forest)
                        HStack(spacing: 3) {
                            Text(distanceShortText)
                                .flSingleLineCardTitle(size: 14, weight: .semibold, minScale: 0.82)
                                .foregroundStyle(FoodLoopColors.inkPrimary)
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(FoodLoopColors.forest)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(FL.t("เปิดแผนที่นำทางไปยังร้านค้า", "Open directions to store"))
        }
        .background(Color.adaptive(lightHex: 0xF7F9F7, darkHex: 0x16251C))
        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .stroke(FoodLoopColors.border.opacity(0.85), lineWidth: 1)
        )
    }

    private var distanceShortText: String {
        if let travelEstimate {
            return travelEstimate.localizedDistanceText
        }
        return FL.zoneShortName(PilotCity.bangkok.zones.first(where: { $0.id == PilotCity.canonicalZoneId(listing.zoneId) }))
    }

    @ViewBuilder
    private var personalAllergenBanner: some View {
        switch allergenAssessment {
        case .noProfileConfigured:
            EmptyView()
        case .directConflict(let matched):
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.shield.fill")
                        .font(.title3.bold())
                        .foregroundStyle(FoodLoopColors.danger)
                    VStack(alignment: .leading, spacing: 1.5) {
                        Text(FL.t("แจ้งเตือนสารก่อภูมิแพ้ส่วนตัว!", "Personal Allergen Alert!"))
                            .font(.subheadline.weight(.heavy))
                            .foregroundStyle(FoodLoopColors.danger)
                        Text(FL.t("เมนูนี้มีส่วนผสมที่ตรงกับรายการที่คุณระบุว่าแพ้ในโปรไฟล์", "This dish contains ingredients matching your allergy profile."))
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                    }
                }

                HStack(spacing: 6) {
                    ForEach(matched, id: \.self) { allergen in
                        HStack(spacing: 4) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .flScaledFont(size: 9)
                            Text(FL.allergen(allergen))
                                .font(.caption2.weight(.heavy))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(FoodLoopColors.danger)
                        .clipShape(Capsule())
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(FoodLoopColors.dangerSurface)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .flAccessibleBorder(
                RoundedRectangle(cornerRadius: 16, style: .continuous),
                color: FoodLoopColors.danger.opacity(0.50),
                lineWidth: 1.4
            )
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityLabel(
                FL.t(
                    "คำเตือนสารก่อภูมิแพ้ส่วนตัว เมนูนี้มี \(matched.map(FL.allergen).joined(separator: ", "))",
                    "Personal allergen warning. This dish contains \(matched.map(FL.allergen).joined(separator: ", "))."
                )
            )
        case .unverifiedListing:
            let userAllergenList = userPersonalAllergens.map(FL.allergen).joined(separator: ", ")
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.subheadline.bold())
                    .foregroundStyle(FoodLoopColors.accentDeep)
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 2) {
                    Text(FL.t("ร้านไม่ได้ยืนยันสารก่อภูมิแพ้ (โปรดสอบถามหน้าร้าน)", "Allergens not disclosed (verify at counter)"))
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(FoodLoopColors.accentDeep)
                    Text(FL.t("คุณระบุว่าแพ้ \(userAllergenList) — ระบบไม่สามารถยืนยันความปลอดภัยแทนร้านได้", "Your profile lists \(userAllergenList) — FoodLoop never assumes undisclosed dishes are safe."))
                        .font(.caption2)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(FoodLoopColors.cream)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(FoodLoopColors.accent.opacity(0.55), lineWidth: 1)
            )
        case .compatible:
            let userAllergenList = userPersonalAllergens.map(FL.allergen).joined(separator: ", ")
            HStack(spacing: 9) {
                Image(systemName: "checkmark.shield.fill")
                    .font(.subheadline.bold())
                    .foregroundStyle(FoodLoopColors.leaf)
                VStack(alignment: .leading, spacing: 1.5) {
                    Text(FL.t("ไม่พบ \(userAllergenList) ในรายการที่ร้านแจ้งไว้", "No \(userAllergenList) listed in store disclosure"))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(FoodLoopColors.forest)
                    Text(FL.t("ควรตรวจสอบการปนเปื้อนข้ามกับพนักงานหน้าร้านอีกครั้งหากมีอาการแพ้รุนแรง", "Always confirm cross-contact with staff for severe allergies."))
                        .flScaledFont(size: 10.5)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(FoodLoopColors.mint.opacity(0.55))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(FoodLoopColors.forest.opacity(0.18), lineWidth: 1)
            )
        }
    }

    private var priceHighlightRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if listing.priceMode == .free {
                Text(FL.t("ฟรี", "Free"))
                    .flSingleLineTitle(size: 26, weight: .bold)
                    .foregroundStyle(FoodLoopColors.leaf)
                Text(FL.t("ไม่มีค่าอาหาร", "No charge"))
                    .flSingleLineMeta(size: 13, weight: .medium)
                    .foregroundStyle(FoodLoopColors.forest)
            } else {
                Text(THBFormatter.format(satang: listing.offerPriceSatang))
                    .flSingleLineTitle(size: 26, weight: .bold)
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                if let original = listing.originalPriceSatang, original > listing.offerPriceSatang {
                    Text(THBFormatter.format(satang: original))
                        .font(.subheadline)
                        .strikethrough()
                        .foregroundStyle(FoodLoopColors.mutedInk)
                }
                Text(FL.t("/ ชุด", "/ set"))
                    .flSingleLineMeta(size: 12.5, weight: .regular)
                    .foregroundStyle(FoodLoopColors.inkSecondary)

                Spacer(minLength: 4)

                HStack(spacing: 4) {
                    Image(systemName: "qrcode.viewfinder")
                        .font(.system(size: 11, weight: .medium))
                    Text(FL.t("พร้อมเพย์ · คืนเงินอัตโนมัติ", "PromptPay · Auto-refund"))
                        .flSingleLineMeta(size: 11.5, weight: .medium)
                }
                .foregroundStyle(Color.adaptive(lightHex: 0x113566, darkHex: 0x7CC5FF))
            }
        }
    }

    private var localizedAllergenDisplayText: String {
        if listing.allergenUnknown {
            return FL.t(
                "ไม่ทราบ / ไม่สามารถยืนยันสารก่อภูมิแพ้ได้ (โปรดสอบถามร้านก่อนบริโภค)",
                "Unknown / Unverified allergens — please verify with store staff before eating"
            )
        }
        if listing.allergenDisclosure.isEmpty {
            return FL.t(
                "ไม่ได้ระบุข้อมูลสารก่อภูมิแพ้ — โปรดสอบถามร้านก่อนบริโภค",
                "Allergens not specified — please check with store staff before eating"
            )
        }
        let items = listing.allergenDisclosure.map(FL.allergen).joined(separator: ", ")
        return FL.t(
            "มีส่วนผสมที่อาจก่อให้เกิดภูมิแพ้: \(items)",
            "Contains potential allergens: \(items)"
        )
    }

    /// Clean inline allergen & food-safety block matching PDF Screen 3 while enforcing T-12
    private var foodSafetySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: listing.allergenUnknown ? "exclamationmark.triangle.fill" : "allergens")
                    .font(.subheadline)
                    .foregroundStyle(listing.allergenUnknown ? FoodLoopColors.accentDeep : FoodLoopColors.forest)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(FL.t("ข้อมูลสารก่อภูมิแพ้", "Allergen Disclosure"))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                    Text(localizedAllergenDisplayText)
                        .font(.caption)
                        .foregroundStyle(listing.allergenUnknown ? FoodLoopColors.accentDeep : FoodLoopColors.inkSecondary)
                }
            }

            Divider()

            HStack(spacing: 10) {
                Image(systemName: "flame.fill")
                    .font(.subheadline)
                    .foregroundStyle(FoodLoopColors.forest)
                    .frame(width: 24)
                Text(
                    FL.t(
                        "เวลาจัดเตรียมอาหาร: วันนี้ \(BangkokDateFormatter.timeString(listing.preparedAt)) น.",
                        "Prepared: Today at \(FL.timeString(listing.preparedAt))"
                    )
                )
                    .font(.caption.weight(.medium))
                    .foregroundStyle(FoodLoopColors.inkPrimary)
            }

            HStack(spacing: 10) {
                Image(systemName: listing.storageMethod.systemImage)
                    .font(.subheadline)
                    .foregroundStyle(FoodLoopColors.forest)
                    .frame(width: 24)
                Text(
                    FL.t(
                        "วิธีเก็บรักษา: \(listing.storageMethod.displayNameTh)",
                        "Storage: \(FL.storageMethod(listing.storageMethod))"
                    )
                )
                    .font(.caption.weight(.medium))
                    .foregroundStyle(FoodLoopColors.inkPrimary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(listing.allergenUnknown ? FoodLoopColors.cream : FoodLoopColors.mint.opacity(0.45))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(listing.allergenUnknown ? FoodLoopColors.accent : FoodLoopColors.border, lineWidth: 1)
        )
    }

    /// Bottom reservation dock matching PDF Screen 3 (`จำนวนที่ต้องการ  - 1 +` + pill `จองอาหาร` CTA)
    private var stickyReserveDock: some View {
        VStack(spacing: 12) {
            HStack {
                Text(FL.t("จำนวนที่ต้องการ", "Quantity"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FoodLoopColors.inkPrimary)

                Spacer()

                HStack(spacing: 16) {
                    Button {
                        if quantity > 1 {
                            FoodLoopHaptics.selectionTick()
                            withAnimation(FoodLoopSpring.snappy) {
                                quantity -= 1
                                activeRequestId = UUID().uuidString
                            }
                        }
                    } label: {
                        Image(systemName: "minus")
                            .font(.subheadline.bold())
                            .foregroundStyle(quantity > 1 ? FoodLoopColors.inkPrimary : FoodLoopColors.mutedInk.opacity(0.4))
                            .frame(width: 30, height: 30)
                    }
                    .disabled(quantity <= 1)
                    .accessibilityLabel(FL.t("ลดจำนวน", "Decrease quantity"))

                    Text("\(quantity)")
                        .font(.headline.bold().monospacedDigit())
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                        .contentTransition(.numericText())
                        .frame(minWidth: 22)
                        .accessibilityLabel(FL.t("จำนวน \(quantity) ชุด", "Quantity \(quantity)"))

                    Button {
                        if quantity < maxOrderable {
                            FoodLoopHaptics.selectionTick()
                            withAnimation(FoodLoopSpring.snappy) {
                                quantity += 1
                                activeRequestId = UUID().uuidString
                            }
                        }
                    } label: {
                        Image(systemName: "plus")
                            .font(.subheadline.bold())
                            .foregroundStyle(quantity < maxOrderable ? FoodLoopColors.inkPrimary : FoodLoopColors.mutedInk.opacity(0.4))
                            .frame(width: 30, height: 30)
                    }
                    .disabled(quantity >= maxOrderable)
                    .accessibilityLabel(FL.t("เพิ่มจำนวน", "Increase quantity"))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.adaptive(lightHex: 0xF4F6F4, darkHex: 0x16251C))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(FoodLoopColors.border, lineWidth: 1))
                .accessibilityElement(children: .contain)
                .accessibilityValue(FL.t("\(quantity) ชุด", "\(quantity) set(s)"))
            }

            if !listing.isBookable() && listing.availableQuantity == 0 {
                let isWaitlisted = engagement.isWaitlisted(listingId: listing.id)
                Button {
                    FoodLoopHaptics.mediumTap()
                    withAnimation(FoodLoopSpring.snappy) {
                        _ = engagement.toggleWaitlist(listingId: listing.id)
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: isWaitlisted ? "bell.badge.fill" : "bell.and.waves.left.and.right")
                            .font(.headline)
                        Text(
                            isWaitlisted
                                ? FL.t("เปิดแจ้งเตือนหลุดจองแล้ว ✓", "Waitlist Rescue Alert Active ✓")
                                : FL.t("แจ้งเตือนเมื่อมีคนปล่อยสิทธิ์", "Notify Me If Released")
                        )
                        .font(.headline.weight(.bold))
                    }
                    .foregroundStyle(isWaitlisted ? FoodLoopColors.forest : .white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(isWaitlisted ? FoodLoopColors.mint : FoodLoopColors.accentDeep)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(isWaitlisted ? FoodLoopColors.forest.opacity(0.28) : Color.clear, lineWidth: 1))
                }
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))
            } else {
                let subtotalSatang = listing.offerPriceSatang * quantity
                let bestClaimedCoupon = listing.priceMode == .discounted
                    ? couponStore.bestEligibleClaimedCoupon(for: listing, quantity: quantity)
                    : nil
                let claimedDiscountSatang = bestClaimedCoupon.map {
                    couponStore.discountSatang(for: $0, listing: listing, quantity: quantity)
                } ?? 0
                let bestUnclaimedCoupon: FoodLoopCoupon? = {
                    guard listing.priceMode == .discounted, bestClaimedCoupon == nil else { return nil }
                    return couponStore.allCoupons
                        .filter { !couponStore.isClaimed($0.id) && !couponStore.isRedeemed($0.id) }
                        .filter { couponStore.discountSatang(for: $0, listing: listing, quantity: quantity) > 0 }
                        .max {
                            couponStore.discountSatang(for: $0, listing: listing, quantity: quantity)
                                < couponStore.discountSatang(for: $1, listing: listing, quantity: quantity)
                        }
                }()

                // Live Voucher Preview / 1-Tap Instant Claim Ribbon directly above Checkout CTA
                if listing.isBookable(), listing.priceMode == .discounted {
                    if let activeVoucher = bestClaimedCoupon, claimedDiscountSatang > 0 {
                        let netAfterVoucher = max(FoodLoopCouponStore.minimumPayableFloorSatang, subtotalSatang - claimedDiscountSatang)
                        HStack(spacing: 7) {
                            Image(systemName: "ticket.fill")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(FoodLoopColors.forest)
                            Text(
                                FL.t(
                                    "ใช้โค้ด \(activeVoucher.code) ลดเพิ่ม \(THBFormatter.format(satang: claimedDiscountSatang)) → เหลือ \(THBFormatter.format(satang: netAfterVoucher))",
                                    "Code \(activeVoucher.code) saves \(THBFormatter.format(satang: claimedDiscountSatang)) → \(THBFormatter.format(satang: netAfterVoucher))"
                                )
                            )
                            .flSingleLineMeta(size: 11.5, weight: .bold)
                            .foregroundStyle(FoodLoopColors.forest)
                            Spacer(minLength: 4)
                            Image(systemName: "checkmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(FoodLoopColors.leaf)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(FoodLoopColors.mint)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    } else if let claimable = bestUnclaimedCoupon {
                        let potentialSave = couponStore.discountSatang(for: claimable, listing: listing, quantity: quantity)
                        Button {
                            FoodLoopHaptics.successBurst()
                            withAnimation(FoodLoopSpring.bouncy) {
                                _ = couponStore.claimCoupon(id: claimable.id)
                            }
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: "gift.fill")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(FoodLoopColors.accentDeep)
                                Text(
                                    FL.t(
                                        "มีโค้ด \(claimable.code) ลดเพิ่มอีก \(THBFormatter.format(satang: potentialSave))!",
                                        "Grab \(claimable.code) for extra \(THBFormatter.format(satang: potentialSave)) off!"
                                    )
                                )
                                .flSingleLineMeta(size: 11.5, weight: .bold)
                                .foregroundStyle(FoodLoopColors.inkPrimary)
                                Spacer(minLength: 4)
                                Text(FL.t("เก็บใช้เลย", "Claim"))
                                    .font(.caption2.weight(.heavy))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(FoodLoopColors.accentDeep)
                                    .clipShape(Capsule())
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7.5)
                            .background(FoodLoopColors.cream)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(FoodLoopColors.marigold.opacity(0.45), lineWidth: 1)
                            )
                        }
                        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
                    }
                }

                let buttonTitle: String = {
                    if !listing.isBookable() { return FL.t("ปิดรับจองแล้ว", "Closed for Reservations") }
                    if listing.priceMode == .free { return FL.t("จองอาหารฟรี (\(quantity) ชุด)", "Reserve Free Meal (\(quantity))") }
                    let netSatang = claimedDiscountSatang > 0
                        ? max(FoodLoopCouponStore.minimumPayableFloorSatang, subtotalSatang - claimedDiscountSatang)
                        : subtotalSatang
                    let total = THBFormatter.format(satang: netSatang)
                    return FL.t("ชำระผ่านพร้อมเพย์ · \(total)", "Pay with PromptPay · \(total)")
                }()

                HStack(spacing: 10) {
                    if listing.isBookable() {
                        let storeBasketCount = basket.containsStore(listing.providerId) ? basket.totalItemCount : 0
                        Button {
                            FoodLoopHaptics.mediumTap()
                            if storeBasketCount > 0 && basket.quantity(for: listing.id) > 0 {
                                showBasketSheet = true
                            } else {
                                let outcome = basket.add(listing: listing, quantity: quantity)
                                switch outcome {
                                case .added, .updatedQuantity:
                                    FoodLoopHaptics.successBurst()
                                    showBasketSheet = true
                                case .requiresStoreSwitch:
                                    showBasketStoreSwitchAlert = true
                                case .maxQuantityReached:
                                    showBasketSheet = true
                                case .unavailable:
                                    FoodLoopHaptics.warningBuzz()
                                }
                            }
                        } label: {
                            ZStack(alignment: .topTrailing) {
                                VStack(spacing: 1.5) {
                                    Image(systemName: storeBasketCount > 0 ? "basket.fill" : "cart.badge.plus")
                                        .font(.system(size: 16, weight: .bold))
                                    Text(FL.t("ตะกร้า", "Basket"))
                                        .font(.system(size: 9.5, weight: .bold))
                                }
                                .foregroundStyle(FoodLoopColors.forest)
                                .frame(width: 62, height: 54)
                                .background(FoodLoopColors.mint)
                                .clipShape(Capsule())
                                .overlay(Capsule().stroke(FoodLoopColors.forest.opacity(0.28), lineWidth: 1))

                                if storeBasketCount > 0 {
                                    Text("\(storeBasketCount)")
                                        .font(.system(size: 10, weight: .black, design: .rounded))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 5.5)
                                        .padding(.vertical, 2)
                                        .background(FoodLoopColors.coralFlash)
                                        .clipShape(Capsule())
                                        .offset(x: 2, y: -3)
                                }
                            }
                        }
                        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
                        .accessibilityLabel(
                            storeBasketCount > 0
                                ? FL.t("เปิดตะกร้าร้านนี้ (\(storeBasketCount) ชุด)", "Open store basket (\(storeBasketCount) items)")
                                : FL.t("เพิ่มลงตะกร้าเพื่อสั่งรวมหลายเมนูจากร้านนี้", "Add to store basket to combine multiple dishes")
                        )
                    }

                    Button {
                        guard session.isSignedIn else {
                            FoodLoopHaptics.lightTap()
                            showAuthSheet = true
                            return
                        }
                        if allergenAssessment.isDirectConflict {
                            FoodLoopHaptics.warningBuzz()
                            showAllergenConflictConfirm = true
                        } else {
                            proceedWithBookingFlow()
                        }
                    } label: {
                        HStack(spacing: 8) {
                            if justSucceeded {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.headline)
                                    .transition(.scale.combined(with: .opacity))
                                Text(FL.t("จองสำเร็จ! กำลังเปิด QR...", "Booked! Opening QR Pass..."))
                                    .font(.headline.weight(.bold))
                            } else if isReserving {
                                ProgressView().tint(.white)
                                Text(FL.t("กำลังยืนยันกับระบบ...", "Confirming reservation..."))
                                    .font(.headline.weight(.bold))
                            } else {
                                Image(systemName: listing.priceMode == .discounted ? "qrcode.viewfinder" : "bag.badge.plus")
                                    .font(.headline)
                                Text(buttonTitle)
                                    .font(.headline.weight(.bold))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.80)
                            }
                        }
                        .animation(FoodLoopSpring.snappy, value: justSucceeded)
                        .animation(FoodLoopSpring.snappy, value: isReserving)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(
                            LinearGradient(
                                colors: (!listing.isBookable() || session.isOfflineRestricted)
                                    ? [FoodLoopColors.leaf.opacity(0.45), FoodLoopColors.forest.opacity(0.45)]
                                    : [FoodLoopColors.leaf, FoodLoopColors.forest],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .clipShape(Capsule())
                        .shimmerSweep()
                        .shadow(color: FoodLoopColors.forest.opacity(0.28), radius: 10, y: 5)
                    }
                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))
                    .disabled(!listing.isBookable() || isReserving || session.isOfflineRestricted)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(FoodLoopColors.surface)
        .overlay(alignment: .top) { Divider() }
    }

    private func proceedWithBookingFlow() {
        FoodLoopHaptics.mediumTap()
        if listing.priceMode == .discounted {
            showPromptPayCheckout = true
        } else {
            Task { await performReservation() }
        }
    }

    private func performReservation() async {
        isReserving = true
        errorMessage = nil
        defer { isReserving = false }

        do {
            let pass = try await session.dependencies.reserveFoodUseCase.execute(
                listing: listing,
                quantity: quantity,
                requestId: activeRequestId
            )
            // Cache Zero-PII single-use QR offline + persist BYOC kitchen flag + schedule reminders + start Dynamic Island
            engagement.setBYOC(bringOwnContainer, forReservationId: pass.reservation.id)
            OfflinePickupPassCache.shared.save(pass: pass, coordinate: listing.coordinate)
            let etaWalk = travelEstimate?.walkingMinutes
            let smartPlan = SmartPickupAssistantEngine.makeLeaveNowPlan(
                reservation: pass.reservation,
                stage: .orderReceived,
                travelEstimate: travelEstimate
            )
            Task {
                await PickupNotificationManager.shared.schedulePickupReminders(for: pass.reservation)
                await PickupNotificationManager.shared.scheduleSmartDepartureAndLateCheckAlerts(
                    for: pass.reservation,
                    plan: smartPlan
                )
                await PickupLiveActivityManager.shared.startOrUpdate(
                    for: pass.reservation,
                    stage: .orderReceived,
                    etaMinutes: etaWalk
                )
            }
            FoodLoopHaptics.successBurst()
            withAnimation(FoodLoopSpring.bouncy) {
                justSucceeded = true
            }
            try? await Task.sleep(for: .milliseconds(360))
            justSucceeded = false
            createdPass = pass
        } catch {
            FoodLoopHaptics.errorBuzz()
            errorMessage = FirebaseBootstrap.mapError(error).localizedDescription
        }
    }
}
