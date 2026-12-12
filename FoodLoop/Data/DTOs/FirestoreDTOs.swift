import FirebaseFirestore
import Foundation

// MARK: - Firestore DTOs (Isolated from Domain Models — Spec Section 8.5)
// Uses native `FirebaseFirestore` only (NEVER `FirebaseFirestoreSwift`).

public struct UserProfileDTO: Codable {
    @DocumentID public var id: String?
    public var displayName: String
    public var email: String
    public var role: String?
    public var providerId: String?
    public var consentVersion: String
    public var selectedCityId: String
    public var selectedZoneId: String?
    public var phoneNumber: String?
    public var avatarPresetId: String?
    public var pickupBio: String?
    public var personalAllergens: [String]?
    public var identityStatus: String?
    public var identityFullName: String?
    public var identityDocumentType: String?
    public var identityMaskedNumber: String?
    public var identityPhoneVerified: Bool?
    public var identitySelfieSubmitted: Bool?
    public var identityMemberCode: String?
    public var identitySubmittedAt: Timestamp?
    public var identityVerifiedAt: Timestamp?
    public var createdAt: Timestamp?
    public var updatedAt: Timestamp?
}

public struct ProviderProfileDTO: Codable {
    @DocumentID public var id: String?
    public var ownerUid: String
    public var name: String
    public var contactName: String?
    public var phone: String
    public var cityId: String
    public var zoneId: String
    public var pickupAddress: String
    public var pickupInstructions: String?
    public var openingHours: String?
    public var geoPoint: GeoPoint?
    public var geohash: String?
    public var activeListingCount: Int?
    public var minOfferPriceSatang: Int?
    public var coverImagePath: String?
    public var verificationStatus: String
    public var verificationNotes: String?
    public var approvedAt: Timestamp?
    public var createdAt: Timestamp?
}

public struct FoodListingDTO: Codable {
    @DocumentID public var id: String?
    public var providerId: String
    public var providerOwnerUid: String
    public var providerName: String?
    public var cityId: String
    public var zoneId: String
    public var pickupAddress: String?
    public var pickupInstructions: String?
    public var geoPoint: GeoPoint?
    public var geohash: String?
    public var title: String
    public var description: String
    public var category: String
    public var imagePaths: [String]
    public var priceMode: String
    public var originalPriceSatang: Int?
    public var offerPriceSatang: Int
    public var totalQuantity: Int
    public var availableQuantity: Int
    public var pickedUpQuantity: Int?
    public var preparedAt: Timestamp
    public var pickupStartAt: Timestamp
    public var pickupEndAt: Timestamp
    public var storageMethod: String
    public var storageAttestation: Bool?
    public var allergenDisclosure: [String]
    public var allergenUnknown: Bool
    public var status: String
    public var createdAt: Timestamp?
}

public struct ReservationDTO: Codable {
    @DocumentID public var id: String?
    public var referenceCode: String
    public var listingId: String
    public var listingTitle: String
    public var providerId: String
    public var providerOwnerUid: String
    public var providerName: String
    public var pickupAddress: String
    public var pickupInstructions: String?
    public var seekerUid: String
    public var quantity: Int
    public var status: String
    public var priceMode: String
    public var amountDueSatang: Int
    public var pickupStartAt: Timestamp
    public var pickupEndAt: Timestamp
    public var requestId: String
    public var cancellationReason: String?
    public var stockReturned: Bool?
    public var createdAt: Timestamp?
    public var pickedUpAt: Timestamp?
    public var preparationStage: String?
    public var dinerArrivalStatus: String?
    public var dinerArrivalUpdatedAt: Timestamp?
}

public struct ImpactSummaryDTO: Codable {
    @DocumentID public var id: String?
    public var scope: String
    public var totalUnits: Int
    public var freeUnits: Int
    public var discountedUnits: Int
    public var completedPickups: Int
    public var activeProvidersCount: Int?
}

public struct SafetyReportDTO: Codable {
    @DocumentID public var id: String?
    public var reporterUid: String
    public var targetType: String
    public var targetId: String
    public var reason: String
    public var description: String
    public var status: String
    public var createdAt: Timestamp?
}
