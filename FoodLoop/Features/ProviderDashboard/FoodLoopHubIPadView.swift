import SwiftUI

/// 03 · FoodLoop Hub for iPad (`NavigationSplitView` sidebar + workspace detail)
/// adhering strictly to UX/UI Concept Pack v1.0 (Page 4) & Spec Section 8.4.
/// Shares 100% of `ProviderWorkspaceViewModel` and repositories with iPhone Merchant.
public struct FoodLoopHubIPadView: View {
    public enum SidebarDestination: String, CaseIterable, Identifiable {
        case overview = "ภาพรวม"
        case kds = "คิวครัวสด (KDS)"
        case listings = "รายการอาหาร"
        case reservations = "การจอง"
        case scanner = "สแกน QR"
        case impact = "ผลกระทบ"
        case settings = "ตั้งค่าร้าน"
        case admin = "ผู้ดูแลระบบ"

        public var id: String { rawValue }

        @MainActor
        var localizedTitle: String {
            switch self {
            case .overview: return FL.t("ภาพรวม", "Overview")
            case .kds: return FL.t("คิวครัวสด (KDS)", "Live KDS")
            case .listings: return FL.t("รายการอาหาร", "Listings")
            case .reservations: return FL.t("การจอง", "Pickups")
            case .scanner: return FL.t("สแกน QR", "QR Scanner")
            case .impact: return FL.t("ผลกระทบ", "Impact")
            case .settings: return FL.t("ตั้งค่าร้าน", "Settings")
            case .admin: return FL.t("ผู้ดูแลระบบ", "Admin")
            }
        }

        var icon: String {
            switch self {
            case .overview: return "house.fill"
            case .kds: return "flame.fill"
            case .listings: return "fork.knife"
            case .reservations: return "calendar.badge.clock"
            case .scanner: return "qrcode.viewfinder"
            case .impact: return "chart.bar.fill"
            case .settings: return "gearshape.fill"
            case .admin: return "shield.checkered"
            }
        }
    }

    public enum PeriodFilter: String, CaseIterable, Identifiable {
        case today
        case last7Days
        case thisMonth

        public var id: String { rawValue }

        @MainActor
        var localizedTitle: String {
            switch self {
            case .today: return FL.t("วันนี้", "Today")
            case .last7Days: return FL.t("7 วันที่ผ่านมา", "Last 7 Days")
            case .thisMonth: return FL.t("เดือนนี้", "This Month")
            }
        }
    }

    @Bindable var session: AppSessionViewModel
    @Bindable var workspaceVM: ProviderWorkspaceViewModel

    @State private var selection: SidebarDestination? = .overview
    @State private var selectedPeriod: PeriodFilter = .today
    @State private var showListingEditor = false
    @State private var quickPostMode: MerchantQuickPostSheet.Mode?
    @State private var prefilledTemplate: MerchantListingTemplate?
    @State private var editingListing: FoodListing?

    public init(session: AppSessionViewModel, workspaceVM: ProviderWorkspaceViewModel) {
        self.session = session
        self.workspaceVM = workspaceVM
    }

    private var visibleDestinations: [SidebarDestination] {
        var items: [SidebarDestination] = [.overview, .kds, .listings, .reservations, .scanner, .impact, .settings]
        if session.canAccessAdminConsole {
            items.append(.admin)
        }
        return items
    }

    public var body: some View {
        NavigationSplitView {
            sidebarContent
        } detail: {
            detailContent
        }
        .navigationSplitViewStyle(.balanced)
        .sheet(isPresented: $showListingEditor) {
            if let provider = session.myProvider {
                ListingEditorView(session: session, provider: provider)
            }
        }
        .sheet(item: $quickPostMode) { mode in
            if let provider = session.myProvider {
                MerchantQuickPostSheet(
                    session: session,
                    workspaceVM: workspaceVM,
                    provider: provider,
                    initialMode: mode,
                    onCustomizeTemplate: { template in
                        Task {
                            try? await Task.sleep(for: .milliseconds(250))
                            prefilledTemplate = template
                        }
                    }
                )
            }
        }
        .sheet(item: $prefilledTemplate) { template in
            if let provider = session.myProvider {
                ListingEditorView(session: session, provider: provider, initialTemplate: template)
            }
        }
        .sheet(item: $editingListing) { listing in
            ManageListingQuickSheet(listing: listing, workspaceVM: workspaceVM)
        }
    }

    // MARK: - Branded Left Sidebar (PDF Page 4)

    private var sidebarContent: some View {
        VStack(spacing: 0) {
            // Top Brand Header
            VStack(spacing: 8) {
                FoodLoopBrandMark(size: 52)
                Text("FoodLoop")
                    .font(.title3.bold())
                    .foregroundStyle(FoodLoopColors.forest)
            }
            .padding(.vertical, 18)

            // Navigation items
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(visibleDestinations) { dest in
                        let isSelected = selection == dest
                        Button {
                            selection = dest
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: dest.icon)
                                    .font(.subheadline.weight(.semibold))
                                    .frame(width: 22)
                                Text(dest.localizedTitle)
                                    .font(.subheadline.weight(isSelected ? .bold : .medium))
                                Spacer()
                                if (dest == .reservations || dest == .kds) && !workspaceVM.pendingReservations.isEmpty {
                                    Text("\(workspaceVM.pendingReservations.count)")
                                        .font(.caption2.bold())
                                        .foregroundStyle(isSelected ? FoodLoopColors.forest : .white)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(isSelected ? Color.white : FoodLoopColors.accent)
                                        .clipShape(Capsule())
                                }
                            }
                            .foregroundStyle(isSelected ? .white : FoodLoopColors.inkPrimary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 11)
                            .background(isSelected ? FoodLoopColors.forest : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
            }

            Spacer()

            // Bottom Store Badge + Sign Out matching PDF Page 4
            VStack(spacing: 10) {
                if let provider = session.myProvider {
                    HStack(spacing: 10) {
                        ZStack {
                            Circle()
                                .fill(FoodLoopColors.cream)
                                .frame(width: 36, height: 36)
                            Image(systemName: "storefront.fill")
                                .foregroundStyle(FoodLoopColors.forest)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(FL.providerName(provider.name))
                                .font(.caption.bold())
                                .foregroundStyle(FoodLoopColors.inkPrimary)
                                .lineLimit(1)
                            Text(FL.zoneShortName(PilotCity.bangkok.zones.first(where: { $0.id == PilotCity.canonicalZoneId(provider.zoneId) })))
                                .font(.caption2)
                                .foregroundStyle(FoodLoopColors.inkSecondary)
                                .lineLimit(1)
                        }
                        Spacer()
                    }
                    .padding(10)
                    .background(FoodLoopColors.canvas)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                FoodLoopLanguageTogglePill(compact: false)

                Button {
                    Task { await session.quickSwitchWorkspace(to: .seeker) }
                } label: {
                    Label(FL.t("มุมมองผู้รับอาหาร", "Diner View"), systemImage: "person.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FoodLoopColors.forest)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                }

                Button(role: .destructive) {
                    Task { await session.signOut() }
                } label: {
                    Label(FL.t("ออกจากระบบ", "Sign Out"), systemImage: "rectangle.portrait.and.arrow.right")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                }
            }
            .padding(12)
            .overlay(alignment: .top) { Divider() }
        }
        .background(FoodLoopColors.surface)
        .navigationSplitViewColumnWidth(min: 220, ideal: 245, max: 270)
    }

    // MARK: - Detail Workspace

    @ViewBuilder
    private var detailContent: some View {
        switch selection ?? .overview {
        case .overview:
            overviewWorkspace
        case .kds:
            NavigationStack {
                MerchantLiveKDSBoardView(
                    session: session,
                    workspaceVM: workspaceVM,
                    onOpenScanner: {
                        selection = .scanner
                    }
                )
            }
        case .listings:
            listingsManagementWorkspace
        case .reservations, .scanner:
            NavigationStack {
                PickupScannerView(session: session, workspaceVM: workspaceVM)
            }
        case .impact:
            NavigationStack {
                ImpactDashboardView(
                    session: session,
                    scope: .provider(providerId: session.myProvider?.id ?? "")
                )
            }
        case .settings:
            MerchantStoreSettingsView(session: session)
        case .admin:
            AdminModerationView(session: session)
        }
    }

    // MARK: - Hub Overview Matching PDF Page 4 Layout

    private var overviewWorkspace: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if session.isOfflineRestricted {
                    OfflineBannerView()
                }

                // Top Greeting Bar (`สวัสดีครับ ร้านครัวใจดี` + Date menu + Add Listing CTA)
                let partnerName = session.myProvider.map { FL.providerName($0.name) } ?? FL.t("ร้านค้าพันธมิตร", "Partner Store")
                HStack(alignment: .center, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(FL.t("สวัสดีครับ \(partnerName) 👋", "Hello, \(partnerName) 👋"))
                            .font(.title2.bold())
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                        Text(FL.t("ร่วมเป็นส่วนหนึ่งในการส่งต่ออาหารส่วนเกิน เพื่อเมืองที่ยั่งยืน", "Share today's surplus meals to build a zero-waste city."))
                            .font(.subheadline)
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                    }

                    Spacer()

                    Menu {
                        ForEach(PeriodFilter.allCases) { period in
                            Button(period.localizedTitle) {
                                selectedPeriod = period
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "calendar")
                            Text(selectedPeriod.localizedTitle)
                            Image(systemName: "chevron.down").font(.caption2)
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(FoodLoopColors.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(FoodLoopColors.border))
                    }

                    Button {
                        quickPostMode = .repeatYesterday
                    } label: {
                        Label(FL.t("ลงซ้ำ / ถุงสุ่ม", "Quick Post"), systemImage: "bolt.fill")
                            .font(.subheadline.bold())
                            .foregroundStyle(FoodLoopColors.forest)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(FoodLoopColors.mint)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    Button {
                        showListingEditor = true
                    } label: {
                        Label(FL.t("เพิ่มรายการอาหาร", "New Listing"), systemImage: "plus")
                            .font(.subheadline.bold())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(FoodLoopColors.forest)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }

                // 4 Elevated KPI Cards Row (PDF Page 4 — strictly evidence-based metrics!)
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 185), spacing: 14)],
                    spacing: 14
                ) {
                    hubKPICard(
                        icon: "fork.knife.circle.fill",
                        tint: FoodLoopColors.forest,
                        bg: FoodLoopColors.mint,
                        label: FL.t("รายการอาหารที่เปิดรับ", "Live Listings"),
                        value: "\(workspaceVM.activeListings.count)",
                        unit: FL.t("รายการ", "items")
                    )
                    hubKPICard(
                        icon: "bag.fill",
                        tint: FoodLoopColors.accentDeep,
                        bg: FoodLoopColors.cream,
                        label: FL.t("ยอดจองแล้ว", "Reserved Today"),
                        value: "\(workspaceVM.totalReservedUnitsToday)",
                        unit: FL.t("ชุด", "sets")
                    )
                    hubKPICard(
                        icon: "checkmark.seal.fill",
                        tint: FoodLoopColors.leaf,
                        bg: FoodLoopColors.mint,
                        label: FL.t("ส่งมอบสำเร็จ (QR)", "QR Handovers"),
                        value: "\(workspaceVM.impact.totalUnits)",
                        unit: FL.t("ชุด", "meals")
                    )
                    hubKPICard(
                        icon: "leaf.fill",
                        tint: FoodLoopColors.leaf,
                        bg: FoodLoopColors.mint,
                        label: FL.t("แจกฟรี / ราคาพิเศษ", "Free / Deals"),
                        value: "\(workspaceVM.impact.freeUnits) / \(workspaceVM.impact.discountedUnits)",
                        unit: FL.t("อัตราสำเร็จ \(workspaceVM.completionRatePercent)%", "\(workspaceVM.completionRatePercent)% completion")
                    )
                }

                // 2-Column Adaptive Main Section matching PDF Page 4:
                // Left: `รายการอาหารล่าสุด` grid | Right: `สถิติผลกระทบประจำเดือน` bar chart
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 18) {
                        latestListingsPanel
                            .frame(maxWidth: .infinity)
                        WeeklyImpactBarChartCard(summary: workspaceVM.impact)
                            .frame(width: 320)
                    }

                    VStack(spacing: 18) {
                        latestListingsPanel
                        WeeklyImpactBarChartCard(summary: workspaceVM.impact)
                    }
                }
            }
            .padding(22)
        }
        .background(FoodLoopColors.canvas)
    }

    private func hubKPICard(
        icon: String,
        tint: Color,
        bg: Color,
        label: String,
        value: String,
        unit: String
    ) -> some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(bg)
                    .frame(width: 48, height: 48)
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(tint)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.caption)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                    .lineLimit(1)
                Text(value)
                    .font(.title2.bold().monospacedDigit())
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                Text(unit)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(FoodLoopColors.forest)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .foodLoopCard()
    }

    private var latestListingsPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(FL.t("รายการอาหารล่าสุด", "Recent Listings"))
                    .font(.headline)
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                Spacer()
                Button(FL.t("ดูทั้งหมด >", "View All >")) {
                    selection = .listings
                }
                .font(.caption.bold())
                .foregroundStyle(FoodLoopColors.forest)
            }

            if workspaceVM.listings.isEmpty {
                FoodLoopStateView(
                    icon: "tray",
                    title: FL.t("ยังไม่มีรายการอาหาร", "No Listings Yet"),
                    message: FL.t("กดเพิ่มรายการอาหารเพื่อเผยแพร่สู่ผู้รับในโซนของคุณ", "Tap New Listing to share surplus meals with nearby diners."),
                    actionTitle: FL.t("เพิ่มรายการอาหาร", "New Listing")
                ) {
                    showListingEditor = true
                }
            } else {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 180), spacing: 12)],
                    spacing: 12
                ) {
                    ForEach(workspaceVM.listings.prefix(6)) { listing in
                        Button {
                            editingListing = listing
                        } label: {
                            VStack(alignment: .leading, spacing: 0) {
                                ZStack(alignment: .topTrailing) {
                                    FoodListingImageView(
                                        category: listing.category,
                                        imagePath: listing.primaryImagePath,
                                        height: 112
                                    )
                                    FoodLoopBadge(
                                        listing.priceMode == .free
                                            ? .free
                                            : .discounted(percentOff: listing.verifiedDiscountPercent),
                                        compact: true
                                    )
                                    .padding(8)
                                }

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(FL.listingTitle(listing.title))
                                        .font(.subheadline.bold())
                                        .foregroundStyle(FoodLoopColors.inkPrimary)
                                        .lineLimit(1)
                                    Text(BangkokDateFormatter.pickupWindowString(start: listing.pickupStartAt, end: listing.pickupEndAt))
                                        .font(.caption2)
                                        .foregroundStyle(FoodLoopColors.inkSecondary)
                                        .lineLimit(1)
                                    HStack {
                                        Text(FL.t("เหลือ \(listing.availableQuantity) ชุด", "\(listing.availableQuantity) left"))
                                            .font(.caption.bold())
                                            .foregroundStyle(FoodLoopColors.forest)
                                        Spacer()
                                        if listing.priceMode == .discounted {
                                            Text(THBFormatter.format(satang: listing.offerPriceSatang))
                                                .font(.caption.bold())
                                                .foregroundStyle(FoodLoopColors.accentDeep)
                                        }
                                    }
                                    .padding(.top, 2)
                                }
                                .padding(10)
                            }
                            .foodLoopCard()
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(16)
        .foodLoopCard()
    }

    private var listingsManagementWorkspace: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(workspaceVM.listings) { listing in
                        MerchantListingRowCard(listing: listing) {
                            editingListing = listing
                        }
                    }
                }
                .padding(16)
            }
            .background(FoodLoopColors.canvas)
            .navigationTitle(FL.t("จัดการรายการอาหาร", "Manage Listings"))
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        quickPostMode = .repeatYesterday
                    } label: {
                        Label(FL.t("ลงซ้ำ / ถุงสุ่ม", "Quick Post"), systemImage: "bolt.fill")
                    }

                    Button {
                        showListingEditor = true
                    } label: {
                        Label(FL.t("เพิ่มรายการอาหาร", "New Listing"), systemImage: "plus")
                    }
                }
            }
        }
    }
}
