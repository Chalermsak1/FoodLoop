import SwiftUI
import TipKit

/// 02 · Merchant Dashboard & Store Settings — optimized Store Partner experience
/// adhering strictly to FoodLoop UX/UI Concept Pack v1.0 (Page 3) & Spec invariants.
public struct MerchantDashboardView: View {
    public enum ListingFilter: String, CaseIterable, Identifiable {
        case all = "ทั้งหมด"
        case active = "เปิดรับอยู่"
        case paused = "หยุดพัก"
        case soldOut = "หมดแล้ว"

        public var id: String { rawValue }

        @MainActor
        var localizedTitle: String {
            switch self {
            case .all: return FL.t("ทั้งหมด", "All")
            case .active: return FL.t("เปิดรับอยู่", "Live")
            case .paused: return FL.t("หยุดพัก", "Paused")
            case .soldOut: return FL.t("หมดแล้ว", "Sold Out")
            }
        }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var filterNamespace

    @Bindable var session: AppSessionViewModel
    @Bindable var workspaceVM: ProviderWorkspaceViewModel

    let onOpenQueueTab: (() -> Void)?
    let onOpenImpactTab: (() -> Void)?

    @State private var showListingEditor = false
    @State private var showScanner = false
    @State private var showPromptPaySettlement = false
    @State private var showLiveKDS = false
    @State private var showAutomationSheet = false
    @State private var automationStore = MerchantAutomationStore.shared
    @State private var quickPostMode: MerchantQuickPostSheet.Mode?
    @State private var prefilledTemplate: MerchantListingTemplate?
    @State private var paymentManager = PromptPayPaymentManager.shared
    @State private var editingListing: FoodListing?
    @State private var selectedFilter: ListingFilter = .all
    @State private var bokehDrift: Bool = false
    @State private var toastMessage: (icon: String, text: String, tint: Color)?

    public init(
        session: AppSessionViewModel,
        workspaceVM: ProviderWorkspaceViewModel,
        onOpenQueueTab: (() -> Void)? = nil,
        onOpenImpactTab: (() -> Void)? = nil
    ) {
        self.session = session
        self.workspaceVM = workspaceVM
        self.onOpenQueueTab = onOpenQueueTab
        self.onOpenImpactTab = onOpenImpactTab
    }

    private var filteredListings: [FoodListing] {
        switch selectedFilter {
        case .all:
            return workspaceVM.listings
        case .active:
            return workspaceVM.listings.filter { $0.derivedState() == .available }
        case .paused:
            return workspaceVM.listings.filter { $0.status == .paused }
        case .soldOut:
            return workspaceVM.listings.filter { $0.derivedState() == .soldOut || $0.derivedState() == .expired }
        }
    }

    private func filterCount(for filter: ListingFilter) -> Int {
        switch filter {
        case .all: return workspaceVM.listings.count
        case .active: return workspaceVM.listings.filter { $0.derivedState() == .available }.count
        case .paused: return workspaceVM.listings.filter { $0.status == .paused }.count
        case .soldOut: return workspaceVM.listings.filter { $0.derivedState() == .soldOut || $0.derivedState() == .expired }.count
        }
    }

    public var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        // Top Partner Brand Bar (`FoodLoop ร้านค้า` + live QR scan pill)
                        merchantTopBar

                        // Living Shift-Aware Kitchen Greeting & Live Verified Store Rating
                        if let provider = session.myProvider {
                            MerchantLivingShiftGreetingStrip(
                                providerId: provider.id,
                                activeListingsCount: workspaceVM.activeListings.count
                            )
                        }

                        if session.isOfflineRestricted {
                            OfflineBannerView()
                        }

                        // Distinctive Sunlit Emerald-to-Gold Store Partner Command Hero Card
                        storeCommandHeroCard

                        // Urgent Pending Pickup Spotlight Strip (hides once handover is finalized)
                        let activePendingPickups = workspaceVM.pendingReservations.filter {
                            FoodPreparationSimulationStore.shared.stage(for: $0) != .handedOver
                        }
                        if let nextPickup = activePendingPickups.first {
                            pendingPickupSpotlight(nextPickup, totalPending: activePendingPickups.count)
                                .transition(.move(edge: .top).combined(with: .opacity))
                        }

                        // Dual-Action Store Command Strip (`+ เพิ่มรายการอาหาร` + `สแกน QR`)
                        quickCommandDock

                        // Vibrant Studio Action Deck: Live KDS + 10s Repeat + Surprise Bag
                        MerchantStudioActionDeck(
                            pendingCount: workspaceVM.pendingReservations.count,
                            onOpenLiveKDS: { showLiveKDS = true },
                            onOpenRepeatMenu: { quickPostMode = .repeatYesterday },
                            onOpenSurpriseBag: { quickPostMode = .surpriseBag }
                        )

                        // Signature Shift Pulse: Animated Sell-Through Ring, Revenue Recovered & 7-Day Sparkline
                        if let provider = session.myProvider {
                            let paySummary = paymentManager.merchantSummary(
                                providerId: provider.id,
                                reservations: workspaceVM.pendingReservations + workspaceVM.completedReservations
                            )
                            MerchantShiftPulseCard(
                                listings: workspaceVM.listings,
                                impact: workspaceVM.impact,
                                settledSatang: paySummary.settledSatang,
                                pendingSatang: paySummary.escrowPendingSatang,
                                onOpenImpact: { onOpenImpactTab?() },
                                onOpenClosingFlash: { showAutomationSheet = true }
                            )
                        }

                        // Native TipKit Guided Highlight for 10-Second Quick-Post & Surprise Bag
                        TipView(MerchantQuickPostTip(language: FL.language))
                            .tipViewStyle(FoodLoopMinimalTipViewStyle())

                        // Scheduled Auto-Drops & Last-Hour Smart Auto-Markdown Card
                        if let provider = session.myProvider {
                            let activeSchedCount = automationStore.schedules(for: provider.id).filter(\.isEnabled).count
                            let mdConfig = automationStore.markdownConfig(for: provider.id)
                            Button {
                                FoodLoopHaptics.lightTap()
                                showAutomationSheet = true
                            } label: {
                                HStack(spacing: 12) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                                            .fill(FoodLoopColors.mint)
                                            .frame(width: 44, height: 44)
                                        Image(systemName: "calendar.badge.clock")
                                            .font(.subheadline.bold())
                                            .foregroundStyle(FoodLoopColors.forest)
                                    }
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 6) {
                                            Text(FL.t("ตั้งเวลาปล่อยและลดราคาอัตโนมัติ", "Auto-Drops & Markdown"))
                                                .flSingleLineCardTitle(size: 14.5, weight: .bold)
                                                .foregroundStyle(FoodLoopColors.inkPrimary)
                                            if mdConfig.isEnabled {
                                                Text("-\(mdConfig.targetDiscountPercent)%")
                                                    .font(.system(size: 9.5, weight: .heavy))
                                                    .foregroundStyle(.white)
                                                    .padding(.horizontal, 6.5)
                                                    .padding(.vertical, 2)
                                                    .background(FoodLoopColors.flashDealGradient)
                                                    .clipShape(Capsule())
                                            }
                                        }
                                        Text(
                                            FL.t(
                                                "\(activeSchedCount) รอบ · \(mdConfig.isEnabled ? "ลดอัตโนมัติก่อนปิด \(mdConfig.triggerMinutesBeforeClose) นาที" : "ปิดลดราคาอัตโนมัติ")",
                                                "\(activeSchedCount) schedule(s) · \(mdConfig.isEnabled ? "Auto -\(mdConfig.targetDiscountPercent)% (\(mdConfig.triggerMinutesBeforeClose)m)" : "Auto-markdown off")"
                                            )
                                        )
                                        .flSingleLineMeta(size: 12, weight: .medium)
                                        .foregroundStyle(FoodLoopColors.inkSecondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right.circle.fill")
                                        .font(.body)
                                        .foregroundStyle(FoodLoopColors.forest)
                                }
                                .padding(13)
                                .background(FoodLoopColors.surface)
                                .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 19, style: .continuous)
                                        .stroke(FoodLoopColors.forest.opacity(0.22), lineWidth: 1.1)
                                )
                                .shadow(color: FoodLoopColors.forestDeep.opacity(0.05), radius: 8, y: 3)
                            }
                            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.98, enableHaptic: false))
                        }

                        // Adaptive Royal PromptPay Treasury Card (0% Commission)
                        if let provider = session.myProvider {
                            let paySummary = paymentManager.merchantSummary(
                                providerId: provider.id,
                                reservations: workspaceVM.pendingReservations + workspaceVM.completedReservations
                            )
                            MerchantPromptPayTreasuryCard(
                                settledSatang: paySummary.settledSatang,
                                escrowPendingSatang: paySummary.escrowPendingSatang
                            ) {
                                showPromptPaySettlement = true
                            }
                        }

                        // Today's Listings Header + Live Status Filter Chips
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(FL.t("รายการอาหารวันนี้", "Today's Listings"))
                                    .flSingleLineHeading(size: 16.5, weight: .semibold)
                                    .foregroundStyle(FoodLoopColors.inkPrimary)
                                Spacer()
                                Text(FL.t("\(filteredListings.count) / \(workspaceVM.listings.count) รายการ", "\(filteredListings.count) / \(workspaceVM.listings.count)"))
                                    .flSingleLineMeta(size: 12.5, weight: .semibold)
                                    .foregroundStyle(FoodLoopColors.forest)
                                    .contentTransition(.numericText())
                            }

                            listingFilterStrip
                        }

                        if workspaceVM.isLoading {
                            ProgressView(FL.t("กำลังโหลดรายการของร้าน...", "Loading store listings..."))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 28)
                        } else if filteredListings.isEmpty {
                            FoodLoopStateView(
                                icon: selectedFilter == .all ? "tray" : "line.3.horizontal.decrease.circle",
                                title: selectedFilter == .all
                                    ? FL.t("ยังไม่มีรายการอาหารที่ลงประกาศ", "No Surplus Listings Yet")
                                    : FL.t("ไม่มีรายการในหมวด \"\(selectedFilter.localizedTitle)\"", "No \"\(selectedFilter.localizedTitle)\" Listings"),
                                message: selectedFilter == .all
                                    ? FL.t("กดปุ่ม + เพิ่มรายการอาหาร เพื่อเริ่มส่งต่ออาหารส่วนเกินวันนี้", "Tap + New Surplus Listing to share today's surplus food.")
                                    : FL.t("แตะดูทั้งหมดหรือเพิ่มรายการอาหารใหม่เพื่อเปิดรับในโซนของคุณ", "Tap View All or post a new surplus item for your district."),
                                actionTitle: selectedFilter == .all ? FL.t("เพิ่มรายการแรก", "Add First Listing") : FL.t("ดูทั้งหมด", "View All")
                            ) {
                                if selectedFilter == .all {
                                    showListingEditor = true
                                } else {
                                    withAnimation(FoodLoopSpring.snappy) {
                                        selectedFilter = .all
                                    }
                                }
                            }
                        } else {
                            LazyVStack(spacing: 12) {
                                ForEach(Array(filteredListings.enumerated()), id: \.element.id) { index, listing in
                                    MerchantListingRowCard(
                                        listing: listing,
                                        onTap: {
                                            FoodLoopHaptics.lightTap()
                                            editingListing = listing
                                        },
                                        onQuickAdjustQuantity: { delta in
                                            let reservedCount = listing.totalQuantity - listing.availableQuantity
                                            let nextTotal = min(
                                                PilotPolicy.maxUnitsPerListing,
                                                max(max(1, reservedCount), listing.totalQuantity + delta)
                                            )
                                            guard nextTotal != listing.totalQuantity else {
                                                FoodLoopHaptics.warningBuzz()
                                                return
                                            }
                                            FoodLoopHaptics.selectionTick()
                                            Task {
                                                await workspaceVM.updateListingQuantity(listing, newTotal: nextTotal)
                                                let nextAvailable = max(0, nextTotal - reservedCount)
                                                showToast(
                                                    icon: delta > 0 ? "plus.circle.fill" : "minus.circle.fill",
                                                    text: FL.t(
                                                        "ปรับ \"\(listing.title)\" เหลือ \(nextAvailable) ชุดแล้ว",
                                                        "Updated \"\(FL.listingTitle(listing.title))\" to \(nextAvailable) left"
                                                    ),
                                                    tint: FoodLoopColors.forest
                                                )
                                            }
                                        },
                                        onQuickTogglePause: {
                                            let willPause = listing.status != .paused
                                            FoodLoopHaptics.mediumTap()
                                            Task {
                                                await workspaceVM.togglePauseListing(listing)
                                                showToast(
                                                    icon: willPause ? "pause.circle.fill" : "play.circle.fill",
                                                    text: willPause
                                                        ? FL.t("หยุดพักรายการชั่วคราวแล้ว", "Listing paused")
                                                        : FL.t("เปิดรับรายการอีกครั้งแล้ว", "Listing resumed"),
                                                    tint: willPause ? FoodLoopColors.accentDeep : FoodLoopColors.leaf
                                                )
                                            }
                                        }
                                    )
                                    .staggeredEntrance(index: index)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    .padding(.bottom, 90)
                }
                .background(FoodLoopColors.canvas)
                .refreshable {
                    guard let ownerUid = session.currentUser?.id,
                          let providerId = session.myProvider?.id
                    else { return }
                    FoodLoopHaptics.lightTap()
                    await workspaceVM.refreshWorkspace(ownerUid: ownerUid, providerId: providerId)
                }

                // Floating live feedback toast
                if let toast = toastMessage {
                    HStack(spacing: 8) {
                        Image(systemName: toast.icon)
                            .foregroundStyle(.white)
                        Text(toast.text)
                            .font(.caption.bold())
                            .foregroundStyle(.white)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(toast.tint)
                    .clipShape(Capsule())
                    .shadow(color: toast.tint.opacity(0.32), radius: 12, y: 6)
                    .padding(.bottom, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .navigationBarHidden(true)
            .onAppear {
                #if DEBUG
                let args = ProcessInfo.processInfo.arguments
                if args.contains("--preview-merchant-kds") && !showLiveKDS {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        showLiveKDS = true
                    }
                } else if args.contains("--preview-merchant-scanner") && !showScanner {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        showScanner = true
                    }
                } else if args.contains("--preview-merchant-quickpost") && quickPostMode == nil {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        quickPostMode = args.contains("--preview-merchant-surprise") ? .surpriseBag : .repeatYesterday
                    }
                } else if args.contains("--preview-merchant-automation") && !showAutomationSheet {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        showAutomationSheet = true
                    }
                } else if args.contains("--preview-vision-editor") && !showListingEditor {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        showListingEditor = true
                    }
                } else if args.contains("--preview-merchant-manage") && editingListing == nil {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                        editingListing = workspaceVM.listings.first(where: { $0.priceMode == .discounted }) ?? workspaceVM.listings.first
                    }
                }
                #endif
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 5.5).repeatForever(autoreverses: true)) {
                    bokehDrift = true
                }
            }
            .sheet(isPresented: $showLiveKDS) {
                NavigationStack {
                    MerchantLiveKDSBoardView(
                        session: session,
                        workspaceVM: workspaceVM,
                        onOpenScanner: {
                            showLiveKDS = false
                            Task {
                                try? await Task.sleep(for: .milliseconds(300))
                                showScanner = true
                            }
                        }
                    )
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(FL.t("ปิด", "Close")) { showLiveKDS = false }
                        }
                    }
                }
            }
            .sheet(item: $quickPostMode) { mode in
                if let provider = session.myProvider {
                    MerchantQuickPostSheet(
                        session: session,
                        workspaceVM: workspaceVM,
                        provider: provider,
                        initialMode: mode,
                        onPublished: { published in
                            showToast(
                                icon: "checkmark.circle.fill",
                                text: FL.t(
                                    "ลง \"\(published.title)\" (\(published.totalQuantity) ชุด) แล้ว",
                                    "Published \"\(FL.listingTitle(published.title))\" (\(published.totalQuantity) \(published.totalQuantity == 1 ? "set" : "sets"))"
                                ),
                                tint: FoodLoopColors.forest
                            )
                        },
                        onCustomizeTemplate: { template in
                            Task {
                                try? await Task.sleep(for: .milliseconds(300))
                                prefilledTemplate = template
                            }
                        }
                    )
                }
            }
            .sheet(item: $prefilledTemplate) { template in
                if let provider = session.myProvider {
                    ListingEditorView(
                        session: session,
                        provider: provider,
                        initialTemplate: template
                    )
                }
            }
            .sheet(isPresented: $showPromptPaySettlement) {
                if let provider = session.myProvider {
                    MerchantPromptPaySettlementSheet(
                        provider: provider,
                        reservations: workspaceVM.pendingReservations + workspaceVM.completedReservations
                    )
                }
            }
            .sheet(isPresented: $showListingEditor) {
                if let provider = session.myProvider {
                    ListingEditorView(session: session, provider: provider)
                }
            }
            .sheet(isPresented: $showScanner) {
                NavigationStack {
                    PickupScannerView(session: session, workspaceVM: workspaceVM)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button(FL.t("ปิด", "Close")) { showScanner = false }
                            }
                        }
                }
            }
            .sheet(item: $editingListing) { listing in
                ManageListingQuickSheet(listing: listing, workspaceVM: workspaceVM)
            }
            .sheet(isPresented: $showAutomationSheet) {
                if let provider = session.myProvider {
                    MerchantAutomationSheet(
                        provider: provider,
                        workspaceVM: workspaceVM,
                        onPublishedDrop: { published in
                            showToast(
                                icon: "checkmark.circle.fill",
                                text: FL.t(
                                    "ปล่อยรอบ \"\(published.title)\" (\(published.totalQuantity) ชุด) แล้ว",
                                    "Published scheduled drop \"\(FL.listingTitle(published.title))\""
                                ),
                                tint: FoodLoopColors.forest
                            )
                        }
                    )
                }
            }
        }
    }

    // MARK: - Top Brand Header

    private var merchantTopBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 7) {
                FoodLoopBrandMark(size: 32)
                Text("FoodLoop")
                    .font(.system(.headline, design: .rounded, weight: .heavy))
                    .foregroundStyle(FoodLoopColors.forest)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            // 1-Tap Switch back to Seeker (3-Minute Judge Flow)
            JudgeRoleQuickSwitchPill(session: session)

            // Compact Live TH | EN Toggle
            FoodLoopLanguageTogglePill(compact: true)

            Button {
                FoodLoopHaptics.mediumTap()
                showScanner = true
            } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "qrcode.viewfinder")
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(FoodLoopColors.forest)
                        .clipShape(Circle())
                        .shadow(color: FoodLoopColors.forest.opacity(0.22), radius: 6, y: 3)

                    if !workspaceVM.pendingReservations.isEmpty {
                        Text("\(workspaceVM.pendingReservations.count)")
                            .flScaledFont(size: 9.5, weight: .heavy, monospacedDigit: true)
                            .foregroundStyle(FoodLoopColors.forest)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Color(hex: 0xFFE38E))
                            .clipShape(Capsule())
                            .offset(x: 5, y: -4)
                    }
                }
            }
            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
            .accessibilityLabel(FL.t("เปิดกล้องสแกน QR รับมอบอาหาร", "Open counter QR pickup scanner"))
        }
    }

    // MARK: - Distinctive Sunlit Botanical Store Command Hero Card

    private var storeCommandHeroCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let provider = session.myProvider {
                HStack(alignment: .top, spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(Color.white.opacity(0.16))
                            .frame(width: 52, height: 52)
                            .overlay(Circle().stroke(Color(hex: 0xFFE57A).opacity(0.48), lineWidth: 1.3))
                        Image(systemName: "storefront.fill")
                            .font(.title3)
                            .foregroundStyle(.white)
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            HStack(spacing: 5) {
                                PulsingLiveDot(color: Color(hex: 0x7CFF9E), size: 6)
                                    .frame(width: 11)
                                Text(FL.t("เปิดรับอยู่", "OPEN LIVE"))
                                    .flScaledFont(size: 9.5, weight: .heavy)
                                    .lineLimit(1)
                            }
                            .foregroundStyle(Color(hex: 0xD8FDE4))
                            .padding(.horizontal, 8.5)
                            .padding(.vertical, 3.5)
                            .background(Color.white.opacity(0.14))
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(Color.white.opacity(0.22), lineWidth: 0.8))

                            HStack(spacing: 3.5) {
                                Image(systemName: "crown.fill")
                                    .font(.system(size: 8.5, weight: .bold))
                                Text(FL.t("Zero-Waste Partner", "Zero-Waste Star"))
                                    .flScaledFont(size: 9.5, weight: .heavy)
                                    .lineLimit(1)
                            }
                            .foregroundStyle(FoodLoopColors.forestDeep)
                            .padding(.horizontal, 8.5)
                            .padding(.vertical, 3.5)
                            .background(Color(hex: 0xFFE57A))
                            .clipShape(Capsule())

                            Spacer(minLength: 0)
                        }

                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Text(FL.providerName(provider.name))
                                .font(.system(.headline, design: .rounded, weight: .heavy))
                                .foregroundStyle(.white)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                            Image(systemName: "checkmark.seal.fill")
                                .font(.caption)
                                .foregroundStyle(Color(hex: 0x7CFF9E))
                        }

                        HStack(spacing: 8) {
                            Label(
                                FL.zoneShortName(PilotCity.bangkok.zones.first(where: { $0.id == PilotCity.canonicalZoneId(provider.zoneId) })),
                                systemImage: "mappin.circle.fill"
                            )
                            if !provider.openingHours.isEmpty {
                                Text("·")
                                Text(FL.isEnglish ? provider.openingHours.replacingOccurrences(of: " น.", with: "") : provider.openingHours)
                            }
                        }
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(Color.white.opacity(0.86))
                        .lineLimit(1)
                    }
                }
            }

            // 3 Interactive Glassmorphic KPI Tiles
            HStack(spacing: 9) {
                heroKPITile(
                    icon: "fork.knife",
                    iconColor: Color(hex: 0x7CFF9E),
                    value: "\(workspaceVM.activeListings.count)",
                    label: FL.t("เปิดรับอยู่", "Live Items"),
                    highlightAmber: false
                ) {
                    FoodLoopHaptics.selectionTick()
                    withAnimation(FoodLoopSpring.snappy) {
                        selectedFilter = selectedFilter == .active ? .all : .active
                    }
                }

                heroKPITile(
                    icon: "calendar.badge.clock",
                    iconColor: Color(hex: 0xFFD97D),
                    value: "\(workspaceVM.pendingReservations.count)",
                    label: FL.t("รอรับวันนี้", "Pending"),
                    highlightAmber: !workspaceVM.pendingReservations.isEmpty
                ) {
                    FoodLoopHaptics.mediumTap()
                    if let onOpenQueueTab {
                        onOpenQueueTab()
                    } else {
                        showScanner = true
                    }
                }

                heroKPITile(
                    icon: "checkmark.seal.fill",
                    iconColor: Color(hex: 0xA8F5C2),
                    value: "\(workspaceVM.impact.totalUnits)",
                    label: FL.t("ส่งมอบสำเร็จ", "Rescued"),
                    highlightAmber: false
                ) {
                    FoodLoopHaptics.lightTap()
                    onOpenImpactTab?()
                }
            }

            // Frosted Botanical Impact Ribbon inside Store Hero
            HStack(spacing: 8) {
                Image(systemName: "leaf.fill")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Color(hex: 0x7CFF9E))
                Text(
                    FL.t(
                        "ร้านของคุณช่วยลดคาร์บอนแล้วประมาณ \(FoodLoopImpactMath.shortCO2eBadge(forMeals: workspaceVM.impact.totalUnits))",
                        "Your store avoided est. \(FoodLoopImpactMath.shortCO2eBadge(forMeals: workspaceVM.impact.totalUnits))"
                    )
                )
                .flSingleLineMeta(size: 11, weight: .bold, minScale: 0.78)
                .foregroundStyle(Color(hex: 0xE6FDEC))
                Spacer(minLength: 2)
                Image(systemName: "sparkles")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Color(hex: 0xFFE57A))
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(Color.white.opacity(0.11))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            FoodLoopColors.emeraldSignatureGradient
                .overlay(alignment: .topTrailing) {
                    Circle()
                        .fill(FoodLoopColors.marigold.opacity(0.32))
                        .frame(width: 210, height: 210)
                        .blur(radius: 38)
                        .offset(x: bokehDrift ? 58 : 38, y: bokehDrift ? -62 : -40)
                }
                .overlay(alignment: .bottomLeading) {
                    Circle()
                        .fill(Color(hex: 0x7CFF9E).opacity(0.20))
                        .frame(width: 180, height: 180)
                        .blur(radius: 34)
                        .offset(x: bokehDrift ? -55 : -78, y: bokehDrift ? 54 : 34)
                }
                .clipped()
        )
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [Color(hex: 0xFFE57A).opacity(0.45), Color.white.opacity(0.12), Color.white.opacity(0.28)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.2
                )
        )
        .shadow(color: FoodLoopColors.forestDeep.opacity(0.24), radius: 18, y: 9)
    }

    private func heroKPITile(
        icon: String,
        iconColor: Color,
        value: String,
        label: String,
        highlightAmber: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                HStack(spacing: 5) {
                    Image(systemName: icon)
                        .font(.caption.bold())
                        .foregroundStyle(iconColor)
                    if highlightAmber {
                        PulsingLiveDot(color: Color(hex: 0xFFD97D), size: 6)
                            .frame(width: 9)
                    }
                }

                Text(value)
                    .font(.system(.title2, design: .rounded, weight: .heavy).monospacedDigit())
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())

                Text(label)
                    .flScaledFont(size: 10.5, weight: .semibold)
                    .foregroundStyle(Color.white.opacity(0.86))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .padding(.horizontal, 6)
            .background(
                highlightAmber
                    ? FoodLoopColors.accent.opacity(0.22)
                    : Color.white.opacity(0.12)
            )
            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .stroke(
                        highlightAmber ? Color(hex: 0xFFD97D).opacity(0.55) : Color.white.opacity(0.18),
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label): \(value)")
        .accessibilityHint(FL.t("แตะสองครั้งเพื่อดูรายละเอียด", "Double tap to inspect"))
    }

    // MARK: - Live Pending Pickup Spotlight Strip

    private func pendingPickupSpotlight(_ res: Reservation, totalPending: Int) -> some View {
        Button {
            FoodLoopHaptics.mediumTap()
            if let onOpenQueueTab {
                onOpenQueueTab()
            } else {
                showScanner = true
            }
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(FoodLoopColors.accent.opacity(0.2))
                        .frame(width: 44, height: 44)
                    Image(systemName: "bell.badge.fill")
                        .font(.title3)
                        .foregroundStyle(FoodLoopColors.accentDeep)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(FL.t("รอรับ \(totalPending) คิว", "\(totalPending) Pending"))
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(FoodLoopColors.accentDeep)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                        Text(res.referenceCode)
                            .flScaledFont(size: 10.5, weight: .bold, design: .monospaced)
                            .foregroundStyle(FoodLoopColors.forest)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(FoodLoopColors.mint)
                            .clipShape(Capsule())
                    }

                    Text(FL.t(
                        "\(res.listingTitle) · \(res.quantity) ชุด · รับถึง \(BangkokDateFormatter.timeString(res.pickupEndAt)) น.",
                        "\(FL.listingTitle(res.listingTitle)) · \(res.quantity) \(res.quantity == 1 ? "set" : "sets") · Until \(FL.timeString(res.pickupEndAt))"
                    ))
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                HStack(spacing: 4) {
                    Text(FL.t("ยืนยัน", "Verify"))
                    Image(systemName: "chevron.right")
                        .flScaledFont(size: 10, weight: .bold)
                }
                .font(.caption2.weight(.heavy))
                .foregroundStyle(.white)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(FoodLoopColors.forest)
                .clipShape(Capsule())
            }
            .padding(12)
            .background(
                LinearGradient(
                    colors: [FoodLoopColors.cream, FoodLoopColors.surface],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(FoodLoopColors.accent.opacity(0.55), lineWidth: 1.2)
            )
            .shadow(color: FoodLoopColors.accent.opacity(0.14), radius: 10, y: 4)
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
    }

    // MARK: - Dual-Action Command Dock

    private var quickCommandDock: some View {
        HStack(spacing: 10) {
            Button {
                FoodLoopHaptics.mediumTap()
                showListingEditor = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "plus.circle.fill")
                        .font(.body.bold())
                        .foregroundStyle(Color(hex: 0xFFE57A))
                    Text(FL.t("เพิ่มรายการอาหาร", "New Surplus Listing"))
                        .font(.subheadline.weight(.heavy))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(FoodLoopColors.emeraldSignatureGradient)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .shimmerSweep()
                .shadow(color: FoodLoopColors.forestDeep.opacity(0.26), radius: 10, y: 5)
            }
            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))

            Button {
                FoodLoopHaptics.lightTap()
                showScanner = true
            } label: {
                VStack(spacing: 2) {
                    Image(systemName: "qrcode.viewfinder")
                        .font(.subheadline.bold())
                    Text(FL.t("รับมอบ", "Scan QR"))
                        .font(.caption2.bold())
                }
                .foregroundStyle(FoodLoopColors.forest)
                .frame(width: 78, height: 52)
                .background(FoodLoopColors.mint)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(FoodLoopColors.leaf.opacity(0.35), lineWidth: 1.2)
                )
            }
            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
        }
    }

    // MARK: - Listing Status Filter Chips

    private var listingFilterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(ListingFilter.allCases) { filter in
                    let isSelected = selectedFilter == filter
                    let count = filterCount(for: filter)
                    Button {
                        FoodLoopHaptics.selectionTick()
                        withAnimation(FoodLoopSpring.snappy) {
                            selectedFilter = filter
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text(filter.localizedTitle)
                                .font(.caption.weight(isSelected ? .bold : .semibold))
                            Text("\(count)")
                                .flScaledFont(size: 10, weight: .bold, monospacedDigit: true)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(isSelected ? Color.white.opacity(0.24) : FoodLoopColors.mint)
                                .foregroundStyle(isSelected ? .white : FoodLoopColors.forest)
                                .clipShape(Capsule())
                        }
                        .foregroundStyle(isSelected ? .white : FoodLoopColors.inkPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(FoodLoopColors.forestSolid)
                                    .matchedGeometryEffect(id: "merchantFilterPill", in: filterNamespace)
                            } else {
                                Capsule()
                                    .fill(FoodLoopColors.surface)
                                    .overlay(Capsule().stroke(FoodLoopColors.border, lineWidth: 1))
                            }
                        }
                    }
                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.95, enableHaptic: false))
                }
            }
            .padding(.vertical, 2)
        }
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
}

// MARK: - Live Inventory Listing Card

/// Upgraded Merchant listing card with animated stock progress bar and 1-tap kitchen quick controls.
public struct MerchantListingRowCard: View {
    let listing: FoodListing
    let onTap: () -> Void
    let onQuickAdjustQuantity: ((Int) -> Void)?
    let onQuickTogglePause: (() -> Void)?

    public init(
        listing: FoodListing,
        onTap: @escaping () -> Void,
        onQuickAdjustQuantity: ((Int) -> Void)? = nil,
        onQuickTogglePause: (() -> Void)? = nil
    ) {
        self.listing = listing
        self.onTap = onTap
        self.onQuickAdjustQuantity = onQuickAdjustQuantity
        self.onQuickTogglePause = onQuickTogglePause
    }

    private var stockFraction: CGFloat {
        guard listing.totalQuantity > 0 else { return 0 }
        return min(1, max(0, CGFloat(listing.availableQuantity) / CGFloat(listing.totalQuantity)))
    }

    private var stockBarColor: Color {
        if listing.status == .paused || listing.availableQuantity == 0 {
            return FoodLoopColors.mutedInk
        }
        if listing.availableQuantity <= 2 {
            return FoodLoopColors.coralFlash
        }
        return FoodLoopColors.leaf
    }

    private var reservedCount: Int {
        max(0, listing.totalQuantity - listing.availableQuantity)
    }

    private var pricePillText: String {
        if listing.priceMode == .free {
            return FL.t("แจกฟรี", "Free")
        }
        if let pct = listing.verifiedDiscountPercent {
            return FL.t("ลด \(pct)%", "-\(pct)%")
        }
        return FL.t("ราคาพิเศษ", "Deal")
    }

    public var body: some View {
        VStack(spacing: 0) {
            Button(action: onTap) {
                HStack(spacing: 12) {
                    ZStack(alignment: .topLeading) {
                        FoodListingImageView(
                            category: listing.category,
                            imagePath: listing.primaryImagePath,
                            height: 92
                        )
                        .frame(width: 98)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay {
                            if listing.status == .paused || listing.derivedState() == .soldOut {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(Color.black.opacity(0.42))
                                    .overlay(
                                        Text(listing.status == .paused ? FL.t("หยุดพัก", "Paused") : FL.t("หมดแล้ว", "Sold Out"))
                                            .font(.caption2.weight(.heavy))
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background(Color.black.opacity(0.55))
                                            .clipShape(Capsule())
                                    )
                            }
                        }

                        Text(pricePillText)
                            .flScaledFont(size: 10, weight: .heavy)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7.5)
                            .padding(.vertical, 3.5)
                            .background {
                                if listing.priceMode == .free {
                                    LinearGradient(colors: [FoodLoopColors.leaf, FoodLoopColors.forestSolid], startPoint: .leading, endPoint: .trailing)
                                } else {
                                    FoodLoopColors.flashDealGradient
                                }
                            }
                            .clipShape(Capsule())
                            .shadow(color: .black.opacity(0.22), radius: 4, y: 2)
                            .padding(6)
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        HStack(alignment: .top, spacing: 6) {
                            Text(FL.listingTitle(listing.title))
                                .font(.subheadline.bold())
                                .foregroundStyle(listing.status == .paused ? FoodLoopColors.inkSecondary : FoodLoopColors.inkPrimary)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            if listing.status == .paused {
                                FoodLoopBadge(.paused, compact: true)
                            } else if listing.derivedState() == .soldOut {
                                FoodLoopBadge(.soldOut, compact: true)
                            } else {
                                Image(systemName: "chevron.right")
                                    .font(.caption2.bold())
                                    .foregroundStyle(FoodLoopColors.mutedInk)
                                    .padding(.top, 3)
                            }
                        }

                        // Price + pickup deadline row
                        HStack(spacing: 8) {
                            if listing.priceMode == .free {
                                Text(FL.t("ฟรี · ไม่มีค่าอาหาร", "Free · No Charge"))
                                    .font(.caption.bold())
                                    .foregroundStyle(FoodLoopColors.leaf)
                            } else {
                                HStack(spacing: 4) {
                                    Text(THBFormatter.format(satang: listing.offerPriceSatang))
                                        .font(.caption.weight(.heavy))
                                        .foregroundStyle(FoodLoopColors.accentDeep)
                                    if let orig = listing.originalPriceSatang, orig > listing.offerPriceSatang {
                                        Text(THBFormatter.format(satang: orig))
                                            .font(.caption2)
                                            .strikethrough()
                                            .foregroundStyle(FoodLoopColors.mutedInk)
                                    }
                                }
                            }

                            Spacer(minLength: 4)

                            Label(FL.t("ถึง \(BangkokDateFormatter.timeString(listing.pickupEndAt)) น.", "Until \(FL.timeString(listing.pickupEndAt))"), systemImage: "clock.fill")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(FoodLoopColors.inkSecondary)
                        }

                        // Visual Stock Gauge Bar
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(FL.t(
                                    "คงเหลือ \(listing.availableQuantity) / \(listing.totalQuantity) ชุด",
                                    "\(listing.availableQuantity) / \(listing.totalQuantity) left"
                                ))
                                    .font(.caption2.bold().monospacedDigit())
                                    .foregroundStyle(stockBarColor == FoodLoopColors.mutedInk ? FoodLoopColors.inkSecondary : FoodLoopColors.forest)
                                    .contentTransition(.numericText())
                                Spacer()
                                if reservedCount > 0 {
                                    Text(FL.t("จองแล้ว \(reservedCount)", "\(reservedCount) reserved"))
                                        .flScaledFont(size: 10, weight: .bold)
                                        .foregroundStyle(FoodLoopColors.accentDeep)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(FoodLoopColors.cream)
                                        .clipShape(Capsule())
                                }
                            }

                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(FoodLoopColors.border.opacity(0.55))
                                    Capsule()
                                        .fill(stockBarColor)
                                        .frame(width: max(6, geo.size.width * stockFraction))
                                        .animation(FoodLoopSpring.snappy, value: stockFraction)
                                }
                            }
                            .frame(height: 6)
                        }
                    }
                }
                .padding(12)
            }
            .buttonStyle(.plain)

            // One-tap Kitchen Quick Controls Footer
            if onQuickAdjustQuantity != nil || onQuickTogglePause != nil {
                Divider()
                    .padding(.horizontal, 12)

                HStack(spacing: 8) {
                    if let onQuickAdjustQuantity {
                        HStack(spacing: 2) {
                            Button {
                                onQuickAdjustQuantity(-1)
                            } label: {
                                Image(systemName: "minus")
                                    .font(.caption2.bold())
                                    .frame(width: 28, height: 28)
                                    .foregroundStyle(listing.availableQuantity > 0 ? FoodLoopColors.forest : FoodLoopColors.mutedInk)
                            }
                            .disabled(listing.availableQuantity <= 0 || listing.totalQuantity <= max(1, reservedCount))

                            Text("\(listing.availableQuantity)")
                                .font(.caption.weight(.heavy).monospacedDigit())
                                .foregroundStyle(FoodLoopColors.forest)
                                .contentTransition(.numericText())
                                .lineLimit(1)
                                .frame(minWidth: 26)

                            Button {
                                onQuickAdjustQuantity(1)
                            } label: {
                                Image(systemName: "plus")
                                    .font(.caption2.bold())
                                    .frame(width: 28, height: 28)
                                    .foregroundStyle(listing.totalQuantity < PilotPolicy.maxUnitsPerListing ? FoodLoopColors.forest : FoodLoopColors.mutedInk)
                            }
                            .disabled(listing.totalQuantity >= PilotPolicy.maxUnitsPerListing)
                        }
                        .padding(.horizontal, 4)
                        .background(FoodLoopColors.canvas)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(FoodLoopColors.border, lineWidth: 1))
                    }

                    Spacer()

                    if let onQuickTogglePause {
                        Button(action: onQuickTogglePause) {
                            HStack(spacing: 4) {
                                Image(systemName: listing.status == .paused ? "play.fill" : "pause.fill")
                                    .flScaledFont(size: 9, weight: .bold)
                                Text(listing.status == .paused ? FL.t("เปิดรับอีกครั้ง", "Resume") : FL.t("พักชั่วคราว", "Pause"))
                                    .font(.caption2.bold())
                            }
                            .foregroundStyle(listing.status == .paused ? .white : FoodLoopColors.accentDeep)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(listing.status == .paused ? FoodLoopColors.leaf : FoodLoopColors.cream)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
                    }

                    Button(action: onTap) {
                        Text(FL.t("จัดการ", "Manage"))
                            .font(.caption2.bold())
                            .foregroundStyle(FoodLoopColors.forest)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(FoodLoopColors.mint)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
            }
        }
        .foodLoopCard()
    }
}

// MARK: - Upgraded Manage Listing Quick Sheet

public struct ManageListingQuickSheet: View {
    @Environment(\.dismiss) private var dismiss
    let listing: FoodListing
    @Bindable var workspaceVM: ProviderWorkspaceViewModel

    @State private var adjustedTotal: Int
    @State private var adjustedOfferBaht: Int
    @State private var adjustedPickupEndAt: Date
    @State private var isUpdating = false

    public init(listing: FoodListing, workspaceVM: ProviderWorkspaceViewModel) {
        self.listing = listing
        self.workspaceVM = workspaceVM
        _adjustedTotal = State(initialValue: listing.totalQuantity)
        _adjustedOfferBaht = State(initialValue: max(0, listing.offerPriceSatang / 100))
        _adjustedPickupEndAt = State(initialValue: listing.pickupEndAt)
    }

    private var maxAllowedOfferBaht: Int {
        guard listing.priceMode == .discounted, let orig = listing.originalPriceSatang else { return 0 }
        return max(1, (orig / 100) - 1)
    }

    private var adjustedOfferSatang: Int {
        listing.priceMode == .free ? 0 : adjustedOfferBaht * 100
    }

    private var projectedDiscountPercent: Int? {
        guard listing.priceMode == .discounted,
              let orig = listing.originalPriceSatang, orig > 0,
              adjustedOfferSatang < orig
        else { return nil }
        return Int((Double(orig - adjustedOfferSatang) / Double(orig) * 100.0).rounded())
    }

    private var maxSafePickupEndAt: Date {
        listing.preparedAt.addingTimeInterval(Double(PilotPolicy.maxPickupHorizonHours) * 3600.0)
    }

    private var hasAnyModification: Bool {
        adjustedTotal != listing.totalQuantity
            || adjustedOfferSatang != listing.offerPriceSatang
            || abs(adjustedPickupEndAt.timeIntervalSince(listing.pickupEndAt)) >= 60
    }

    private var alreadyReservedCount: Int {
        max(0, listing.totalQuantity - listing.availableQuantity)
    }

    private var projectedAvailable: Int {
        max(0, adjustedTotal - alreadyReservedCount)
    }

    private var localizedAllergenDisplayText: String {
        if listing.allergenUnknown {
            return FL.t(
                "ไม่ทราบ / ไม่สามารถยืนยันสารก่อภูมิแพ้ได้ (โปรดสอบถามร้านก่อนบริโภค)",
                "Unknown / unverified allergens (ask store staff before consuming)"
            )
        }
        if listing.allergenDisclosure.isEmpty {
            return FL.t(
                "ไม่ได้ระบุข้อมูลสารก่อภูมิแพ้ — โปรดสอบถามร้านก่อนบริโภค",
                "Allergens not specified — ask store staff before consuming"
            )
        }
        let items = listing.allergenDisclosure.map(FL.allergen).joined(separator: ", ")
        return FL.t("มีส่วนผสมที่อาจก่อให้เกิดภูมิแพ้: \(items)", "May contain allergens: \(items)")
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Dish summary preview card
                    HStack(spacing: 12) {
                        FoodListingImageView(
                            category: listing.category,
                            imagePath: listing.primaryImagePath,
                            height: 78
                        )
                        .frame(width: 84)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                        VStack(alignment: .leading, spacing: 5) {
                            Text(FL.listingTitle(listing.title))
                                .font(.headline)
                                .foregroundStyle(FoodLoopColors.inkPrimary)
                                .lineLimit(2)

                            HStack(spacing: 6) {
                                FoodLoopBadge(
                                    listing.priceMode == .free
                                        ? .free
                                        : .discounted(percentOff: listing.verifiedDiscountPercent),
                                    compact: true
                                )
                                if listing.status == .paused {
                                    FoodLoopBadge(.paused, compact: true)
                                }
                            }

                            Label(
                                FL.t(
                                    "รับถึง \(BangkokDateFormatter.pickupUntilString(listing.pickupEndAt))",
                                    "Pickup until \(BangkokDateFormatter.pickupUntilString(listing.pickupEndAt))"
                                ),
                                systemImage: "clock"
                            )
                                .font(.caption2)
                                .foregroundStyle(FoodLoopColors.inkSecondary)
                        }
                        Spacer()
                    }
                    .padding(14)
                    .foodLoopCard()

                    // Live Stock Adjustment Card
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Text(FL.t("ปรับจำนวนอาหารทั้งหมด", "Adjust Total Portions"))
                                .font(.subheadline.bold())
                                .foregroundStyle(FoodLoopColors.inkPrimary)
                            Spacer()
                            Text(FL.t("จองแล้ว \(alreadyReservedCount) ชุด", "\(alreadyReservedCount) reserved"))
                                .font(.caption.bold())
                                .foregroundStyle(FoodLoopColors.accentDeep)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(FoodLoopColors.cream)
                                .clipShape(Capsule())
                        }

                        HStack(spacing: 16) {
                            Button {
                                if adjustedTotal > max(1, alreadyReservedCount) {
                                    FoodLoopHaptics.selectionTick()
                                    adjustedTotal -= 1
                                }
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .font(.title)
                                    .foregroundStyle(adjustedTotal > max(1, alreadyReservedCount) ? FoodLoopColors.forest : FoodLoopColors.border)
                            }

                            VStack(spacing: 2) {
                                Text(FL.t("\(adjustedTotal) ชุด", adjustedTotal == 1 ? "1 set" : "\(adjustedTotal) sets"))
                                    .font(.system(.title2, design: .rounded, weight: .heavy).monospacedDigit())
                                    .foregroundStyle(FoodLoopColors.inkPrimary)
                                    .contentTransition(.numericText())
                                Text(FL.t("เปิดจองได้อีก \(projectedAvailable) ชุด", "\(projectedAvailable) available to claim"))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(FoodLoopColors.leaf)
                            }
                            .frame(maxWidth: .infinity)

                            Button {
                                if adjustedTotal < PilotPolicy.maxUnitsPerListing {
                                    FoodLoopHaptics.selectionTick()
                                    adjustedTotal += 1
                                }
                            } label: {
                                Image(systemName: "plus.circle.fill")
                                    .font(.title)
                                    .foregroundStyle(adjustedTotal < PilotPolicy.maxUnitsPerListing ? FoodLoopColors.forest : FoodLoopColors.border)
                            }
                        }

                        // Quick Increment Presets
                        HStack(spacing: 8) {
                            ForEach([1, 3, 5], id: \.self) { delta in
                                Button {
                                    FoodLoopHaptics.selectionTick()
                                    adjustedTotal = min(PilotPolicy.maxUnitsPerListing, adjustedTotal + delta)
                                } label: {
                                    Text(FL.t("+\(delta) ชุด", "+\(delta)"))
                                        .font(.caption.bold())
                                        .foregroundStyle(FoodLoopColors.forest)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                        .background(FoodLoopColors.mint)
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
                            }
                        }
                    }
                    .padding(16)
                    .foodLoopCard()

                    // Real-Time Price Adjustment Card (for Discounted Listings)
                    if listing.priceMode == .discounted, let origSatang = listing.originalPriceSatang {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Label(FL.t("ปรับราคาขายแบบเรียลไทม์", "Live Price Adjustment"), systemImage: "tag.fill")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(FoodLoopColors.inkPrimary)
                                Spacer()
                                if let pct = projectedDiscountPercent {
                                    Text("-\(pct)%")
                                        .font(.caption.weight(.heavy))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 3.5)
                                        .background(FoodLoopColors.flashDealGradient)
                                        .clipShape(Capsule())
                                }
                            }

                            HStack(spacing: 16) {
                                Button {
                                    if adjustedOfferBaht > 5 {
                                        FoodLoopHaptics.selectionTick()
                                        adjustedOfferBaht = max(5, adjustedOfferBaht - 5)
                                    }
                                } label: {
                                    Image(systemName: "minus.circle.fill")
                                        .font(.title)
                                        .foregroundStyle(adjustedOfferBaht > 5 ? FoodLoopColors.coralFlash : FoodLoopColors.border)
                                }

                                VStack(spacing: 2) {
                                    Text(THBFormatter.format(satang: adjustedOfferSatang))
                                        .font(.system(.title2, design: .rounded, weight: .heavy).monospacedDigit())
                                        .foregroundStyle(FoodLoopColors.inkPrimary)
                                        .contentTransition(.numericText())
                                    Text(FL.t("จากราคาปกติ \(THBFormatter.format(satang: origSatang))", "Regular \(THBFormatter.format(satang: origSatang))"))
                                        .font(.caption2.weight(.medium))
                                        .foregroundStyle(FoodLoopColors.inkSecondary)
                                }
                                .frame(maxWidth: .infinity)

                                Button {
                                    if adjustedOfferBaht < maxAllowedOfferBaht {
                                        FoodLoopHaptics.selectionTick()
                                        adjustedOfferBaht = min(maxAllowedOfferBaht, adjustedOfferBaht + 5)
                                    }
                                } label: {
                                    Image(systemName: "plus.circle.fill")
                                        .font(.title)
                                        .foregroundStyle(adjustedOfferBaht < maxAllowedOfferBaht ? FoodLoopColors.forest : FoodLoopColors.border)
                                }
                            }

                            // 1-Tap Flash Markdown Presets off Regular Price
                            HStack(spacing: 7) {
                                ForEach([30, 40, 50, 60], id: \.self) { offPct in
                                    let targetBaht = max(5, min(maxAllowedOfferBaht, Int((Double(origSatang) / 100.0 * Double(100 - offPct) / 100.0).rounded())))
                                    let isActive = adjustedOfferBaht == targetBaht
                                    Button {
                                        FoodLoopHaptics.selectionTick()
                                        adjustedOfferBaht = targetBaht
                                    } label: {
                                        VStack(spacing: 1) {
                                            Text("-\(offPct)%")
                                                .font(.caption2.weight(.heavy))
                                            Text("฿\(targetBaht)")
                                                .font(.system(size: 10, weight: .bold).monospacedDigit())
                                        }
                                        .foregroundStyle(isActive ? .white : FoodLoopColors.accentDeep)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 7)
                                        .background(isActive ? FoodLoopColors.coralFlash : FoodLoopColors.cream)
                                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                                    }
                                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
                                }
                            }
                        }
                        .padding(16)
                        .foodLoopCard()
                    }

                    // Real-Time Pickup Cutoff Extension Card
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Label(FL.t("ปรับเวลาปิดรับอาหารสด", "Live Pickup Cutoff"), systemImage: "clock.badge.checkmark.fill")
                                .font(.subheadline.bold())
                                .foregroundStyle(FoodLoopColors.inkPrimary)
                            Spacer()
                            Text(FL.t("\(BangkokDateFormatter.timeString(adjustedPickupEndAt)) น.", FL.timeString(adjustedPickupEndAt)))
                                .font(.caption.weight(.heavy).monospacedDigit())
                                .foregroundStyle(FoodLoopColors.forest)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 3.5)
                                .background(FoodLoopColors.mint)
                                .clipShape(Capsule())
                        }

                        HStack(spacing: 8) {
                            ForEach([15, 30, 60], id: \.self) { addMin in
                                Button {
                                    FoodLoopHaptics.selectionTick()
                                    let proposed = adjustedPickupEndAt.addingTimeInterval(Double(addMin) * 60.0)
                                    adjustedPickupEndAt = min(maxSafePickupEndAt, proposed)
                                } label: {
                                    Text(FL.t("+\(addMin) นาที", "+\(addMin)m"))
                                        .font(.caption.bold())
                                        .foregroundStyle(FoodLoopColors.forest)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                        .background(FoodLoopColors.mint)
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
                            }
                        }

                        let earliestSelectable = max(Date().addingTimeInterval(300), listing.pickupStartAt.addingTimeInterval(300))
                        if earliestSelectable < maxSafePickupEndAt {
                            DatePicker(
                                FL.t("เลือกเวลาปิดรับเอง", "Custom Cutoff"),
                                selection: $adjustedPickupEndAt,
                                in: earliestSelectable...maxSafePickupEndAt,
                                displayedComponents: [.hourAndMinute]
                            )
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                            .tint(FoodLoopColors.forest)
                        }
                    }
                    .padding(16)
                    .foodLoopCard()

                    // Safety & Allergen Recap
                    VStack(alignment: .leading, spacing: 8) {
                        Text(FL.t("ข้อมูลความปลอดภัยที่แสดงต่อผู้รับ", "Safety Info Shown to Diners"))
                            .font(.caption.weight(.bold))
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                        Label(FL.storageMethod(listing.storageMethod), systemImage: listing.storageMethod.systemImage)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                        Label(localizedAllergenDisplayText, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(listing.allergenUnknown ? FoodLoopColors.accentDeep : FoodLoopColors.inkPrimary)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foodLoopCard()

                    // Pause / Resume Control
                    Button {
                        FoodLoopHaptics.mediumTap()
                        Task {
                            await workspaceVM.togglePauseListing(listing)
                            dismiss()
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: listing.status == .paused ? "play.circle.fill" : "pause.circle.fill")
                            Text(listing.status == .paused ? FL.t("เปิดรับรายการอีกครั้ง", "Resume Listing") : FL.t("หยุดพักรายการชั่วคราว (Pause)", "Pause Listing"))
                                .font(.subheadline.bold())
                        }
                        .foregroundStyle(listing.status == .paused ? .white : FoodLoopColors.accentDeep)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(listing.status == .paused ? FoodLoopColors.leaf : FoodLoopColors.cream)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(listing.status == .paused ? Color.clear : FoodLoopColors.accent.opacity(0.45), lineWidth: 1)
                        )
                    }
                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
                }
                .padding(16)
            }
            .background(FoodLoopColors.canvas)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 0) {
                    Divider()
                    FoodLoopPrimaryButton(
                        FL.t("บันทึกและอัปเดตหน้าร้านทันที", "Save & Update Storefront Live"),
                        icon: "bolt.fill",
                        tone: FoodLoopColors.forest,
                        isLoading: isUpdating
                    ) {
                        isUpdating = true
                        Task {
                            let changedPrice = adjustedOfferSatang != listing.offerPriceSatang ? adjustedOfferSatang : nil
                            let changedEnd = abs(adjustedPickupEndAt.timeIntervalSince(listing.pickupEndAt)) >= 60 ? adjustedPickupEndAt : nil
                            let changedQty = adjustedTotal != listing.totalQuantity ? adjustedTotal : nil
                            let ok = await workspaceVM.updateListingDetails(
                                listing,
                                totalQuantity: changedQty ?? adjustedTotal,
                                offerPriceSatang: changedPrice,
                                pickupEndAt: changedEnd,
                                reason: "Merchant updated portions/price/cutoff live"
                            )
                            isUpdating = false
                            if ok {
                                FoodLoopHaptics.successBurst()
                                dismiss()
                            }
                        }
                    }
                    .disabled(!hasAnyModification && adjustedTotal == listing.totalQuantity)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(FoodLoopColors.surface)
                }
            }
            .navigationTitle(FL.t("จัดการรายการอาหาร", "Manage Listing"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(FL.t("ปิด", "Close")) { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - Modern Card-Based Store Settings (Shared iPhone Merchant & iPad Hub)

public struct MerchantStoreSettingsView: View {
    @Bindable var session: AppSessionViewModel
    @State private var storeName = ""
    @State private var phone = ""
    @State private var pickupAddress = ""
    @State private var pickupInstructions = ""
    @State private var openingHours = ""
    @State private var isSaving = false
    @State private var savedBanner = false
    @State private var errorMessage: String?
    @State private var showDeleteAccountAlert = false
    @State private var isDeletingAccount = false
    @State private var deleteAccountError: String?

    public init(session: AppSessionViewModel) {
        self.session = session
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let provider = session.myProvider {
                        // Branded Sunlit Botanical Store Identity Banner
                        let trust = DinerEngagementStore.shared.storeTrustSummary(forProviderId: provider.id)
                        HStack(spacing: 14) {
                            ZStack {
                                Circle()
                                    .fill(Color.white.opacity(0.18))
                                    .frame(width: 56, height: 56)
                                    .overlay(Circle().stroke(Color(hex: 0xFFE57A).opacity(0.48), lineWidth: 1.3))
                                Image(systemName: "storefront.fill")
                                    .font(.title2)
                                    .foregroundStyle(.white)
                            }

                            VStack(alignment: .leading, spacing: 5) {
                                HStack(spacing: 6) {
                                    Text(FL.providerName(provider.name))
                                        .font(.headline.bold())
                                        .foregroundStyle(.white)
                                        .lineLimit(2)
                                }
                                Label(
                                    "\(FL.zoneDisplayName(cityId: provider.cityId, zoneId: provider.zoneId)), \(FL.cityName(provider.cityId))",
                                    systemImage: "mappin.circle.fill"
                                )
                                .font(.caption)
                                .foregroundStyle(Color.white.opacity(0.86))

                                HStack(spacing: 6) {
                                    HStack(spacing: 4) {
                                        Image(systemName: "checkmark.seal.fill")
                                            .font(.caption2)
                                        Text(provider.isApproved ? FL.t("ร้านพาร์ตเนอร์ยืนยันแล้ว", "Verified Partner") : FL.t("รอตรวจสอบ", "Pending Review"))
                                            .font(.caption2.bold())
                                    }
                                    .foregroundStyle(Color(hex: 0xD8FDE4))
                                    .padding(.horizontal, 8.5)
                                    .padding(.vertical, 4)
                                    .background(Color.white.opacity(0.16))
                                    .clipShape(Capsule())

                                    HStack(spacing: 3) {
                                        Image(systemName: "star.fill")
                                            .font(.system(size: 9.5, weight: .bold))
                                        Text("\(trust.formattedScore) (\(trust.reviewCount))")
                                            .font(.caption2.weight(.heavy))
                                    }
                                    .foregroundStyle(FoodLoopColors.forestDeep)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color(hex: 0xFFE57A))
                                    .clipShape(Capsule())
                                }
                            }
                            Spacer()
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            FoodLoopColors.emeraldSignatureGradient
                                .overlay(alignment: .topTrailing) {
                                    Circle()
                                        .fill(FoodLoopColors.marigold.opacity(0.30))
                                        .frame(width: 180, height: 180)
                                        .blur(radius: 34)
                                        .offset(x: 42, y: -48)
                                }
                                .clipped()
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .shadow(color: FoodLoopColors.forestDeep.opacity(0.22), radius: 14, y: 7)

                        // Editable Store Profile Card
                        VStack(alignment: .leading, spacing: 14) {
                            Label(FL.t("ข้อมูลสาธารณะและจุดรับอาหาร", "Store Profile & Pickup Info"), systemImage: "building.2.crop.circle.fill")
                                .font(.subheadline.bold())
                                .foregroundStyle(FoodLoopColors.forest)

                            settingsField(icon: "storefront", title: FL.t("ชื่อร้านค้า", "Store Name"), text: $storeName)
                            settingsField(icon: "phone.fill", title: FL.t("เบอร์โทรศัพท์ติดต่อ", "Contact Phone"), text: $phone)
                            settingsField(icon: "mappin.and.ellipse", title: FL.t("ที่อยู่จุดรับอาหาร (แสดงหลังผู้รับจองสำเร็จ)", "Pickup Address (shown after booking)"), text: $pickupAddress)
                            settingsField(icon: "signpost.right.fill", title: FL.t("คำแนะนำจุดรับอาหาร", "Pickup Instructions"), text: $pickupInstructions)
                            settingsField(icon: "clock.fill", title: FL.t("เวลาเปิด-ปิดร้าน", "Opening Hours"), text: $openingHours)

                            if savedBanner {
                                HStack(spacing: 8) {
                                    Image(systemName: "checkmark.circle.fill")
                                    Text(FL.t("บันทึกข้อมูลร้านค้าเรียบร้อยแล้ว", "Store profile saved."))
                                        .font(.caption.bold())
                                }
                                .foregroundStyle(FoodLoopColors.leaf)
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(FoodLoopColors.mint)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                            }

                            if let errorMessage {
                                Text(errorMessage)
                                    .font(.caption)
                                    .foregroundStyle(FoodLoopColors.danger)
                                    .padding(10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(FoodLoopColors.dangerSurface)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                            }

                            FoodLoopPrimaryButton(
                                FL.t("บันทึกข้อมูลร้านค้า", "Save Store Profile"),
                                icon: "checkmark.circle.fill",
                                tone: FoodLoopColors.forest,
                                isLoading: isSaving
                            ) {
                                Task { await save(providerId: provider.id) }
                            }
                        }
                        .padding(16)
                        .foodLoopCard()
                    }

                    // Unified Instant Role Switcher, Live TH/EN Toggle & TipKit Replay Card
                    WorkspaceAndLanguageControlCard(session: session)

                    // Adaptive Warm Silk Light ↔ Midnight Botanical Dark Switcher for Evening Shifts
                    AppearanceModeSwitcherCard()

                    // Sign Out & Permanent Account Deletion (App Store Guideline 5.1.1(v))
                    VStack(spacing: 10) {
                        Button(role: .destructive) {
                            FoodLoopHaptics.warningBuzz()
                            Task { await session.signOut() }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "rectangle.portrait.and.arrow.right")
                                Text(FL.t("ออกจากระบบ", "Sign Out"))
                                    .font(.subheadline.bold())
                            }
                            .foregroundStyle(FoodLoopColors.danger)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(FoodLoopColors.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .stroke(FoodLoopColors.danger.opacity(0.28), lineWidth: 1)
                            )
                        }
                        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))

                        Button(role: .destructive) {
                            FoodLoopHaptics.warningBuzz()
                            deleteAccountError = nil
                            showDeleteAccountAlert = true
                        } label: {
                            HStack(spacing: 6) {
                                if isDeletingAccount {
                                    ProgressView().controlSize(.small).tint(FoodLoopColors.danger)
                                } else {
                                    Image(systemName: "trash")
                                        .font(.caption.weight(.semibold))
                                }
                                Text(FL.t("ลบบัญชีผู้ใช้ถาวร (PDPA)", "Delete Account Permanently"))
                                    .font(.caption.weight(.semibold))
                            }
                            .foregroundStyle(FoodLoopColors.danger.opacity(0.88))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                        }
                        .buttonStyle(.plain)
                        .disabled(isDeletingAccount || session.isAuthBusy)

                        if let deleteAccountError {
                            Text(deleteAccountError)
                                .font(.caption)
                                .foregroundStyle(FoodLoopColors.danger)
                                .multilineTextAlignment(.center)
                        }
                    }
                    .alert(
                        FL.t("ยืนยันการลบบัญชีร้านค้าถาวร?", "Permanently Delete Account?"),
                        isPresented: $showDeleteAccountAlert
                    ) {
                        Button(FL.t("ยกเลิก", "Cancel"), role: .cancel) {}
                        Button(FL.t("ลบบัญชีถาวร", "Delete Forever"), role: .destructive) {
                            isDeletingAccount = true
                            deleteAccountError = nil
                            Task {
                                let result = await session.deleteAccount(reason: "merchant_settings_self_delete")
                                isDeletingAccount = false
                                if case .failure(let error) = result {
                                    deleteAccountError = error.localizedDescription
                                }
                            }
                        }
                    } message: {
                        Text(
                            FL.t(
                                "บัญชีผู้ใช้ โทเค็นการแจ้งเตือน และข้อมูลส่วนตัวจะถูกลบถาวรตาม พ.ร.บ. คุ้มครองข้อมูลส่วนบุคคล (PDPA) การดำเนินการนี้ไม่สามารถย้อนกลับได้",
                                "Your account, notification tokens, and personal data will be permanently erased under PDPA. This action cannot be undone."
                            )
                        )
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 90)
            }
            .background(FoodLoopColors.canvas)
            .navigationTitle(FL.t("ตั้งค่าร้านค้า", "Store Settings"))
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                if let p = session.myProvider {
                    storeName = p.name
                    phone = p.phone
                    pickupAddress = p.pickupAddress
                    pickupInstructions = p.pickupInstructions
                    openingHours = p.openingHours
                }
            }
        }
    }

    private func settingsField(icon: String, title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.caption2.weight(.bold))
                .foregroundStyle(FoodLoopColors.inkSecondary)
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.caption)
                    .foregroundStyle(FoodLoopColors.forest)
                    .frame(width: 18)
                TextField(title, text: text)
                    .font(.subheadline)
                    .foregroundStyle(FoodLoopColors.inkPrimary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .background(FoodLoopColors.canvas)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(FoodLoopColors.border, lineWidth: 1))
        }
    }

    private func save(providerId: String) async {
        isSaving = true
        savedBanner = false
        errorMessage = nil
        defer { isSaving = false }

        do {
            _ = try await session.dependencies.providerRepository.updateStoreProfile(
                providerId: providerId,
                name: storeName,
                phone: phone,
                pickupAddress: pickupAddress,
                pickupInstructions: pickupInstructions,
                openingHours: openingHours
            )
            await session.refreshProviderProfile()
            FoodLoopHaptics.successBurst()
            withAnimation(FoodLoopSpring.bouncy) {
                savedBanner = true
            }
        } catch {
            FoodLoopHaptics.errorBuzz()
            errorMessage = FirebaseBootstrap.mapError(error).localizedDescription
        }
    }
}
