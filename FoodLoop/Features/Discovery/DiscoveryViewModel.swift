import Foundation
import Observation

public enum DiscoverySortOption: String, CaseIterable, Identifiable {
    case endingSoon = "ใกล้ปิดรับ"
    case lowestPrice = "ราคาต่ำสุด"
    case nearest = "ใกล้ฉัน"

    public var id: String { rawValue }

    @MainActor
    public var localizedTitle: String {
        switch self {
        case .endingSoon: return FL.t("ใกล้ปิดรับ", "Ending Soon")
        case .lowestPrice: return FL.t("ราคาต่ำสุด", "Lowest Price")
        case .nearest: return FL.t("ใกล้ฉัน", "Nearest")
        }
    }
}

/// @MainActor ViewModel for Seeker Discover & Map flows (DISC-01, DISC-02).
/// Bound to SwiftUI lifecycle via `.task(id:)` (never torn down in `.onDisappear`).
@MainActor
@Observable
public final class DiscoveryViewModel {
    private let listingRepository: any ListingRepository
    private let providerRepository: any ProviderRepository

    public var filter = ListingFilter() {
        didSet {
            if oldValue != filter { invalidateComputedCaches() }
        }
    }
    public var smartSearchQuery: String = "" {
        didSet {
            if oldValue != smartSearchQuery {
                cachedSearchIntent = SmartNaturalLanguageSearch.parse(smartSearchQuery)
                invalidateComputedCaches()
            }
        }
    }
    public var sortOption: DiscoverySortOption = .endingSoon {
        didSet {
            if oldValue != sortOption { invalidateComputedCaches() }
        }
    }
    /// Selected religious & lifestyle dietary filters (Halal, Vegetarian, Vegan/Jay, Pork-Free, Beef-Free).
    public var selectedDietaryTags: Set<DietaryTag> = [] {
        didSet {
            if oldValue != selectedDietaryTags { invalidateComputedCaches() }
        }
    }
    /// Automatically filters out dishes containing the recipient's verified profile allergens or sensitivities.
    public var hidePersonalAllergenConflicts: Bool = true {
        didSet {
            if oldValue != hidePersonalAllergenConflicts { invalidateComputedCaches() }
        }
    }
    /// T-12 safety: when a recipient has recorded allergies/sensitivities, hide undisclosed-allergen dishes too.
    public var hideUnverifiedAllergensForSensitiveUsers: Bool = true {
        didSet {
            if oldValue != hideUnverifiedAllergensForSensitiveUsers { invalidateComputedCaches() }
        }
    }

    @ObservationIgnored private var cachedSearchIntent: ParsedMealSearchIntent = SmartNaturalLanguageSearch.parse("")

    public var activeSearchIntent: ParsedMealSearchIntent {
        cachedSearchIntent
    }
    public private(set) var listings: [FoodListing] = [] {
        didSet { rebuildPrimaryListingCaches() }
    }
    public private(set) var allCityListings: [FoodListing] = [] {
        didSet { rebuildProviderListingIndex() }
    }
    public private(set) var approvedProviders: [ProviderProfile] = []
    public private(set) var isLoading: Bool = false
    public private(set) var isLoadingMore: Bool = false
    public private(set) var hasMoreListings: Bool = false
    public private(set) var errorMessage: String?

    // Pre-indexed O(1) lookup caches to avoid O(stores * listings) scans during SwiftUI body updates.
    @ObservationIgnored private var allListingsByProvider: [String: [FoodListing]] = [:]
    @ObservationIgnored private var inferredDietaryTagsByListingId: [String: Set<DietaryTag>] = [:]
    @ObservationIgnored private var listingsRevision: UInt64 = 0
    @ObservationIgnored private var nextPageCursor: String?

    private struct SortedFeedCacheKey: Equatable {
        let revision: UInt64
        let filter: ListingFilter
        let sort: DiscoverySortOption
        let query: String
        let dietary: Set<DietaryTag>
        let personalAllergens: [String]
        let hideConflicts: Bool
        let hideUnverified: Bool
        let userLatBucket: Int?
        let userLngBucket: Int?
    }

    private struct SpotlightCacheKey: Equatable {
        let revision: UInt64
        let personalAllergens: [String]
        let hideConflicts: Bool
        let hideUnverified: Bool
    }

    @ObservationIgnored private var cachedSortedFeed: (key: SortedFeedCacheKey, value: [FoodListing])?
    @ObservationIgnored private var cachedSpotlight: (key: SpotlightCacheKey, value: [FoodListing])?

    public init(
        listingRepository: any ListingRepository,
        providerRepository: any ProviderRepository
    ) {
        self.listingRepository = listingRepository
        self.providerRepository = providerRepository
    }

    private func invalidateComputedCaches() {
        cachedSortedFeed = nil
        cachedSpotlight = nil
    }

    private func rebuildPrimaryListingCaches() {
        listingsRevision &+= 1
        var tagCache: [String: Set<DietaryTag>] = [:]
        tagCache.reserveCapacity(listings.count)
        for item in listings {
            tagCache[item.id] = Set(DietaryTag.inferredTags(for: item))
        }
        inferredDietaryTagsByListingId = tagCache
        if allCityListings.isEmpty {
            rebuildProviderListingIndex()
        }
        invalidateComputedCaches()
    }

    private func rebuildProviderListingIndex() {
        let source = allCityListings.isEmpty ? listings : allCityListings
        var grouped: [String: [FoodListing]] = [:]
        grouped.reserveCapacity(max(16, approvedProviders.count))
        for item in source {
            grouped[item.providerId, default: []].append(item)
        }
        for key in grouped.keys {
            grouped[key]?.sort { lhs, rhs in
                let lAvail = lhs.isBookable()
                let rAvail = rhs.isBookable()
                if lAvail != rAvail { return lAvail && !rAvail }
                return lhs.pickupEndAt < rhs.pickupEndAt
            }
        }
        allListingsByProvider = grouped
    }

    public func observeStream() async {
        isLoading = listings.isEmpty
        errorMessage = nil
        nextPageCursor = nil
        hasMoreListings = false

        do {
            for try await updated in listingRepository.observeListings(filter: filter) {
                self.listings = updated
                self.hasMoreListings = updated.count >= 50
                self.nextPageCursor = updated.last?.id
                self.isLoading = false
                self.errorMessage = nil
            }
        } catch is CancellationError {
            // Expected when filter changes or view is dismissed
        } catch {
            self.isLoading = false
            self.errorMessage = FirebaseBootstrap.mapError(error).localizedDescription
        }
    }

    /// Loads the next paginated slice of listings via cursor pagination (`startAfterDocument` in Firestore).
    public func loadNextPage(pageSize: Int = 25) async {
        guard !isLoadingMore, hasMoreListings else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }

        do {
            let page = try await listingRepository.fetchListingsPage(
                filter: filter,
                limit: pageSize,
                cursor: nextPageCursor
            )
            if !page.items.isEmpty {
                var seen = Set(listings.map(\.id))
                let fresh = page.items.filter { seen.insert($0.id).inserted }
                if !fresh.isEmpty {
                    listings.append(contentsOf: fresh)
                }
            }
            nextPageCursor = page.nextCursor
            hasMoreListings = page.hasMore
        } catch {
            errorMessage = FirebaseBootstrap.mapError(error).localizedDescription
        }
    }

    public func loadProviders(cityId: String) async {
        if let fetched = try? await providerRepository.fetchApprovedProviders(cityId: cityId) {
            self.approvedProviders = fetched
        }
        // Snapshot all active listings across the city so Partner Store cards & Store Directory
        // always show accurate store thumbnails and menu counts regardless of active feed filters.
        var cityOnlyFilter = ListingFilter()
        cityOnlyFilter.cityId = cityId
        do {
            for try await cityItems in listingRepository.observeListings(filter: cityOnlyFilter) {
                self.allCityListings = cityItems
                break
            }
        } catch {}
    }

    /// Low-stock or closing-soon items surfaced in the horizontal "รับด่วนใกล้หมด" spotlight,
    /// automatically filtered to dishes safe for the recipient's personal allergen/sensitivity profile.
    public func endingSoonSpotlight(personalAllergens: [String] = []) -> [FoodListing] {
        let key = SpotlightCacheKey(
            revision: listingsRevision,
            personalAllergens: personalAllergens,
            hideConflicts: hidePersonalAllergenConflicts,
            hideUnverified: hideUnverifiedAllergensForSensitiveUsers
        )
        if let cached = cachedSpotlight, cached.key == key {
            return cached.value
        }

        let result = listings
            .filter { listing in
                guard listing.isBookable(), listing.availableQuantity <= 3 else { return false }
                return AllergenSafetyEngine.passesSmartFilter(
                    listing: listing,
                    personalAllergens: personalAllergens,
                    hideConflicts: hidePersonalAllergenConflicts,
                    hideUnverified: hideUnverifiedAllergensForSensitiveUsers
                )
            }
            .sorted {
                if $0.availableQuantity != $1.availableQuantity {
                    return $0.availableQuantity < $1.availableQuantity
                }
                return $0.pickupEndAt < $1.pickupEndAt
            }
            .prefix(8)
            .map { $0 }

        cachedSpotlight = (key, result)
        return result
    }

    /// Returns ALL active non-expired dishes belonging to a restaurant (both available and sold-out)
    /// in O(1) from the pre-indexed provider map.
    public func allListingsForProvider(_ providerId: String) -> [FoodListing] {
        allListingsByProvider[providerId] ?? []
    }

    public func listingsForProvider(_ providerId: String, personalAllergens: [String] = []) -> [FoodListing] {
        let source = allListingsByProvider[providerId] ?? []
        return source.filter { listing in
            guard listing.isBookable() else { return false }
            return AllergenSafetyEngine.passesSmartFilter(
                listing: listing,
                personalAllergens: personalAllergens,
                hideConflicts: hidePersonalAllergenConflicts,
                hideUnverified: hideUnverifiedAllergensForSensitiveUsers
            )
        }
    }

    public func featuredListing(for providerId: String, personalAllergens: [String] = []) -> FoodListing? {
        listingsForProvider(providerId, personalAllergens: personalAllergens).first
    }

    public func activeListingsCount(for providerId: String, personalAllergens: [String] = []) -> Int {
        listingsForProvider(providerId, personalAllergens: personalAllergens).count
    }

    public func providersFilteredBySelectedZone() -> [ProviderProfile] {
        guard let zoneId = filter.zoneId else { return approvedProviders }
        let matched = approvedProviders.filter { $0.zoneId == zoneId }
        return matched.isEmpty ? approvedProviders : matched
    }

    public func allergenConflictCount(personalAllergens: [String]) -> Int {
        let active = listings.filter { $0.isBookable() }
        return AllergenSafetyEngine.countConflicts(in: active, personalAllergens: personalAllergens)
    }

    public func sortedListings(
        using locationService: LocationService,
        personalAllergens: [String] = []
    ) -> [FoodListing] {
        let effectiveSort: DiscoverySortOption = filter.nearbyOnly ? .nearest : sortOption
        let userCoord = effectiveSort == .nearest ? locationService.currentCoordinate : nil
        let cacheKey = SortedFeedCacheKey(
            revision: listingsRevision,
            filter: filter,
            sort: effectiveSort,
            query: smartSearchQuery,
            dietary: selectedDietaryTags,
            personalAllergens: personalAllergens,
            hideConflicts: hidePersonalAllergenConflicts,
            hideUnverified: hideUnverifiedAllergensForSensitiveUsers,
            userLatBucket: userCoord.map { Int(($0.latitude * 1000).rounded()) },
            userLngBucket: userCoord.map { Int(($0.longitude * 1000).rounded()) }
        )

        if let cached = cachedSortedFeed, cached.key == cacheKey {
            return cached.value
        }

        let result: [FoodListing] = FoodLoopPerfMonitor.measure("DiscoverFilterSort") {
            let selectedZone = PilotCity.bangkok.zones.first(where: { $0.id == filter.zoneId })
            let nlIntent = cachedSearchIntent
            let hasSmartQuery = !nlIntent.rawQuery.isEmpty
            let active = listings.filter { listing in
                guard listing.isBookable() else { return false }
                guard AllergenSafetyEngine.passesSmartFilter(
                    listing: listing,
                    personalAllergens: personalAllergens,
                    hideConflicts: hidePersonalAllergenConflicts,
                    hideUnverified: hideUnverifiedAllergensForSensitiveUsers
                ) else { return false }
                if !selectedDietaryTags.isEmpty {
                    let dishTags = inferredDietaryTagsByListingId[listing.id] ?? Set(DietaryTag.inferredTags(for: listing))
                    guard selectedDietaryTags.isSubset(of: dishTags) else { return false }
                }
                if hasSmartQuery {
                    return SmartNaturalLanguageSearch.matches(listing: listing, intent: nlIntent)
                }
                return true
            }

            switch effectiveSort {
            case .endingSoon:
                return active.sorted { $0.pickupEndAt < $1.pickupEndAt }
            case .lowestPrice:
                return active.sorted { lhs, rhs in
                    if lhs.offerPriceSatang != rhs.offerPriceSatang {
                        return lhs.offerPriceSatang < rhs.offerPriceSatang
                    }
                    return lhs.pickupEndAt < rhs.pickupEndAt
                }
            case .nearest:
                return active.sorted { lhs, rhs in
                    let d1 = locationService.approximateDistanceMeters(to: lhs.coordinate, fallbackZone: selectedZone) ?? .greatestFiniteMagnitude
                    let d2 = locationService.approximateDistanceMeters(to: rhs.coordinate, fallbackZone: selectedZone) ?? .greatestFiniteMagnitude
                    return d1 < d2
                }
            }
        }

        cachedSortedFeed = (cacheKey, result)
        return result
    }
}
