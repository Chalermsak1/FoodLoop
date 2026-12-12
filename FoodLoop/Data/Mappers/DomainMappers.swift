import FirebaseFirestore
import Foundation

public enum DomainMappers {
    public static func toDomain(_ dto: UserProfileDTO, fallbackUid: String) -> UserProfile {
        let identity = SeekerIdentityProfile(
            status: dto.identityStatus.flatMap(SeekerIdentityStatus.init(rawValue:)) ?? .unverified,
            verifiedFullName: dto.identityFullName,
            documentType: dto.identityDocumentType.flatMap(IdentityDocumentType.init(rawValue:)),
            maskedDocumentNumber: dto.identityMaskedNumber,
            phoneVerified: dto.identityPhoneVerified ?? false,
            selfieSubmitted: dto.identitySelfieSubmitted ?? false,
            memberBadgeCode: dto.identityMemberCode,
            submittedAt: dto.identitySubmittedAt?.dateValue(),
            verifiedAt: dto.identityVerifiedAt?.dateValue()
        )
        return UserProfile(
            id: dto.id ?? fallbackUid,
            displayName: dto.displayName,
            email: dto.email,
            role: UserRole(rawValue: dto.role ?? "seeker") ?? .seeker,
            providerId: dto.providerId,
            consentVersion: dto.consentVersion,
            selectedCityId: dto.selectedCityId,
            selectedZoneId: dto.selectedZoneId,
            phoneNumber: dto.phoneNumber,
            avatarPresetId: dto.avatarPresetId ?? SeekerAvatarPreset.leaf.rawValue,
            pickupBio: dto.pickupBio,
            personalAllergens: dto.personalAllergens ?? [],
            identity: identity,
            createdAt: dto.createdAt?.dateValue() ?? Date()
        )
    }

    public static func toDomain(_ dto: ProviderProfileDTO) -> ProviderProfile? {
        guard let id = dto.id else { return nil }
        return ProviderProfile(
            id: id,
            ownerUid: dto.ownerUid,
            name: dto.name,
            contactName: dto.contactName ?? "",
            phone: dto.phone,
            cityId: dto.cityId,
            zoneId: dto.zoneId,
            pickupAddress: dto.pickupAddress,
            pickupInstructions: dto.pickupInstructions ?? "",
            openingHours: dto.openingHours ?? "",
            coordinate: GeoCoordinate(
                latitude: dto.geoPoint?.latitude ?? 13.7465,
                longitude: dto.geoPoint?.longitude ?? 100.5347
            ),
            verificationStatus: VerificationStatus(rawValue: dto.verificationStatus) ?? .pending,
            verificationNotes: dto.verificationNotes,
            approvedAt: dto.approvedAt?.dateValue(),
            createdAt: dto.createdAt?.dateValue() ?? Date(),
            geohash: dto.geohash,
            activeListingCount: dto.activeListingCount,
            minOfferPriceSatang: dto.minOfferPriceSatang,
            coverImagePath: dto.coverImagePath
        )
    }

    public static func toDomain(_ dto: FoodListingDTO) -> FoodListing? {
        guard let id = dto.id else { return nil }
        return FoodListing(
            id: id,
            providerId: dto.providerId,
            providerOwnerUid: dto.providerOwnerUid,
            providerName: dto.providerName ?? "ร้านค้าพันธมิตร",
            cityId: dto.cityId,
            zoneId: dto.zoneId,
            pickupAddress: dto.pickupAddress ?? "",
            pickupInstructions: dto.pickupInstructions ?? "",
            coordinate: GeoCoordinate(
                latitude: dto.geoPoint?.latitude ?? 13.7465,
                longitude: dto.geoPoint?.longitude ?? 100.5347
            ),
            title: dto.title,
            description: dto.description,
            category: FoodCategory(rawValue: dto.category) ?? .cookedMeal,
            imagePaths: dto.imagePaths,
            priceMode: PriceMode(rawValue: dto.priceMode) ?? .discounted,
            originalPriceSatang: dto.originalPriceSatang,
            offerPriceSatang: dto.offerPriceSatang,
            totalQuantity: dto.totalQuantity,
            availableQuantity: dto.availableQuantity,
            pickedUpQuantity: dto.pickedUpQuantity ?? 0,
            preparedAt: dto.preparedAt.dateValue(),
            pickupStartAt: dto.pickupStartAt.dateValue(),
            pickupEndAt: dto.pickupEndAt.dateValue(),
            storageMethod: StorageMethod(rawValue: dto.storageMethod) ?? .ambientSealed,
            storageAttestation: dto.storageAttestation ?? true,
            allergenDisclosure: dto.allergenDisclosure,
            allergenUnknown: dto.allergenUnknown,
            status: ListingStatus(rawValue: dto.status) ?? .published,
            createdAt: dto.createdAt?.dateValue() ?? Date()
        )
    }

    public static func toDomain(_ dto: ReservationDTO) -> Reservation? {
        guard let id = dto.id else { return nil }
        return Reservation(
            id: id,
            referenceCode: dto.referenceCode,
            listingId: dto.listingId,
            listingTitle: dto.listingTitle,
            providerId: dto.providerId,
            providerOwnerUid: dto.providerOwnerUid,
            providerName: dto.providerName,
            pickupAddress: dto.pickupAddress,
            pickupInstructions: dto.pickupInstructions ?? "",
            seekerUid: dto.seekerUid,
            quantity: dto.quantity,
            status: ReservationStatus(rawValue: dto.status) ?? .confirmed,
            priceMode: PriceMode(rawValue: dto.priceMode) ?? .discounted,
            amountDueSatang: dto.amountDueSatang,
            pickupStartAt: dto.pickupStartAt.dateValue(),
            pickupEndAt: dto.pickupEndAt.dateValue(),
            requestId: dto.requestId,
            cancellationReason: dto.cancellationReason,
            stockReturned: dto.stockReturned ?? false,
            createdAt: dto.createdAt?.dateValue() ?? Date(),
            pickedUpAt: dto.pickedUpAt?.dateValue(),
            preparationStage: dto.preparationStage.flatMap(FoodPreparationStage.init(backendStageKey:)),
            dinerArrivalStatus: dto.dinerArrivalStatus.flatMap(DinerArrivalStatus.init(rawValue:)),
            dinerArrivalUpdatedAt: dto.dinerArrivalUpdatedAt?.dateValue()
        )
    }

    public static func toDomain(_ dto: SafetyReportDTO) -> SafetyReport? {
        guard let id = dto.id else { return nil }
        return SafetyReport(
            id: id,
            reporterUid: dto.reporterUid,
            targetType: dto.targetType,
            targetId: dto.targetId,
            reason: dto.reason,
            description: dto.description,
            status: dto.status,
            createdAt: dto.createdAt?.dateValue() ?? Date()
        )
    }
}
