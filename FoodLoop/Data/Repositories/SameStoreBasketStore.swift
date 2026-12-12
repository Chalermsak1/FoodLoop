import Foundation
import Observation

/// A single dish line inside the diner's Same-Store Multi-Item Basket.
public struct StoreBasketItem: Identifiable, Equatable, Sendable {
    public var id: String { listing.id }
    public var listing: FoodListing
    public var quantity: Int

    public init(listing: FoodListing, quantity: Int) {
        self.listing = listing
        self.quantity = quantity
    }

    public var maxOrderableQuantity: Int {
        max(1, min(listing.availableQuantity, PilotPolicy.maxUnitsPerReservation))
    }

    public var subtotalSatang: Int {
        listing.priceMode == .free ? 0 : max(0, listing.offerPriceSatang * quantity)
    }

    public var originalSubtotalSatang: Int {
        let unitOrig = listing.originalPriceSatang ?? listing.offerPriceSatang
        return max(subtotalSatang, unitOrig * quantity)
    }

    public var savedSatang: Int {
        max(0, originalSubtotalSatang - subtotalSatang)
    }
}

/// Outcome returned when attempting to add a dish into `SameStoreBasketStore`.
public enum BasketAddOutcome: Equatable, Sendable {
    case added(newQuantity: Int)
    case updatedQuantity(newQuantity: Int)
    case requiresStoreSwitch(existingStoreName: String, newStoreName: String)
    case maxQuantityReached(maxAllowed: Int)
    case unavailable
}

/// Single-store multi-item shopping basket enabling diners to combine 2+ surplus dishes
/// from the same Bangkok partner store in one seamless checkout & pickup trip.
@MainActor
@Observable
public final class SameStoreBasketStore {
    public static let shared = SameStoreBasketStore()

    public private(set) var items: [StoreBasketItem] = []

    public init() {}

    public var activeProviderId: String? {
        items.first?.listing.providerId
    }

    public var activeProviderName: String? {
        items.first?.listing.providerName
    }

    public var isEmpty: Bool {
        items.isEmpty
    }

    public var distinctDishCount: Int {
        items.count
    }

    public var totalItemCount: Int {
        items.reduce(0) { $0 + $1.quantity }
    }

    public var subtotalSatang: Int {
        items.reduce(0) { $0 + $1.subtotalSatang }
    }

    public var originalTotalSatang: Int {
        items.reduce(0) { $0 + $1.originalSubtotalSatang }
    }

    public var totalSavedSatang: Int {
        max(0, originalTotalSatang - subtotalSatang)
    }

    public var isAllFree: Bool {
        !items.isEmpty && subtotalSatang == 0
    }

    public var earliestPickupEndAt: Date? {
        items.map(\.listing.pickupEndAt).min()
    }

    public func quantity(for listingId: String) -> Int {
        items.first(where: { $0.listing.id == listingId })?.quantity ?? 0
    }

    public func containsStore(_ providerId: String) -> Bool {
        activeProviderId == providerId && !items.isEmpty
    }

    /// Adds `quantity` of `listing` to the basket, enforcing the same-store rule and stock caps.
    @discardableResult
    public func add(listing: FoodListing, quantity: Int = 1) -> BasketAddOutcome {
        guard listing.isBookable(), listing.availableQuantity > 0, quantity > 0 else {
            return .unavailable
        }

        if let currentProviderId = activeProviderId, currentProviderId != listing.providerId {
            return .requiresStoreSwitch(
                existingStoreName: activeProviderName ?? "",
                newStoreName: listing.providerName
            )
        }

        let maxAllowed = max(1, min(listing.availableQuantity, PilotPolicy.maxUnitsPerReservation))
        if let idx = items.firstIndex(where: { $0.listing.id == listing.id }) {
            let currentQty = items[idx].quantity
            guard currentQty < maxAllowed else {
                return .maxQuantityReached(maxAllowed: maxAllowed)
            }
            let updatedQty = min(maxAllowed, currentQty + quantity)
            items[idx].listing = listing
            items[idx].quantity = updatedQty
            return .updatedQuantity(newQuantity: updatedQty)
        } else {
            let initialQty = min(maxAllowed, quantity)
            items.append(StoreBasketItem(listing: listing, quantity: initialQty))
            return .added(newQuantity: initialQty)
        }
    }

    /// Clears the previous store's basket and starts fresh with `listing`.
    public func replaceBasket(with listing: FoodListing, quantity: Int = 1) {
        items.removeAll()
        _ = add(listing: listing, quantity: quantity)
    }

    /// Updates quantity for a specific listing in the basket (removes item if `<= 0`).
    public func setQuantity(_ quantity: Int, for listingId: String) {
        guard let idx = items.firstIndex(where: { $0.listing.id == listingId }) else { return }
        if quantity <= 0 {
            items.remove(at: idx)
            return
        }
        let maxAllowed = items[idx].maxOrderableQuantity
        items[idx].quantity = min(maxAllowed, quantity)
    }

    public func remove(listingId: String) {
        items.removeAll { $0.listing.id == listingId }
    }

    public func clear() {
        items.removeAll()
    }

    /// Reconciles live listing updates (price markdowns, pickup extensions, stock drops) into basket lines.
    public func syncLiveListings(_ updatedListings: [FoodListing]) {
        guard !items.isEmpty else { return }
        let map = Dictionary(uniqueKeysWithValues: updatedListings.map { ($0.id, $0) })
        var nextItems: [StoreBasketItem] = []
        for var item in items {
            if let live = map[item.listing.id] {
                if !live.isBookable() || live.availableQuantity <= 0 {
                    continue
                }
                item.listing = live
                item.quantity = min(item.quantity, item.maxOrderableQuantity)
            }
            nextItems.append(item)
        }
        items = nextItems
    }

    /// Atomically reserves every dish in the same-store basket using idempotent request IDs.
    /// Applies any eligible `couponCode` to the highest-subtotal discounted line.
    public func checkoutAll(
        using reserveUseCase: ReserveFoodUseCase,
        couponCode: String? = nil,
        paymentIntentId: String? = nil,
        batchId: String = UUID().uuidString
    ) async throws -> [PickupPass] {
        let snapshot = items
        guard !snapshot.isEmpty else {
            throw FoodLoopError.invalidInput(FL.t("ตะกร้าของคุณว่างอยู่", "Your store basket is empty."))
        }

        // Apply coupon to the highest-value discounted dish in the basket
        let couponTargetListingId = snapshot
            .filter { $0.listing.priceMode == .discounted && $0.subtotalSatang > 0 }
            .max(by: { $0.subtotalSatang < $1.subtotalSatang })?
            .listing.id

        var createdPasses: [PickupPass] = []
        for (index, item) in snapshot.enumerated() {
            let lineRequestId = "basket-\(batchId.prefix(12))-\(index)-\(item.listing.id.prefix(8))"
            let lineCoupon = (item.listing.id == couponTargetListingId) ? couponCode : nil
            let pass = try await reserveUseCase.execute(
                listing: item.listing,
                quantity: item.quantity,
                requestId: lineRequestId,
                couponCode: lineCoupon,
                paymentIntentId: paymentIntentId
            )
            createdPasses.append(pass)
            OfflinePickupPassCache.shared.save(pass: pass, coordinate: item.listing.coordinate)
            // Remove each succeeded line so partial network errors never double-charge completed lines
            remove(listingId: item.listing.id)
        }
        return createdPasses
    }
}
