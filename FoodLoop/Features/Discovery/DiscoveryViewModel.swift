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

    public var filter = ListingFilter()
    public var smartSearchQuery: String = ""
    public var sortOption: DiscoverySortOption = .endingSoon
    /// Selected religious & lifestyle dietary filters (Halal, Vegetarian, Vegan/Jay, Pork-Free, Beef-Free).
    public var selectedDietaryTags: Set<DietaryTag> = []
    /// Automatically filters out dishes containing the recipient's verified profile allergens or sensitivities.
    public var hidePersonalAllergenConflicts: Bool = true
    /// T-12 safety: when a recipient has recorded allergies/sensitivities, hide undisclosed-allergen dishes too.
    public var hideUnverifiedAllergensForSensitiveUsers: Bool = true

    public var activeSearchIntent: ParsedMealSearchIntent {
        SmartNaturalLanguageSearch.parse(smartSearchQuery)
    }
    public private(set) var listings: [FoodListing] = []
    public private(set) var allCityListings: [FoodListing] = []
    public private(set) var approvedProviders: [ProviderProfile] = []
    public private(set) var isLoading: Bool = false
    public private(set) var errorMessage: String?

    public init(
        listingRepository: any ListingRepository,
        providerRepository: any ProviderRepository
    ) {
        self.listingRepository = listingRepository
        self.providerRepository = providerRepository
    }

    public func observeStream() async {
        isLoading = listings.isEmpty
        errorMessage = nil

        do {
            for try await updated in listingRepository.observeListings(filter: filter) {
                self.listings = updated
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
        listings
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
    }

    /// Returns ALL active non-expired dishes belonging to a restaurant (both available and sold-out)
    /// so food recipients can browse every partner restaurant's complete menu and join waitlists.
    public func allListingsForProvider(_ providerId: String) -> [FoodListing] {
        let source = allCityListings.isEmpty ? listings : allCityListings
        return source
            .filter { $0.providerId == providerId }
            .sorted { lhs, rhs in
                let lAvail = lhs.isBookable()
                let rAvail = rhs.isBookable()
                if lAvail != rAvail { return lAvail && !rAvail }
                return lhs.pickupEndAt < rhs.pickupEndAt
            }
    }

    public func listingsForProvider(_ providerId: String, personalAllergens: [String] = []) -> [FoodListing] {
        let source = allCityListings.isEmpty ? listings : allCityListings
        return source.filter { listing in
            guard listing.providerId == providerId && listing.isBookable() else { return false }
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
        let selectedZone = PilotCity.bangkok.zones.first(where: { $0.id == filter.zoneId })
        let nlIntent = activeSearchIntent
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
                let dishTags = Set(DietaryTag.inferredTags(for: listing))
                guard selectedDietaryTags.isSubset(of: dishTags) else { return false }
            }
            if hasSmartQuery {
                return SmartNaturalLanguageSearch.matches(listing: listing, intent: nlIntent)
            }
            return true
        }

        let effectiveSort: DiscoverySortOption = filter.nearbyOnly ? .nearest : sortOption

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
}
