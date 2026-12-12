import Foundation

/// Clean dependency container wiring `View -> ViewModel (@MainActor) -> UseCase -> Repository`
/// (Spec Section 8.2 & 8.6).
public struct FoodLoopDependencies: Sendable {
    public let authRepository: any AuthRepository
    public let providerRepository: any ProviderRepository
    public let listingRepository: any ListingRepository
    public let reservationRepository: any ReservationRepository
    public let impactRepository: any ImpactRepository
    public let reportRepository: any ReportRepository
    public let isUsingLocalPilotEngine: Bool

    public let reserveFoodUseCase: ReserveFoodUseCase
    public let publishListingUseCase: PublishListingUseCase
    public let verifyPickupUseCase: VerifyPickupUseCase

    public init(
        authRepository: any AuthRepository,
        providerRepository: any ProviderRepository,
        listingRepository: any ListingRepository,
        reservationRepository: any ReservationRepository,
        impactRepository: any ImpactRepository,
        reportRepository: any ReportRepository,
        isUsingLocalPilotEngine: Bool
    ) {
        self.authRepository = authRepository
        self.providerRepository = providerRepository
        self.listingRepository = listingRepository
        self.reservationRepository = reservationRepository
        self.impactRepository = impactRepository
        self.reportRepository = reportRepository
        self.isUsingLocalPilotEngine = isUsingLocalPilotEngine
        self.reserveFoodUseCase = ReserveFoodUseCase(reservationRepository: reservationRepository)
        self.publishListingUseCase = PublishListingUseCase(listingRepository: listingRepository)
        self.verifyPickupUseCase = VerifyPickupUseCase(reservationRepository: reservationRepository)
    }

    public static func makeLiveOrPilot() -> FoodLoopDependencies {
        if FirebaseBootstrap.isFirebaseConfigured {
            let fb = FirebaseRepositoryContainer()
            return FoodLoopDependencies(
                authRepository: fb,
                providerRepository: fb,
                listingRepository: fb,
                reservationRepository: fb,
                impactRepository: fb,
                reportRepository: fb,
                isUsingLocalPilotEngine: false
            )
        } else {
            let engine = InMemoryFoodLoopEngine(
                seedBangkokPilotData: true,
                persistence: .liveShared()
            )
            return FoodLoopDependencies(
                authRepository: engine,
                providerRepository: engine,
                listingRepository: engine,
                reservationRepository: engine,
                impactRepository: engine,
                reportRepository: engine,
                isUsingLocalPilotEngine: true
            )
        }
    }
}

public struct ReserveFoodUseCase: Sendable {
    private let reservationRepository: any ReservationRepository

    public init(reservationRepository: any ReservationRepository) {
        self.reservationRepository = reservationRepository
    }

    /// Executes idempotent reservation with stable `requestId` so retries never double-decrement (T-05, T-14).
    public func execute(
        listing: FoodListing,
        quantity: Int,
        requestId: String,
        couponCode: String? = nil,
        paymentIntentId: String? = nil
    ) async throws -> PickupPass {
        let isEn = FoodLoopLanguageManager.currentLanguageThreadSafe == .english
        guard listing.isBookable() else {
            throw FoodLoopError.preconditionFailed(
                isEn
                    ? "This dish is currently unavailable for reservation."
                    : "รายการอาหารนี้ไม่สามารถจองได้ในขณะนี้"
            )
        }
        let maxAllowed = min(listing.availableQuantity, PilotPolicy.maxUnitsPerReservation)
        guard (1...maxAllowed).contains(quantity) else {
            throw FoodLoopError.invalidInput(
                isEn
                    ? "Please select between 1 and \(maxAllowed) portions."
                    : "กรุณาเลือกจำนวนระหว่าง 1 – \(maxAllowed) ชุด"
            )
        }
        return try await reservationRepository.createReservation(
            listingId: listing.id,
            quantity: quantity,
            requestId: requestId,
            couponCode: couponCode,
            paymentIntentId: paymentIntentId
        )
    }
}

public struct PublishListingUseCase: Sendable {
    private let listingRepository: any ListingRepository

    public init(listingRepository: any ListingRepository) {
        self.listingRepository = listingRepository
    }

    public func execute(_ input: CreateListingInput) async throws -> FoodListing {
        let validationErrors = ListingValidator.validate(input)
        if let firstError = validationErrors.first {
            throw FoodLoopError.invalidInput(firstError)
        }
        return try await listingRepository.publishListing(input)
    }
}

public struct VerifyPickupUseCase: Sendable {
    private let reservationRepository: any ReservationRepository

    public init(reservationRepository: any ReservationRepository) {
        self.reservationRepository = reservationRepository
    }

    public func verifyScannedPayload(_ scannedText: String) async throws -> PickupVerificationResult {
        if let token = PickupQRPayload.extractToken(from: scannedText) {
            return try await reservationRepository.completePickup(rawToken: token, referenceCode: nil)
        }
        return try await reservationRepository.completePickup(rawToken: nil, referenceCode: scannedText)
    }

    public func verifyManualReference(_ referenceCode: String) async throws -> PickupVerificationResult {
        let trimmed = referenceCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw FoodLoopError.invalidInput("กรุณากรอกหมายเลขการจอง เช่น #FL20261123-0034")
        }
        return try await reservationRepository.completePickup(rawToken: nil, referenceCode: trimmed)
    }
}
