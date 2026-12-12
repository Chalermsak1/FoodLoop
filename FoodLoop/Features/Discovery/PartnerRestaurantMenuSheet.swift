import SwiftUI

// MARK: - In-Store Menu Filtering & Sorting Engine

public enum RestaurantMenuFilterTab: String, CaseIterable, Identifiable, Sendable {
    case all
    case available
    case free
    case discounted

    public var id: String { rawValue }

    @MainActor
    public var localizedTitle: String {
        switch self {
        case .all: return FL.t("ทั้งหมด", "All")
        case .available: return FL.t("พร้อมจอง", "Available")
        case .free: return FL.t("แจกฟรี", "Free")
        case .discounted: return FL.t("ลดราคา", "Deals")
        }
    }

    public var systemImage: String {
        switch self {
        case .all: return "square.grid.2x2.fill"
        case .available: return "checkmark.circle.fill"
        case .free: return "gift.fill"
        case .discounted: return "tag.fill"
        }
    }
}

public enum RestaurantMenuCatalog {
    /// Filters and deterministically orders a restaurant's complete menu:
    /// bookable dishes first (soonest pickup cutoff first), followed by sold-out dishes (for 1-tap Waitlist alerts).
    @MainActor
    public static func filter(
        listings: [FoodListing],
        tab: RestaurantMenuFilterTab = .all,
        dietaryTags: Set<DietaryTag> = [],
        searchQuery: String = "",
        now: Date = Date()
    ) -> [FoodListing] {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        let matched = listings.filter { item in
            switch tab {
            case .all:
                break
            case .available:
                guard item.isBookable(at: now) else { return false }
            case .free:
                guard item.priceMode == .free else { return false }
            case .discounted:
                guard item.priceMode == .discounted else { return false }
            }

            if !dietaryTags.isEmpty {
                let dishTags = Set(DietaryTag.inferredTags(for: item))
                guard dietaryTags.isSubset(of: dishTags) else { return false }
            }

            if !trimmed.isEmpty {
                let titleTh = item.title.lowercased()
                let titleEn = FL.listingTitle(item.title, in: .english).lowercased()
                let desc = item.description.lowercased()
                let categoryTh = item.category.displayNameTh.lowercased()
                let categoryEn = FL.category(item.category).lowercased()
                if !titleTh.contains(trimmed)
                    && !titleEn.contains(trimmed)
                    && !desc.contains(trimmed)
                    && !categoryTh.contains(trimmed)
                    && !categoryEn.contains(trimmed)
                {
                    return false
                }
            }

            return true
        }

        return matched.sorted { lhs, rhs in
            let lAvail = lhs.isBookable(at: now)
            let rAvail = rhs.isBookable(at: now)
            if lAvail != rAvail { return lAvail && !rAvail }
            if lhs.pickupEndAt != rhs.pickupEndAt {
                return lhs.pickupEndAt < rhs.pickupEndAt
            }
            return lhs.offerPriceSatang < rhs.offerPriceSatang
        }
    }

    /// Computes unique dietary tags available across a restaurant's menu.
    public static func availableDietaryTags(in listings: [FoodListing]) -> [DietaryTag] {
        var seen = Set<DietaryTag>()
        for item in listings {
            for tag in DietaryTag.inferredTags(for: item) {
                seen.insert(tag)
            }
        }
        return DietaryTag.allCases.filter { seen.contains($0) }
    }
}

// MARK: - Partner Restaurant Full Menu Content (Reusable for Push & Sheet)

public struct PartnerRestaurantMenuContent: View {
    let provider: ProviderProfile
    let listings: [FoodListing]
    @Bindable var session: AppSessionViewModel
    /// Optional external listing selector (if nil, pushes `ListingDetailView` inside the enclosing NavigationStack).
    var onSelectListing: ((FoodListing) -> Void)? = nil

    @State private var selectedTab: RestaurantMenuFilterTab = .all
    @State private var searchQuery: String = ""
    @State private var pushedListing: FoodListing?
    @State private var engagement = DinerEngagementStore.shared
    @State private var automationStore = MerchantAutomationStore.shared
    @State private var basket = SameStoreBasketStore.shared
    @State private var showBasketSheet: Bool = false
    @State private var pendingStoreSwitchListing: FoodListing?
    @State private var completedBasketPass: PickupPass?

    public init(
        provider: ProviderProfile,
        listings: [FoodListing],
        session: AppSessionViewModel,
        onSelectListing: ((FoodListing) -> Void)? = nil
    ) {
        self.provider = provider
        self.listings = listings
        self.session = session
        self.onSelectListing = onSelectListing
    }

    private var userPersonalAllergens: [String] {
        session.currentUser?.personalAllergens ?? []
    }

    private var bookableListings: [FoodListing] {
        listings.filter { $0.isBookable() }
    }

    private var soldOutCount: Int {
        listings.filter { !$0.isBookable() }.count
    }

    private var totalAvailableUnits: Int {
        bookableListings.reduce(0) { $0 + $1.availableQuantity }
    }

    private var filteredListings: [FoodListing] {
        RestaurantMenuCatalog.filter(
            listings: listings,
            tab: selectedTab,
            searchQuery: searchQuery
        )
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                storefrontHeroCard

                // In-store menu search + availability filter controls
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.subheadline)
                            .foregroundStyle(FoodLoopColors.mutedInk)
                        TextField(
                            FL.t("ค้นหาเมนูในร้านนี้...", "Search this store's menu..."),
                            text: $searchQuery
                        )
                        .font(.subheadline)
                        .autocorrectionDisabled()
                        if !searchQuery.isEmpty {
                            Button {
                                searchQuery = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(FoodLoopColors.mutedInk)
                            }
                            .accessibilityLabel(FL.t("ล้างคำค้นหา", "Clear search"))
                        }
                    }
                    .padding(.horizontal, 13)
                    .padding(.vertical, 10)
                    .background(FoodLoopColors.surface)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(FoodLoopColors.border, lineWidth: 1))

                    // Availability / Price Mode filter chips (single crisp horizontal bar)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            ForEach(RestaurantMenuFilterTab.allCases) { tab in
                                let count = tabCount(for: tab)
                                let isSelected = selectedTab == tab
                                Button {
                                    FoodLoopHaptics.selectionTick()
                                    withAnimation(FoodLoopSpring.snappy) {
                                        selectedTab = tab
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        Text(tab.localizedTitle)
                                            .flSingleLineMeta(size: 12.5, weight: isSelected ? .semibold : .medium)
                                        Text("\(count)")
                                            .flScaledFont(size: 10.5, weight: .semibold, monospacedDigit: true)
                                            .foregroundStyle(isSelected ? Color.white.opacity(0.85) : FoodLoopColors.inkSecondary)
                                    }
                                    .foregroundStyle(isSelected ? .white : FoodLoopColors.inkPrimary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(isSelected ? FoodLoopColors.forest : FoodLoopColors.surface)
                                    .clipShape(Capsule())
                                    .overlay(Capsule().stroke(isSelected ? Color.clear : FoodLoopColors.border, lineWidth: 1))
                                    .fixedSize()
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 1)
                    }
                }

                // Menu section header
                HStack(alignment: .firstTextBaseline) {
                    Text(
                        FL.t(
                            "เมนูทั้งหมด (\(filteredListings.count))",
                            "Menu (\(filteredListings.count))"
                        )
                    )
                    .flSingleLineHeading(size: 16.5, weight: .semibold)
                    .foregroundStyle(FoodLoopColors.inkPrimary)

                    Spacer()

                    if soldOutCount > 0 && selectedTab == .all {
                        Text(
                            FL.t(
                                "พร้อมจอง \(bookableListings.count) · เต็ม \(soldOutCount)",
                                "\(bookableListings.count) open · \(soldOutCount) full"
                            )
                        )
                        .flSingleLineMeta(size: 12, weight: .regular)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                    }
                }

                if filteredListings.isEmpty {
                    FoodLoopStateView(
                        icon: "tray",
                        title: listings.isEmpty
                            ? FL.t("ยังไม่มีเมนูเปิดรับในขณะนี้", "No Active Dishes Right Now")
                            : FL.t("ไม่พบเมนูที่ตรงกับตัวกรอง", "No Matching Dishes"),
                        message: listings.isEmpty
                            ? FL.t("กดติดตามร้านไว้เพื่อรับแจ้งเตือนทันทีเมื่อร้านเปิดรอบอาหารส่วนเกินถัดไป", "Follow this store to get notified as soon as their next surplus drop opens.")
                            : FL.t("ลองล้างตัวกรองเพื่อดูเมนูทั้งหมดที่มีอยู่ในร้านนี้", "Clear filters to browse every menu item from this restaurant."),
                        actionTitle: listings.isEmpty ? nil : FL.t("แสดงเมนูทั้งหมด", "Show All Dishes")
                    ) {
                        withAnimation(FoodLoopSpring.snappy) {
                            selectedTab = .all
                            searchQuery = ""
                        }
                    }
                } else {
                    LazyVStack(spacing: 12) {
                        ForEach(filteredListings) { item in
                            dishMenuRowCard(item)
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(FoodLoopColors.canvas)
        .navigationTitle(FL.providerName(provider.name))
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if basket.containsStore(provider.id) {
                FloatingStoreBasketBar(basket: basket) {
                    showBasketSheet = true
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(FoodLoopSpring.snappy, value: basket.totalItemCount)
        .navigationDestination(item: $pushedListing) { listing in
            ListingDetailView(listing: listing, session: session)
        }
        .navigationDestination(item: $completedBasketPass) { pass in
            PickupPassView(pass: pass, session: session)
        }
        .sheet(isPresented: $showBasketSheet) {
            SameStoreBasketCheckoutSheet(session: session) { primaryPass in
                completedBasketPass = primaryPass
            }
        }
        .alert(
            FL.t("เปลี่ยนตะกร้าเป็นร้านนี้หรือไม่?", "Switch Store Basket?"),
            isPresented: Binding(
                get: { pendingStoreSwitchListing != nil },
                set: { if !$0 { pendingStoreSwitchListing = nil } }
            )
        ) {
            Button(FL.t("ยกเลิก", "Keep Current"), role: .cancel) {
                pendingStoreSwitchListing = nil
            }
            Button(FL.t("เริ่มตะกร้าร้านนี้", "Switch Store"), role: .destructive) {
                if let item = pendingStoreSwitchListing {
                    FoodLoopHaptics.mediumTap()
                    withAnimation(FoodLoopSpring.snappy) {
                        basket.replaceBasket(with: item, quantity: 1)
                    }
                    pendingStoreSwitchListing = nil
                }
            }
        } message: {
            Text(
                FL.t(
                    "ตะกร้าของคุณมีอาหารจากร้าน \"\(basket.activeProviderName ?? "")\" อยู่แล้ว ต้องการล้างตะกร้าเดิมเพื่อสั่งหลายเมนูจากร้าน \"\(provider.name)\" แทนไหม?",
                    "Your basket already has items from \"\(FL.providerName(basket.activeProviderName ?? ""))\". Replace it to bundle dishes from \"\(FL.providerName(provider.name))\"?"
                )
            )
        }
        .onAppear {
            basket.syncLiveListings(listings)
            #if DEBUG
            let args = ProcessInfo.processInfo.arguments
            if args.contains("--preview-restaurant-basket") || args.contains("--preview-basket-sheet") {
                let bookables = listings.filter { $0.isBookable() }
                if let first = bookables.first {
                    basket.replaceBasket(with: first, quantity: 1)
                    if bookables.count > 1 {
                        _ = basket.add(listing: bookables[1], quantity: 1)
                    }
                }
                if args.contains("--preview-basket-sheet") && !showBasketSheet {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                        showBasketSheet = true
                    }
                }
            }
            #endif
        }
    }

    private func tabCount(for tab: RestaurantMenuFilterTab) -> Int {
        switch tab {
        case .all: return listings.count
        case .available: return listings.filter { $0.isBookable() }.count
        case .free: return listings.filter { $0.priceMode == .free }.count
        case .discounted: return listings.filter { $0.priceMode == .discounted }.count
        }
    }

    // MARK: - Editorial Storefront Hero Card (Clean Single-Line Hierarchy)

    private var storefrontHeroCard: some View {
        let isFollowing = engagement.isFollowing(providerId: provider.id)
        let trust = engagement.storeTrustSummary(forProviderId: provider.id)
        let heroListing = bookableListings.first ?? listings.first
        let zoneLabel = FL.zoneDisplayName(cityId: provider.cityId, zoneId: provider.zoneId)
        let hoursText = FL.isEnglish
            ? provider.openingHours.replacingOccurrences(of: " น.", with: "")
            : provider.openingHours

        return VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                FoodListingImageView(
                    category: heroListing?.category ?? .cookedMeal,
                    imagePath: heroListing?.primaryImagePath,
                    height: 152
                )

                LinearGradient(
                    colors: [Color.black.opacity(0.05), Color.black.opacity(0.72)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                HStack(alignment: .bottom, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(Color(hex: 0x7CFF9E))
                            Text("★ \(trust.formattedScore) · \(trust.topTag.localizedTitle)")
                                .flSingleLineMeta(size: 11.5, weight: .medium)
                                .foregroundStyle(Color.white.opacity(0.92))
                        }

                        Text(FL.providerName(provider.name))
                            .flSingleLineTitle(size: 20, weight: .bold, minScale: 0.76)
                            .foregroundStyle(.white)
                    }

                    Spacer(minLength: 4)

                    Button {
                        FoodLoopHaptics.mediumTap()
                        withAnimation(FoodLoopSpring.snappy) {
                            _ = engagement.toggleFollow(providerId: provider.id)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: isFollowing ? "bell.fill" : "plus")
                                .font(.system(size: 10, weight: .semibold))
                            Text(isFollowing ? FL.t("ติดตามแล้ว", "Following") : FL.t("ติดตาม", "Follow"))
                                .flSingleLineMeta(size: 12, weight: .semibold)
                        }
                        .foregroundStyle(isFollowing ? FoodLoopColors.forest : .white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6.5)
                        .background(isFollowing ? FoodLoopColors.surface : FoodLoopColors.forest)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(isFollowing ? FoodLoopColors.forest.opacity(0.45) : Color.clear, lineWidth: 1))
                        .fixedSize()
                    }
                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
                }
                .padding(14)
            }
            .frame(height: 152)
            .clipped()

            VStack(alignment: .leading, spacing: 4) {
                Text(
                    hoursText.isEmpty
                        ? zoneLabel
                        : "\(zoneLabel) · \(hoursText)"
                )
                .flSingleLineMeta(size: 13, weight: .medium)
                .foregroundStyle(FoodLoopColors.inkPrimary)

                Text(
                    FL.t(
                        "พร้อมจอง \(bookableListings.count) เมนู · เหลือ \(totalAvailableUnits) ชุดวันนี้",
                        "\(bookableListings.count) open dishes · \(totalAvailableUnits) portions left today"
                    )
                )
                .flSingleLineMeta(size: 12, weight: .medium)
                .foregroundStyle(FoodLoopColors.forest)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
        .foodLoopCard()
    }

    // MARK: - Clean Single-Line Menu Dish Row (Available + Sold-Out Waitlist)

    @ViewBuilder
    private func dishMenuRowCard(_ item: FoodListing) -> some View {
        let isBookable = item.isBookable()
        let isWaitlisted = engagement.isWaitlisted(listingId: item.id)
        let clearance = automationStore.clearanceOffer(for: item)
        let allergenState = AllergenSafetyEngine.assess(listing: item, personalAllergens: userPersonalAllergens)

        let cardBody = VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 12) {
                ZStack(alignment: .topLeading) {
                    FoodListingImageView(
                        category: item.category,
                        imagePath: item.primaryImagePath,
                        height: 78
                    )
                    .frame(width: 82, height: 78)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .saturation(isBookable ? 1.0 : 0.25)
                    .opacity(isBookable ? 1.0 : 0.72)

                    if !isBookable {
                        Text(FL.t("จองเต็ม", "Sold Out"))
                            .flScaledFont(size: 9.5, weight: .bold)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2.5)
                            .background(Color.black.opacity(0.68))
                            .clipShape(Capsule())
                            .padding(5)
                    } else if item.priceMode == .free {
                        Text(FL.t("ฟรี", "Free"))
                            .flScaledFont(size: 9.5, weight: .bold)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2.5)
                            .background(FoodLoopColors.leaf)
                            .clipShape(Capsule())
                            .padding(5)
                    } else if let pct = item.verifiedDiscountPercent {
                        Text("-\(pct)%")
                            .flScaledFont(size: 9.5, weight: .bold)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2.5)
                            .background(FoodLoopColors.accentDeep)
                            .clipShape(Capsule())
                            .padding(5)
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(FL.listingTitle(item.title))
                        .flSingleLineCardTitle(size: 15, weight: .semibold, minScale: 0.78)
                        .foregroundStyle(isBookable ? FoodLoopColors.inkPrimary : FoodLoopColors.inkSecondary)

                    let localizedDesc: String = {
                        if FL.isEnglish {
                            let cat = FL.category(item.category)
                            let store = FL.storageMethod(item.storageMethod)
                            return isBookable ? "\(cat) · \(store)" : "\(cat) · Sold out for this drop"
                        }
                        return item.description
                    }()
                    if !localizedDesc.isEmpty {
                        Text(localizedDesc)
                            .flSingleLineMeta(size: 12, weight: .regular)
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                    }

                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        if item.priceMode == .free {
                            Text(FL.t("ฟรี", "Free"))
                                .flSingleLineCardTitle(size: 14.5, weight: .bold)
                                .foregroundStyle(FoodLoopColors.leaf)
                        } else if let clearance, isBookable {
                            Text(clearance.isFreeClearance ? FL.t("ฟรี", "Free") : THBFormatter.format(satang: clearance.clearanceOfferSatang))
                                .flSingleLineCardTitle(size: 14.5, weight: .bold)
                                .foregroundStyle(FoodLoopColors.accentDeep)
                            Text(THBFormatter.format(satang: item.offerPriceSatang))
                                .font(.caption2)
                                .strikethrough()
                                .foregroundStyle(FoodLoopColors.mutedInk)
                        } else {
                            Text(THBFormatter.format(satang: item.offerPriceSatang))
                                .flSingleLineCardTitle(size: 14.5, weight: .bold)
                                .foregroundStyle(FoodLoopColors.forest)
                            if let orig = item.originalPriceSatang, orig > item.offerPriceSatang {
                                Text(THBFormatter.format(satang: orig))
                                    .font(.caption2)
                                    .strikethrough()
                                    .foregroundStyle(FoodLoopColors.mutedInk)
                            }
                        }

                        if isBookable {
                            Text("·")
                                .foregroundStyle(FoodLoopColors.mutedInk)
                            Text(
                                FL.t(
                                    "เหลือ \(item.availableQuantity) · ถึง \(BangkokDateFormatter.timeString(item.pickupEndAt)) น.",
                                    "\(item.availableQuantity) left · \(FL.timeString(item.pickupEndAt))"
                                )
                            )
                            .flSingleLineMeta(size: 11.5, weight: .medium)
                            .foregroundStyle(item.availableQuantity <= 2 ? FoodLoopColors.accentDeep : FoodLoopColors.inkSecondary)
                        }

                        Spacer(minLength: 2)
                    }
                }

                if isBookable {
                    let inBasketQty = basket.quantity(for: item.id)
                    let maxAllowed = max(1, min(item.availableQuantity, PilotPolicy.maxUnitsPerReservation))
                    if inBasketQty > 0 {
                        HStack(spacing: 2) {
                            Button {
                                FoodLoopHaptics.selectionTick()
                                withAnimation(FoodLoopSpring.snappy) {
                                    basket.setQuantity(inBasketQty - 1, for: item.id)
                                }
                            } label: {
                                Image(systemName: "minus")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 24, height: 24)
                            }
                            Text("\(inBasketQty)")
                                .font(.caption.weight(.heavy).monospacedDigit())
                                .foregroundStyle(.white)
                                .contentTransition(.numericText())
                                .frame(minWidth: 16)
                            Button {
                                FoodLoopHaptics.selectionTick()
                                withAnimation(FoodLoopSpring.snappy) {
                                    basket.setQuantity(inBasketQty + 1, for: item.id)
                                }
                            } label: {
                                Image(systemName: "plus")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(inBasketQty < maxAllowed ? .white : Color.white.opacity(0.45))
                                    .frame(width: 24, height: 24)
                            }
                            .disabled(inBasketQty >= maxAllowed)
                        }
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                        .background(FoodLoopColors.forest)
                        .clipShape(Capsule())
                        .fixedSize()
                    } else {
                        Button {
                            FoodLoopHaptics.mediumTap()
                            withAnimation(FoodLoopSpring.snappy) {
                                let outcome = basket.add(listing: item, quantity: 1)
                                if case .requiresStoreSwitch = outcome {
                                    pendingStoreSwitchListing = item
                                }
                            }
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 13, weight: .heavy))
                                .foregroundStyle(.white)
                                .frame(width: 30, height: 30)
                                .background(FoodLoopColors.forest)
                                .clipShape(Circle())
                                .shadow(color: FoodLoopColors.forest.opacity(0.24), radius: 4, y: 2)
                        }
                        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.90, enableHaptic: false))
                        .accessibilityLabel(FL.t("เพิ่ม \(item.title) ลงตะกร้าร้าน", "Add \(FL.listingTitle(item.title)) to store basket"))
                    }
                } else {
                    Button {
                        FoodLoopHaptics.mediumTap()
                        withAnimation(FoodLoopSpring.snappy) {
                            _ = engagement.toggleWaitlist(listingId: item.id)
                        }
                    } label: {
                        Text(isWaitlisted ? FL.t("ตั้งเตือนแล้ว", "Notified") : FL.t("แจ้งเตือน", "Notify"))
                            .flSingleLineMeta(size: 11.5, weight: .semibold)
                            .foregroundStyle(isWaitlisted ? .white : FoodLoopColors.forest)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(isWaitlisted ? FoodLoopColors.forest : FoodLoopColors.mint)
                            .clipShape(Capsule())
                            .fixedSize()
                    }
                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
                }
            }

            // Personal Allergen Safety Indicator (T-12 compliant — concise single-line strip)
            if case .directConflict(let matched) = allergenState {
                let matchedNames = matched.map(FL.allergen).joined(separator: ", ")
                HStack(spacing: 5) {
                    Image(systemName: "exclamationmark.shield.fill")
                        .font(.system(size: 10, weight: .bold))
                    Text(FL.t("ระวังภูมิแพ้: มี \(matchedNames)", "Allergen Alert: \(matchedNames)"))
                        .flSingleLineMeta(size: 11, weight: .semibold)
                }
                .foregroundStyle(FoodLoopColors.danger)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(FoodLoopColors.dangerSurface)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            } else if case .unverifiedListing = allergenState {
                HStack(spacing: 5) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10, weight: .bold))
                    Text(FL.t("ไม่ระบุสารก่อภูมิแพ้ · สอบถามหน้าร้าน", "Allergens undisclosed · Ask store"))
                        .flSingleLineMeta(size: 11, weight: .medium)
                }
                .foregroundStyle(FoodLoopColors.accentDeep)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(FoodLoopColors.cream)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .padding(11)
        .foodLoopCard()

        if isBookable {
            cardBody
                .contentShape(Rectangle())
                .onTapGesture {
                    FoodLoopHaptics.lightTap()
                    if let onSelectListing {
                        onSelectListing(item)
                    } else {
                        pushedListing = item
                    }
                }
        } else {
            cardBody
        }
    }
}

// MARK: - Standalone Modal Wrapper for Any Restaurant's Full Menu

public struct PartnerRestaurantMenuSheet: View {
    @Environment(\.dismiss) private var dismiss

    let provider: ProviderProfile
    let listings: [FoodListing]
    @Bindable var session: AppSessionViewModel
    var onSelectListing: ((FoodListing) -> Void)? = nil

    public init(
        provider: ProviderProfile,
        listings: [FoodListing],
        session: AppSessionViewModel,
        onSelectListing: ((FoodListing) -> Void)? = nil
    ) {
        self.provider = provider
        self.listings = listings
        self.session = session
        self.onSelectListing = onSelectListing
    }

    public var body: some View {
        NavigationStack {
            PartnerRestaurantMenuContent(
                provider: provider,
                listings: listings,
                session: session,
                onSelectListing: onSelectListing
            )
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(FL.t("ปิด", "Close")) {
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - All Available Partner Restaurants & Full Menus Directory Sheet

public struct AllRestaurantsDirectorySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Namespace private var zoneNamespace

    let providers: [ProviderProfile]
    let allListingsForProvider: (String) -> [FoodListing]
    @Bindable var session: AppSessionViewModel
    let preferredZoneId: String?
    var onSelectExternalListing: ((FoodListing) -> Void)? = nil

    @State private var searchQuery: String = ""
    @State private var selectedZoneId: String? = nil
    @State private var selectedGroup: BangkokDistrictGroup? = nil
    @State private var showDistrictPicker: Bool = false
    @State private var freeOnly: Bool = false
    @State private var followingOnly: Bool = false
    @State private var selectedDietaryTag: DietaryTag? = nil
    @State private var pushedProvider: ProviderProfile?
    @State private var engagement = DinerEngagementStore.shared

    public init(
        providers: [ProviderProfile],
        allListingsForProvider: @escaping (String) -> [FoodListing],
        session: AppSessionViewModel,
        initialZoneId: String? = nil,
        onSelectExternalListing: ((FoodListing) -> Void)? = nil
    ) {
        self.providers = providers
        self.allListingsForProvider = allListingsForProvider
        self.session = session
        self.preferredZoneId = initialZoneId.map(PilotCity.canonicalZoneId)
        self.onSelectExternalListing = onSelectExternalListing
    }

    private var storeCountsByZone: [String: Int] {
        var map: [String: Int] = [:]
        for p in providers {
            map[PilotCity.canonicalZoneId(p.zoneId), default: 0] += 1
        }
        return map
    }

    private var filteredProviders: [ProviderProfile] {
        providers.filter { provider in
            let canonical = PilotCity.canonicalZoneId(provider.zoneId)
            if let z = selectedZoneId, canonical != z { return false }
            if let g = selectedGroup {
                let zoneObj = PilotCity.zone(cityId: provider.cityId, zoneId: canonical)
                if zoneObj?.districtGroup != g { return false }
            }
            if followingOnly && !engagement.isFollowing(providerId: provider.id) {
                return false
            }

            let menus = allListingsForProvider(provider.id)
            if freeOnly && !menus.contains(where: { $0.priceMode == .free && $0.isBookable() }) {
                return false
            }
            if let dietary = selectedDietaryTag {
                let hasMatch = menus.contains { DietaryTag.inferredTags(for: $0).contains(dietary) }
                if !hasMatch { return false }
            }

            let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !q.isEmpty {
                let zoneObj = PilotCity.zone(cityId: provider.cityId, zoneId: canonical)
                let zoneName = (zoneObj?.nameTh ?? "").lowercased()
                let zoneEn = (zoneObj?.nameEn ?? "").lowercased()
                let landmarks = (zoneObj?.landmarkHintTh ?? "").lowercased()
                let groupName = zoneObj.map { FL.districtGroup($0.districtGroup).lowercased() } ?? ""
                let localizedProviderName = FL.providerName(provider.name).lowercased()
                let menuTitles = menus.map {
                    "\($0.title.lowercased()) \(FL.listingTitle($0.title, in: .english).lowercased())"
                }.joined(separator: " ")

                if !provider.name.lowercased().contains(q)
                    && !localizedProviderName.contains(q)
                    && !zoneName.contains(q)
                    && !zoneEn.contains(q)
                    && !landmarks.contains(q)
                    && !groupName.contains(q)
                    && !menuTitles.contains(q)
                {
                    return false
                }
            }
            return true
        }
        .sorted { lhs, rhs in
            if let preferred = preferredZoneId {
                let lLocal = PilotCity.canonicalZoneId(lhs.zoneId) == preferred
                let rLocal = PilotCity.canonicalZoneId(rhs.zoneId) == preferred
                if lLocal != rLocal { return lLocal && !rLocal }
            }
            let lFollowing = engagement.isFollowing(providerId: lhs.id)
            let rFollowing = engagement.isFollowing(providerId: rhs.id)
            if lFollowing != rFollowing { return lFollowing && !rFollowing }
            return lhs.name < rhs.name
        }
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Search bar (restaurant name, district, or dish name)
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(FoodLoopColors.mutedInk)
                        TextField(
                            FL.t("ค้นหาชื่อร้าน เขต (50 เขต) หรือชื่อเมนูอาหาร...", "Search restaurant, district (50), or dish..."),
                            text: $searchQuery
                        )
                        .font(.subheadline)
                        .autocorrectionDisabled()
                        if !searchQuery.isEmpty {
                            Button {
                                searchQuery = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(FoodLoopColors.mutedInk)
                            }
                            .accessibilityLabel(FL.t("ล้างคำค้นหา", "Clear search"))
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(FoodLoopColors.surface)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(FoodLoopColors.border, lineWidth: 1))

                    // 6 BMA District Group Chips + Direct 50-District Picker Chip
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            Button {
                                FoodLoopHaptics.selectionTick()
                                showDistrictPicker = true
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "mappin.and.ellipse")
                                        .font(.caption2.bold())
                                    Text(
                                        selectedZoneId.map { FL.zoneDisplayName(cityId: "bangkok", zoneId: $0) }
                                            ?? FL.t("เลือกเขต (50 เขต)", "District (50)")
                                    )
                                    .font(.caption2.weight(.bold))
                                    .lineLimit(1)
                                    Image(systemName: "chevron.down")
                                        .flScaledFont(size: 9, weight: .bold)
                                }
                                .foregroundStyle(selectedZoneId != nil ? .white : FoodLoopColors.forest)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(selectedZoneId != nil ? FoodLoopColors.forest : FoodLoopColors.mint)
                                .clipShape(Capsule())
                                .fixedSize()
                            }
                            .buttonStyle(.plain)

                            zoneChip(id: nil, title: FL.t("ทุกเขต", "All"), count: providers.count)

                            ForEach(BangkokDistrictGroup.allCases) { group in
                                let cnt = providers.filter {
                                    PilotCity.zone(cityId: $0.cityId, zoneId: $0.zoneId)?.districtGroup == group
                                }.count
                                let isSelected = selectedZoneId == nil && selectedGroup == group
                                Button {
                                    FoodLoopHaptics.selectionTick()
                                    withAnimation(FoodLoopSpring.snappy) {
                                        selectedZoneId = nil
                                        selectedGroup = (selectedGroup == group) ? nil : group
                                    }
                                } label: {
                                    HStack(spacing: 5) {
                                        Text(FL.districtGroup(group))
                                            .font(.caption2.weight(.bold))
                                            .lineLimit(1)
                                        Text("\(cnt)")
                                            .flScaledFont(size: 10, weight: .heavy)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(isSelected ? Color.white.opacity(0.22) : FoodLoopColors.mint)
                                            .foregroundStyle(isSelected ? .white : FoodLoopColors.forest)
                                            .clipShape(Capsule())
                                    }
                                    .foregroundStyle(isSelected ? .white : FoodLoopColors.inkPrimary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(isSelected ? FoodLoopColors.forest : FoodLoopColors.surface)
                                    .clipShape(Capsule())
                                    .overlay(Capsule().stroke(isSelected ? .clear : FoodLoopColors.border, lineWidth: 1))
                                    .fixedSize()
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 2)
                    }

                    // Quick Trait Filters (Free Meals / Following / Dietary Tags)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            quickTogglePill(
                                title: FL.t("มีแจกฟรี", "Free Meals"),
                                icon: freeOnly ? "checkmark.circle.fill" : "gift.fill",
                                isActive: freeOnly,
                                activeColor: FoodLoopColors.leaf
                            ) {
                                freeOnly.toggle()
                            }

                            quickTogglePill(
                                title: FL.t("กำลังติดตาม", "Following"),
                                icon: "bell.badge.fill",
                                isActive: followingOnly,
                                activeColor: FoodLoopColors.forest
                            ) {
                                followingOnly.toggle()
                            }

                            ForEach(DietaryTag.allCases) { tag in
                                let isChosen = selectedDietaryTag == tag
                                quickTogglePill(
                                    title: tag.localizedTitle,
                                    icon: tag.systemImage,
                                    isActive: isChosen,
                                    activeColor: FoodLoopColors.forest
                                ) {
                                    selectedDietaryTag = isChosen ? nil : tag
                                }
                            }
                        }
                    }

                    // Results summary line
                    let totalOpenMenus = filteredProviders.reduce(0) { acc, prov in
                        acc + allListingsForProvider(prov.id).filter { $0.isBookable() }.count
                    }
                    HStack {
                        Text(
                            FL.t(
                                "พบ \(filteredProviders.count) ร้านค้า · \(totalOpenMenus) เมนูพร้อมจอง",
                                "\(filteredProviders.count) restaurants · \(totalOpenMenus) open dishes"
                            )
                        )
                        .font(.caption.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkSecondary)

                        Spacer()
                    }

                    if filteredProviders.isEmpty {
                        FoodLoopStateView(
                            icon: "storefront",
                            title: FL.t("ไม่พบร้านค้าที่ตรงกับตัวกรอง", "No Matching Restaurants"),
                            message: FL.t(
                                "ลองเปลี่ยนเขตหรือล้างตัวกรองเพื่อดูเมนูจากร้านพันธมิตรทั้ง 50 เขตในกรุงเทพฯ",
                                "Try another district or clear filters to browse menus across all 50 Bangkok districts."
                            ),
                            actionTitle: FL.t("ดูทุกร้าน", "Show All Restaurants")
                        ) {
                            searchQuery = ""
                            selectedZoneId = nil
                            selectedGroup = nil
                            freeOnly = false
                            followingOnly = false
                            selectedDietaryTag = nil
                        }
                    } else {
                        LazyVStack(spacing: 12) {
                            ForEach(filteredProviders) { provider in
                                storeDirectoryRow(provider)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(FoodLoopColors.canvas)
            .navigationTitle(FL.t("เมนูทุกร้าน (\(providers.count) ร้าน)", "All Restaurant Menus (\(providers.count))"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(FL.t("ปิด", "Close")) { dismiss() }
                }
            }
            .navigationDestination(item: $pushedProvider) { provider in
                PartnerRestaurantMenuContent(
                    provider: provider,
                    listings: allListingsForProvider(provider.id),
                    session: session,
                    onSelectListing: onSelectExternalListing
                )
            }
            .sheet(isPresented: $showDistrictPicker) {
                BangkokDistrictPickerSheet(
                    title: FL.t("กรองร้านตามเขต (50 เขต)", "Filter by Bangkok District (50)"),
                    allowAllDistricts: true,
                    selectedZoneId: selectedZoneId,
                    storeCountsByZone: storeCountsByZone
                ) { chosen in
                    withAnimation(FoodLoopSpring.snappy) {
                        selectedZoneId = chosen?.id
                        selectedGroup = nil
                    }
                }
            }
        }
    }

    private func quickTogglePill(
        title: String,
        icon: String,
        isActive: Bool,
        activeColor: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            FoodLoopHaptics.selectionTick()
            withAnimation(FoodLoopSpring.snappy) {
                action()
            }
        } label: {
            HStack(spacing: 4.5) {
                Image(systemName: icon)
                    .flScaledFont(size: 10, weight: .bold)
                Text(title)
                    .font(.caption2.weight(.bold))
                    .lineLimit(1)
            }
            .foregroundStyle(isActive ? .white : FoodLoopColors.forest)
            .padding(.horizontal, 10.5)
            .padding(.vertical, 6)
            .background(isActive ? activeColor : FoodLoopColors.surface)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(isActive ? Color.clear : FoodLoopColors.forest.opacity(0.18), lineWidth: 1))
            .fixedSize()
        }
        .buttonStyle(.plain)
    }

    private func zoneChip(id: String?, title: String, count: Int) -> some View {
        let isSelected = selectedZoneId == id && selectedGroup == nil
        return Button {
            FoodLoopHaptics.selectionTick()
            withAnimation(FoodLoopSpring.snappy) {
                selectedZoneId = id
                selectedGroup = nil
            }
        } label: {
            HStack(spacing: 5) {
                Text(title)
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
            .padding(.vertical, 8)
            .background {
                if isSelected {
                    Capsule()
                        .fill(FoodLoopColors.forest)
                        .matchedGeometryEffect(id: "allStoresZone", in: zoneNamespace)
                } else {
                    Capsule()
                        .fill(FoodLoopColors.surface)
                        .overlay(Capsule().stroke(FoodLoopColors.border, lineWidth: 1))
                }
            }
            .fixedSize()
        }
        .buttonStyle(.plain)
    }

    private func storeDirectoryRow(_ provider: ProviderProfile) -> some View {
        let allMenus = allListingsForProvider(provider.id)
        let openMenus = allMenus.filter { $0.isBookable() }
        let featured = openMenus.first ?? allMenus.first
        let hasFree = openMenus.contains(where: { $0.priceMode == .free })
        let minPaid = openMenus.filter { $0.priceMode == .discounted }.map(\.offerPriceSatang).min()
        let totalUnits = openMenus.reduce(0) { $0 + $1.availableQuantity }
        let trust = engagement.storeTrustSummary(forProviderId: provider.id)
        let isFollowing = engagement.isFollowing(providerId: provider.id)
        let zoneLabel = FL.zoneDisplayName(cityId: provider.cityId, zoneId: provider.zoneId)
        let menuPreview = allMenus.prefix(3).map { FL.listingTitle($0.title) }.joined(separator: " · ")

        return Button {
            FoodLoopHaptics.lightTap()
            pushedProvider = provider
        } label: {
            HStack(alignment: .center, spacing: 12) {
                ZStack(alignment: .topLeading) {
                    FoodListingImageView(
                        category: featured?.category ?? .cookedMeal,
                        imagePath: featured?.primaryImagePath,
                        height: 76
                    )
                    .frame(width: 80, height: 76)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                    if hasFree {
                        Text(FL.t("ฟรี", "Free"))
                            .flScaledFont(size: 9.5, weight: .bold)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2.5)
                            .background(FoodLoopColors.leaf)
                            .clipShape(Capsule())
                            .padding(5)
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        Text(FL.providerName(provider.name))
                            .flSingleLineCardTitle(size: 15, weight: .semibold, minScale: 0.78)
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(FoodLoopColors.leaf)
                    }

                    Text(
                        minPaid.map {
                            FL.t(
                                "\(zoneLabel) · ★ \(trust.formattedScore) · \(allMenus.count) เมนู · เริ่ม \(THBFormatter.format(satang: $0))",
                                "\(zoneLabel) · ★ \(trust.formattedScore) · \(allMenus.count) dishes · From \(THBFormatter.format(satang: $0))"
                            )
                        } ?? FL.t(
                            "\(zoneLabel) · ★ \(trust.formattedScore) · \(allMenus.count) เมนู · เหลือ \(totalUnits) ชุด",
                            "\(zoneLabel) · ★ \(trust.formattedScore) · \(allMenus.count) dishes · \(totalUnits) left"
                        )
                    )
                    .flSingleLineMeta(size: 12, weight: .medium)
                    .foregroundStyle(FoodLoopColors.forest)

                    if !menuPreview.isEmpty {
                        Text(menuPreview)
                            .flSingleLineMeta(size: 11.5, weight: .regular)
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                    }
                }

                Spacer(minLength: 4)

                HStack(spacing: 8) {
                    Button {
                        FoodLoopHaptics.selectionTick()
                        withAnimation(FoodLoopSpring.snappy) {
                            _ = engagement.toggleFollow(providerId: provider.id)
                        }
                    } label: {
                        Image(systemName: isFollowing ? "bell.fill" : "bell")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(isFollowing ? FoodLoopColors.forest : FoodLoopColors.mutedInk)
                            .frame(width: 28, height: 28)
                            .background(isFollowing ? FoodLoopColors.mint : Color.clear)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isFollowing ? FL.t("เลิกติดตามร้าน", "Unfollow store") : FL.t("ติดตามร้าน", "Follow store"))

                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(FoodLoopColors.mutedInk)
                }
            }
            .padding(11)
            .foodLoopCard()
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.98, enableHaptic: false))
    }
}
