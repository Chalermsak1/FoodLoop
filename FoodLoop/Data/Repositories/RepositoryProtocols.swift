import Foundation

// MARK: - Federated Social Sign-In Providers

public enum SocialAuthProvider: String, CaseIterable, Identifiable, Codable, Sendable {
    case apple
    case google
    case line

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .apple: return "Apple"
        case .google: return "Google"
        case .line: return "LINE"
        }
    }

    public var defaultSeekerDisplayName: String {
        switch self {
        case .apple: return "คุณพลอย (Apple ID)"
        case .google: return "คุณพลอย กรุงเทพฯ"
        case .line: return "พลอย · Bangkok"
        }
    }

    public var defaultSeekerEmail: String {
        switch self {
        case .apple: return "ploy.apple@privaterelay.appleid.com"
        case .google: return "ploy.bangkok@gmail.com"
        case .line: return "ploy.bkk@line.me"
        }
    }

    public var defaultMerchantDisplayName: String {
        switch self {
        case .apple: return "ร้านครัวใจดี (Apple)"
        case .google: return "ร้านครัวใจดี (Google)"
        case .line: return "ร้านครัวใจดี (LINE OA)"
        }
    }

    public var defaultMerchantEmail: String {
        switch self {
        case .apple: return "merchant.apple@foodloop.app"
        case .google: return "merchant.bkk@gmail.com"
        case .line: return "merchant.oa@line.me"
        }
    }
}

// MARK: - Repository Interfaces (Spec Section 8.6)

public protocol AuthRepository: Sendable {
    func currentUser() async -> UserProfile?
    func signIn(email: String, password: String) async throws -> UserProfile
    func signUp(displayName: String, email: String, password: String, consentVersion: String) async throws -> UserProfile
    func signInWithSocialProvider(
        provider: SocialAuthProvider,
        displayName: String,
        email: String,
        preferMerchantWorkspace: Bool,
        consentVersion: String
    ) async throws -> UserProfile
    func changePassword(currentPassword: String, newPassword: String) async throws
    func signOut() async throws
    func deleteAccount(reason: String?) async throws
    func updatePreferences(cityId: String, zoneId: String?) async throws -> UserProfile
    func updateSeekerProfile(_ input: UpdateSeekerProfileInput) async throws -> UserProfile
    func submitIdentityVerification(_ input: SubmitIdentityVerificationInput) async throws -> UserProfile
}

public protocol ProviderRepository: Sendable {
    func fetchApprovedProviders(cityId: String) async throws -> [ProviderProfile]
    func fetchMyProvider(ownerUid: String) async throws -> ProviderProfile?
    func fetchAllProvidersForAdmin() async throws -> [ProviderProfile]
    func submitApplication(_ input: ProviderApplicationInput) async throws -> ProviderProfile
    func updateStoreProfile(providerId: String, name: String, phone: String, pickupAddress: String, pickupInstructions: String, openingHours: String) async throws -> ProviderProfile
    func approveProvider(providerId: String, decision: VerificationStatus, reason: String) async throws -> ProviderProfile
}

public protocol ListingRepository: Sendable {
    func observeListings(filter: ListingFilter) -> AsyncThrowingStream<[FoodListing], Error>
    func observeListing(id: String) -> AsyncThrowingStream<FoodListing, Error>
    func fetchListingsPage(filter: ListingFilter, limit: Int, cursor: String?) async throws -> ListingPage
    func fetchNearbyListings(center: GeoCoordinate, radiusMeters: Double, limit: Int) async throws -> [FoodListing]
    func observeProviderListings(ownerUid: String) -> AsyncThrowingStream<[FoodListing], Error>
    func fetchListing(id: String) async throws -> FoodListing
    func uploadListingPhoto(ownerUid: String, jpegData: Data) async throws -> String
    func publishListing(_ input: CreateListingInput) async throws -> FoodListing
    func updateListing(id: String, totalQuantity: Int?, status: ListingStatus?, reason: String?) async throws -> FoodListing
    func updateListing(
        id: String,
        totalQuantity: Int?,
        status: ListingStatus?,
        offerPriceSatang: Int?,
        pickupEndAt: Date?,
        reason: String?
    ) async throws -> FoodListing
}

public extension ListingRepository {
    func updateListing(
        id: String,
        totalQuantity: Int?,
        status: ListingStatus?,
        offerPriceSatang: Int?,
        pickupEndAt: Date?,
        reason: String?
    ) async throws -> FoodListing {
        try await updateListing(id: id, totalQuantity: totalQuantity, status: status, reason: reason)
    }

    func observeListing(id: String) -> AsyncThrowingStream<FoodListing, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let initial = try await fetchListing(id: id)
                    continuation.yield(initial)
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

public struct ServerPromptPayIntent: Sendable, Equatable {
    public let id: String
    public let referenceCode: String
    public let payableAmountSatang: Int
    public let discountSatang: Int
    public let appliedCouponCode: String?
    public let expiresAt: Date

    public init(
        id: String,
        referenceCode: String,
        payableAmountSatang: Int,
        discountSatang: Int,
        appliedCouponCode: String?,
        expiresAt: Date
    ) {
        self.id = id
        self.referenceCode = referenceCode
        self.payableAmountSatang = payableAmountSatang
        self.discountSatang = discountSatang
        self.appliedCouponCode = appliedCouponCode
        self.expiresAt = expiresAt
    }
}

public protocol ReservationRepository: Sendable {
    func createReservation(listingId: String, quantity: Int, requestId: String) async throws -> PickupPass
    func createReservation(
        listingId: String,
        quantity: Int,
        requestId: String,
        couponCode: String?,
        paymentIntentId: String?
    ) async throws -> PickupPass
    func cancelReservation(id: String, reason: String, requestId: String) async throws -> Reservation
    func observeMyReservations(seekerUid: String) -> AsyncThrowingStream<[Reservation], Error>
    func observeProviderReservations(ownerUid: String) -> AsyncThrowingStream<[Reservation], Error>
    func observeReservation(id: String) -> AsyncThrowingStream<Reservation, Error>
    func completePickup(rawToken: String?, referenceCode: String?) async throws -> PickupVerificationResult
    func cachedPickupToken(for reservationId: String) async -> String?
    func updateReservationPrepStage(reservationId: String, stageKey: String, note: String?) async throws
    func sendDinerArrivalPing(reservationId: String, status: DinerArrivalStatus) async throws -> Reservation
    func submitPickupRating(reservationId: String, stars: Int, tags: [String]) async throws
    func createPromptPayCheckoutIntent(listingId: String, quantity: Int, couponCode: String?) async throws -> ServerPromptPayIntent?
}

public extension ReservationRepository {
    func createReservation(
        listingId: String,
        quantity: Int,
        requestId: String,
        couponCode: String?,
        paymentIntentId: String?
    ) async throws -> PickupPass {
        try await createReservation(listingId: listingId, quantity: quantity, requestId: requestId)
    }

    func updateReservationPrepStage(reservationId: String, stageKey: String, note: String?) async throws {
        // Default no-op for local pilot / mock repositories
    }

    func sendDinerArrivalPing(reservationId: String, status: DinerArrivalStatus) async throws -> Reservation {
        throw FoodLoopError.notFound("Reservation not found")
    }

    func submitPickupRating(reservationId: String, stars: Int, tags: [String]) async throws {
        // Default no-op for local pilot / mock repositories
    }

    func createPromptPayCheckoutIntent(listingId: String, quantity: Int, couponCode: String?) async throws -> ServerPromptPayIntent? {
        nil
    }

    func observeReservation(id: String) -> AsyncThrowingStream<Reservation, Error> {
        AsyncThrowingStream { continuation in
            continuation.finish()
        }
    }
}

public protocol ImpactRepository: Sendable {
    func fetchCityImpact(cityId: String) async throws -> ImpactSummary
    func fetchProviderImpact(providerId: String) async throws -> ImpactSummary
    func fetchSeekerImpact(seekerUid: String) async throws -> ImpactSummary
}

public protocol ReportRepository: Sendable {
    func submitReport(targetType: String, targetId: String, reason: String, description: String) async throws -> SafetyReport
    func fetchOpenReports() async throws -> [SafetyReport]
    func pauseTarget(targetType: String, targetId: String, reason: String) async throws
}
