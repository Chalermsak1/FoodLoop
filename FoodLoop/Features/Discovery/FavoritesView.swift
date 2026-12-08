import SwiftUI

/// Saved Favorites, Followed Partner Stores & Waitlist Rescue Alerts (`รายการโปรด`)
public struct FavoritesView: View {
    @Bindable var session: AppSessionViewModel
    @State private var viewModel: DiscoveryViewModel
    @State private var engagement = DinerEngagementStore.shared
    @State private var selectedListing: FoodListing?
    @State private var selectedProvider: ProviderProfile?
    @State private var showAllStoresSheet: Bool = false
    @State private var onlyAvailableNow: Bool = false

    public init(session: AppSessionViewModel) {
        self.session = session
        _viewModel = State(
            initialValue: DiscoveryViewModel(
                listingRepository: session.dependencies.listingRepository,
                providerRepository: session.dependencies.providerRepository
            )
        )
    }

    private var savedListings: [FoodListing] {
        let base = viewModel.listings.filter { session.favoritesStore.isFavorite($0.id) }
        return onlyAvailableNow ? base.filter { $0.isBookable() } : base
    }

    private var followedProviders: [ProviderProfile] {
        viewModel.approvedProviders.filter { engagement.isFollowing(providerId: $0.id) }
    }

    private var waitlistedListings: [FoodListing] {
        let source = viewModel.allCityListings.isEmpty ? viewModel.listings : viewModel.allCityListings
        return source.filter { engagement.isWaitlisted(listingId: $0.id) }
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // Botanical Summary & Ready-Now Filter Ribbon
                    favoritesSummaryRibbon

                    // 1. Followed Partner Stores (Fresh Drop Alerts)
                    if !followedProviders.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(FL.t("ร้านที่ติดตาม", "Following Stores"))
                                    .flSingleLineHeading(size: 16, weight: .semibold)
                                    .foregroundStyle(FoodLoopColors.inkPrimary)
                                Spacer()
                                Button {
                                    FoodLoopHaptics.lightTap()
                                    showAllStoresSheet = true
                                } label: {
                                    HStack(spacing: 3) {
                                        Text(FL.t("ทุกร้าน", "All Stores"))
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
                                HStack(spacing: 12) {
                                    ForEach(followedProviders) { provider in
                                        followedStoreCard(provider)
                                    }
                                }
                            }
                        }
                    }

                    // 2. Waitlisted Sold-Out Dishes (Rescue Alert when someone releases)
                    if !waitlistedListings.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Label(FL.t("แจ้งเตือนเมื่อมีคนปล่อยสิทธิ์", "Waitlist Rescue Alerts"), systemImage: "sparkles")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(FoodLoopColors.inkPrimary)

                            ForEach(waitlistedListings) { item in
                                HStack(spacing: 10) {
                                    FoodListingImageView(category: item.category, imagePath: item.primaryImagePath, height: 48)
                                        .frame(width: 48, height: 48)
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(FL.listingTitle(item.title))
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(FoodLoopColors.inkPrimary)
                                            .lineLimit(1)
                                        Text(FL.providerName(item.providerName))
                                            .font(.caption2)
                                            .foregroundStyle(FoodLoopColors.inkSecondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Button {
                                        FoodLoopHaptics.lightTap()
                                        withAnimation(FoodLoopSpring.snappy) {
                                            _ = engagement.toggleWaitlist(listingId: item.id)
                                        }
                                    } label: {
                                        Text(FL.t("ยกเลิกเตือน", "Remove"))
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(FoodLoopColors.inkSecondary)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(FoodLoopColors.canvas)
                                            .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(10)
                                .background(FoodLoopColors.surface)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(FoodLoopColors.border, lineWidth: 1))
                            }
                        }
                    }

                    // 3. Saved Dishes Grid
                    VStack(alignment: .leading, spacing: 10) {
                        if !followedProviders.isEmpty || !waitlistedListings.isEmpty {
                            Text(FL.t("เมนูที่บันทึกไว้", "Saved Dishes"))
                                .flSingleLineHeading(size: 16, weight: .semibold)
                                .foregroundStyle(FoodLoopColors.inkPrimary)
                        }

                        if savedListings.isEmpty {
                            VStack(spacing: 14) {
                                ZStack {
                                    Circle()
                                        .fill(FoodLoopColors.cream)
                                        .frame(width: 74, height: 74)
                                    Image(systemName: "heart.circle.fill")
                                        .flScaledFont(size: 38)
                                        .foregroundStyle(FoodLoopColors.accent)
                                        .floatingMotion(amplitude: 3, duration: 2.4)
                                }
                                .padding(.top, followedProviders.isEmpty ? 42 : 14)

                                Text(FL.t("ยังไม่ได้กดถูกใจเมนูไหนเลย", "No Favorites Saved Yet"))
                                    .font(.headline.bold())
                                    .foregroundStyle(FoodLoopColors.inkPrimary)

                                Text(FL.t("ลองกดหัวใจให้จานโปรด หรือติดตามร้านที่ชอบไว้ จะได้ไม่พลาดเวลาของอร่อยลดราคา!", "Tap the heart on dishes you love or follow favorite spots so you never miss a drop!"))
                                    .font(.caption)
                                    .foregroundStyle(FoodLoopColors.inkSecondary)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 24)

                                Button {
                                    FoodLoopHaptics.lightTap()
                                    showAllStoresSheet = true
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: "storefront.fill")
                                            .font(.caption.weight(.bold))
                                        Text(FL.t("ดูร้านอร่อยใกล้คุณ", "Browse Partner Stores"))
                                            .font(.caption.weight(.heavy))
                                    }
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 18)
                                    .padding(.vertical, 10)
                                    .background(FoodLoopColors.emeraldSignatureGradient)
                                    .clipShape(Capsule())
                                }
                                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))
                                .padding(.top, 4)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 22)
                            .background(FoodLoopColors.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(FoodLoopColors.border, lineWidth: 1))
                        } else {
                            LazyVGrid(
                                columns: [GridItem(.adaptive(minimum: 300), spacing: 16)],
                                spacing: 16
                            ) {
                                ForEach(Array(savedListings.enumerated()), id: \.element.id) { index, listing in
                                    Button {
                                        selectedListing = listing
                                    } label: {
                                        SeekerListingCard(
                                            listing: listing,
                                            distanceMeters: session.locationService.approximateDistanceMeters(to: listing.coordinate),
                                            isFavorite: true,
                                            onToggleFavorite: {
                                                session.favoritesStore.toggle(listing.id)
                                            }
                                        )
                                    }
                                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97))
                                    .staggeredEntrance(index: index)
                                }
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(FoodLoopColors.canvas)
            .navigationTitle(FL.t("รายการโปรด", "Saved"))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        FoodLoopHaptics.lightTap()
                        showAllStoresSheet = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "storefront.fill")
                                .flScaledFont(size: 11, weight: .bold)
                            Text(FL.t("เมนูทุกร้าน", "All Menus"))
                                .font(.caption.weight(.bold))
                        }
                        .foregroundStyle(FoodLoopColors.forest)
                    }
                }
            }
            .navigationDestination(item: $selectedListing) { listing in
                ListingDetailView(listing: listing, session: session)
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
                    initialZoneId: session.selectedZoneId
                )
            }
            .task {
                async let stream: Void = viewModel.observeStream()
                async let providers: Void = viewModel.loadProviders(cityId: session.selectedCityId)
                _ = await (stream, providers)
            }
        }
    }

    private func followedStoreCard(_ provider: ProviderProfile) -> some View {
        let allStoreMenus = viewModel.allListingsForProvider(provider.id)
        let storeListings = allStoreMenus.filter { $0.isBookable() }
        let trust = engagement.storeTrustSummary(forProviderId: provider.id)
        return Button {
            FoodLoopHaptics.lightTap()
            selectedProvider = provider
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    FoodListingImageView(
                        category: (storeListings.first ?? allStoreMenus.first)?.category ?? .bakery,
                        imagePath: (storeListings.first ?? allStoreMenus.first)?.primaryImagePath,
                        height: 44
                    )
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(FL.providerName(provider.name))
                            .font(.caption.weight(.bold))
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                            .lineLimit(1)
                        HStack(spacing: 4) {
                            Image(systemName: "star.fill")
                                .flScaledFont(size: 9, weight: .bold)
                                .foregroundStyle(Color(hex: 0xF2A900))
                            Text("\(trust.formattedScore) (\(trust.reviewCount))")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(FoodLoopColors.inkSecondary)
                        }
                    }
                }

                HStack {
                    Text(
                        allStoreMenus.isEmpty
                            ? FL.t("รอเปิดรอบใหม่", "Awaiting next drop")
                            : FL.t("ดูเมนูทั้งหมด (\(allStoreMenus.count))", "View all \(allStoreMenus.count) dishes")
                    )
                    .flScaledFont(size: 10.5, weight: .bold)
                    .foregroundStyle(allStoreMenus.isEmpty ? FoodLoopColors.inkSecondary : FoodLoopColors.forest)

                    Spacer()

                    Button {
                        FoodLoopHaptics.lightTap()
                        withAnimation(FoodLoopSpring.snappy) {
                            _ = engagement.toggleFollow(providerId: provider.id)
                        }
                    } label: {
                        Image(systemName: "bell.badge.fill")
                            .flScaledFont(size: 11, weight: .bold)
                            .foregroundStyle(FoodLoopColors.forest)
                            .frame(width: 26, height: 26)
                            .background(FoodLoopColors.mint)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(FL.t("เลิกติดตามร้าน", "Unfollow store"))
                }
            }
            .padding(12)
            .frame(width: 226, alignment: .leading)
            .background(FoodLoopColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(FoodLoopColors.border, lineWidth: 1))
            .shadow(color: FoodLoopColors.forestDeep.opacity(0.06), radius: 9, y: 4)
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
    }

    private var favoritesSummaryRibbon: some View {
        HStack(spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: "bell.badge.fill")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Color(hex: 0xFFE57A))
                Text(FL.t("ติดตาม \(followedProviders.count) ร้าน", "\(followedProviders.count) Stores"))
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(FoodLoopColors.emeraldSignatureGradient)
            .clipShape(Capsule())

            HStack(spacing: 4) {
                Image(systemName: "heart.fill")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(FoodLoopColors.coralFlash)
                Text(FL.t("\(savedListings.count) เมนู", "\(savedListings.count) Dishes"))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(FoodLoopColors.inkPrimary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(FoodLoopColors.surface)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(FoodLoopColors.border, lineWidth: 1))

            Spacer(minLength: 2)

            Button {
                FoodLoopHaptics.selectionTick()
                withAnimation(FoodLoopSpring.snappy) {
                    onlyAvailableNow.toggle()
                }
            } label: {
                HStack(spacing: 4.5) {
                    Circle()
                        .fill(onlyAvailableNow ? Color(hex: 0x7CFF9E) : FoodLoopColors.leaf)
                        .frame(width: 6, height: 6)
                    Text(FL.t("พร้อมรับตอนนี้", "Open Now"))
                        .font(.caption2.weight(.heavy))
                }
                .foregroundStyle(onlyAvailableNow ? .white : FoodLoopColors.forest)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(onlyAvailableNow ? AnyShapeStyle(FoodLoopColors.emeraldSignatureGradient) : AnyShapeStyle(FoodLoopColors.mint))
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .fixedSize()
        }
    }
}
