import SwiftUI

/// Universal adaptive root router (Spec Sections 7 & 8.4):
/// - Shows Welcome onboarding on first launch.
/// - Routes Seeker / Guest to 4-tab iPhone/iPad Seeker UI.
/// - Routes Approved Providers to iPhone Merchant TabView (compact) OR iPad FoodLoop Hub NavigationSplitView (regular).
/// - Routes Admins to Restricted Admin Moderation Console.
public struct AppRouter: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Bindable var session: AppSessionViewModel
    @State private var providerWorkspaceVM: ProviderWorkspaceViewModel
    @State private var deepLinkPickupPass: PickupPass?
    @State private var deepLinkFallbackReservation: Reservation?
    @State private var selectedSeekerTab: Int = {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("--start-seeker-profile") || args.contains("--start-verified-profile") {
            return 3
        } else if args.contains("--start-seeker-impact") || args.contains("--preview-impact-3d") {
            return 2
        } else if args.contains("--start-seeker-reservations") {
            return 1
        }
        return 0
        #else
        return 0
        #endif
    }()
    @State private var selectedMerchantTab: Int = {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        let openImpact = args.contains("--preview-impact-3d")
            || args.contains("--preview-impact-3d-fullscreen")
            || args.contains("--preview-impact-share-card")
        if openImpact {
            return 2
        } else if args.contains("--preview-merchant-settings") {
            return 3
        } else if args.contains("--preview-merchant-queue") {
            return 1
        }
        return 0
        #else
        return 0
        #endif
    }()

    public init(session: AppSessionViewModel) {
        self.session = session
        _providerWorkspaceVM = State(initialValue: ProviderWorkspaceViewModel(dependencies: session.dependencies))
    }

    public var body: some View {
        ZStack {
            Group {
                if session.isBootstrapping {
                    VStack(spacing: 14) {
                        FoodLoopBrandMark(size: 64)
                        ProgressView(FL.t("กำลังเตรียม FoodLoop...", "Preparing FoodLoop..."))
                            .tint(FoodLoopColors.forest)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(FoodLoopColors.canvas)
                } else {
                    #if DEBUG
                    if ProcessInfo.processInfo.arguments.contains("--preview-welcome")
                        && !session.hasPassedWelcome && !session.isSignedIn
                    {
                        WelcomeView(session: session)
                    } else {
                        roleGatedWorkspace
                    }
                    #else
                    roleGatedWorkspace
                    #endif
                }
            }

            // Smooth iPhone Recipient Login Motorcycle Animation Overlay
            if session.showRecipientRiderTransition && horizontalSizeClass != .regular {
                RecipientRiderTransitionOverlay(
                    recipientDisplayName: session.currentUser?.displayName
                ) {
                    session.showRecipientRiderTransition = false
                }
                .ignoresSafeArea()
                .zIndex(50)
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: session.showRecipientRiderTransition)
        .task {
            FoodLoopPushNotificationService.shared.onDeepLinkTarget = { target in
                session.handlePushDeepLink(target)
            }
            await session.bootstrap()
        }
        .task(id: "\(session.isBootstrapping):\(session.pendingDeepLinkReservationId ?? "")") {
            await resolvePendingDeepLinkIfNeeded()
        }
        .sheet(item: $deepLinkPickupPass) { pass in
            NavigationStack {
                PickupPassView(pass: pass, session: session)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button(FL.t("ปิด", "Close")) {
                                deepLinkPickupPass = nil
                            }
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(FoodLoopColors.forest)
                        }
                    }
            }
        }
        .sheet(item: $deepLinkFallbackReservation) { res in
            NavigationStack {
                PickupPassView(reservation: res, rawPickupToken: nil, session: session)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button(FL.t("ปิด", "Close")) {
                                deepLinkFallbackReservation = nil
                            }
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(FoodLoopColors.forest)
                        }
                    }
            }
        }
    }

    private func resolvePendingDeepLinkIfNeeded() async {
        guard !session.isBootstrapping,
              let targetId = session.pendingDeepLinkReservationId
        else { return }
        session.pendingDeepLinkReservationId = nil

        var resolvedReservation: Reservation?
        var freshPassFromPreview: PickupPass?
        if let uid = session.currentUser?.id {
            do {
                let now = Date()
                for try await list in session.dependencies.reservationRepository.observeMyReservations(seekerUid: uid) {
                    if let exact = list.first(where: { $0.id == targetId && $0.status == .confirmed && $0.pickupEndAt > now }) {
                        resolvedReservation = exact
                    } else if let anyFutureConfirmed = list.first(where: { $0.status == .confirmed && $0.pickupEndAt > now }) {
                        resolvedReservation = anyFutureConfirmed
                    } else if let anyConfirmed = list.first(where: { $0.status == .confirmed }) {
                        resolvedReservation = anyConfirmed
                    } else {
                        resolvedReservation = list.first(where: { $0.id == targetId })
                    }
                    break
                }
            } catch {
                // Fall back to offline cache below
            }

            #if DEBUG
            let isPreviewMode = ProcessInfo.processInfo.arguments.contains("--preview-pickup-pass-live")
                || ProcessInfo.processInfo.arguments.contains("--preview-dynamic-island-studio")
                || ProcessInfo.processInfo.arguments.contains("--launch-real-live-activity")
            let now = Date()
            let hasLiveFutureWindow = resolvedReservation.map {
                $0.status == .confirmed && $0.pickupEndAt > now.addingTimeInterval(10 * 60)
            } ?? false
            if isPreviewMode && !hasLiveFutureWindow {
                var filter = ListingFilter()
                filter.priceMode = .free
                if let firstBatch = try? await session.dependencies.listingRepository.observeListings(filter: filter).first(where: { !$0.isEmpty }),
                   let listing = firstBatch.first(where: { $0.availableQuantity > 0 && $0.pickupEndAt > now.addingTimeInterval(10 * 60) })
                {
                    if let pass = try? await session.dependencies.reserveFoodUseCase.execute(
                        listing: listing,
                        quantity: 1,
                        requestId: "preview-live-\(UUID().uuidString)"
                    ) {
                        OfflinePickupPassCache.shared.save(pass: pass, coordinate: listing.coordinate)
                        freshPassFromPreview = pass
                        resolvedReservation = pass.reservation
                    }
                }
                if freshPassFromPreview == nil && ProcessInfo.processInfo.arguments.contains("--preview-pickup-pass-live") {
                    let previewReservation = Reservation(
                        id: "preview-live-pass",
                        referenceCode: "#FL20261208-889A",
                        listingId: "preview-listing-shortcake",
                        listingTitle: "Japanese Strawberry Shortcake",
                        providerId: "preview-provider-butterbake",
                        providerOwnerUid: "preview-owner",
                        providerName: "Samyan ButterBake",
                        pickupAddress: "1F Samyan Mitrtown, Rama IV Rd, Pathum Wan, Bangkok",
                        pickupInstructions: "Show QR code at the FoodLoop pickup counter (left side)",
                        seekerUid: uid,
                        quantity: 1,
                        status: .confirmed,
                        priceMode: .discounted,
                        amountDueSatang: 6500,
                        pickupStartAt: now.addingTimeInterval(-10 * 60),
                        pickupEndAt: now.addingTimeInterval(42 * 60),
                        requestId: "preview-live-request",
                        cancellationReason: nil,
                        stockReturned: false,
                        createdAt: now.addingTimeInterval(-12 * 60),
                        pickedUpAt: nil
                    )
                    let previewPass = PickupPass(
                        reservation: previewReservation,
                        rawPickupToken: "fl_live_preview_token_bkk_samyan_butterbake_2026_889a",
                        isIdempotentReplay: false
                    )
                    freshPassFromPreview = previewPass
                    resolvedReservation = previewReservation
                }
            }
            #endif
        }

        let cached = OfflinePickupPassCache.shared.cachedPass(forReservationId: targetId)
            ?? OfflinePickupPassCache.shared.activePasses().first

        if let reservation = resolvedReservation {
            let repoToken = await session.dependencies.reservationRepository.cachedPickupToken(for: reservation.id)
            let token = freshPassFromPreview?.rawPickupToken ?? repoToken ?? cached?.rawPickupToken
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--launch-real-live-activity") {
                FoodPreparationSimulationStore.shared.setStage(.readyAtCounter, for: reservation.id)
                _ = await PickupLiveActivityManager.shared.startOrUpdate(
                    for: reservation,
                    stage: .readyAtCounter,
                    etaMinutes: 6
                )
            }
            #endif
            if let token, !token.isEmpty {
                deepLinkPickupPass = PickupPass(reservation: reservation, rawPickupToken: token, isIdempotentReplay: false)
            } else {
                deepLinkFallbackReservation = reservation
            }
        } else if let cached {
            let offlineRes = cached.asReservation(seekerUid: session.currentUser?.id ?? "offline_cached")
            deepLinkPickupPass = PickupPass(reservation: offlineRes, rawPickupToken: cached.rawPickupToken, isIdempotentReplay: false)
        }
    }

    @ViewBuilder
    private var roleGatedWorkspace: some View {
        if session.activeWorkspace == .admin && session.canAccessAdminConsole {
            AdminModerationView(session: session)
        } else if session.activeWorkspace == .provider && session.canAccessProviderWorkspace {
            providerAdaptiveShell
                .task(id: "\(session.currentUser?.id ?? ""):\(session.myProvider?.id ?? "")") {
                    if let uid = session.currentUser?.id, let provId = session.myProvider?.id {
                        await providerWorkspaceVM.observeWorkspace(ownerUid: uid, providerId: provId)
                    }
                }
        } else {
            seekerTabShell
        }
    }

    // MARK: - 01 · Seeker Shell (Focused 80/20 4-Tab Bar: Rescue · Pickups · Impact · Profile)

    private var startDiscoverInMapMode: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("--preview-map-mode")
        #else
        return false
        #endif
    }

    private var seekerTabShell: some View {
        TabView(selection: $selectedSeekerTab) {
            DiscoverView(
                session: session,
                startInMapMode: startDiscoverInMapMode,
                onOpenImpactTab: {
                    withAnimation(FoodLoopSpring.snappy) {
                        selectedSeekerTab = 2
                    }
                }
            )
            .tabItem {
                Label("Rescue", systemImage: "leaf.fill")
            }
            .tag(0)

            MyReservationsView(session: session)
                .tabItem {
                    Label("Pickups", systemImage: "qrcode")
                }
                .tag(1)

            NavigationStack {
                ImpactDashboardView(
                    session: session,
                    scope: .city(cityId: session.selectedCityId)
                )
            }
            .tabItem {
                Label("Impact", systemImage: "chart.bar.xaxis")
            }
            .tag(2)

            SeekerProfileView(session: session)
                .tabItem {
                    Label("Profile", systemImage: "person.crop.circle")
                }
                .tag(3)
        }
        .tint(FoodLoopColors.forest)
    }

    // MARK: - 02 · iPhone Merchant vs 03 · iPad FoodLoop Hub (PDF Pages 3 & 4)

    @ViewBuilder
    private var providerAdaptiveShell: some View {
        if horizontalSizeClass == .regular {
            // iPad FoodLoop Hub — Multi-column NavigationSplitView (PDF Page 4)
            FoodLoopHubIPadView(session: session, workspaceVM: providerWorkspaceVM)
        } else {
            // iPhone Merchant — 4-tab role-based shell (PDF Page 3)
            TabView(selection: $selectedMerchantTab) {
                MerchantDashboardView(
                    session: session,
                    workspaceVM: providerWorkspaceVM,
                    onOpenQueueTab: {
                        withAnimation(FoodLoopSpring.snappy) {
                            selectedMerchantTab = 1
                        }
                    },
                    onOpenImpactTab: {
                        withAnimation(FoodLoopSpring.snappy) {
                            selectedMerchantTab = 2
                        }
                    }
                )
                .tabItem {
                    Label(FL.t("หน้าหลัก", "Home"), systemImage: "house.fill")
                }
                .tag(0)

                NavigationStack {
                    PickupScannerView(session: session, workspaceVM: providerWorkspaceVM)
                }
                .tabItem {
                    Label(FL.t("รายการ", "Queue & QR"), systemImage: "list.bullet.rectangle.portrait")
                }
                .badge(providerWorkspaceVM.pendingReservations.count)
                .tag(1)

                NavigationStack {
                    ImpactDashboardView(
                        session: session,
                        scope: .provider(providerId: session.myProvider?.id ?? "")
                    )
                }
                .tabItem {
                    Label(FL.t("ผลกระทบ", "Impact"), systemImage: "chart.bar.fill")
                }
                .tag(2)

                MerchantStoreSettingsView(session: session)
                    .tabItem {
                        Label(FL.t("ตั้งค่า", "Settings"), systemImage: "gearshape.fill")
                    }
                    .tag(3)
            }
            .tint(FoodLoopColors.forest)
        }
    }
}
