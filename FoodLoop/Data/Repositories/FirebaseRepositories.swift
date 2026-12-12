import FirebaseAuth
import FirebaseFirestore
import FirebaseFunctions
import FirebaseStorage
import Foundation

/// Keychain-backed vault for raw single-use pickup tokens returned by `createReservation`.
/// Tokens are NEVER stored in plaintext in Firestore or UserDefaults (Spec Section 10.2).
public actor LocalPickupTokenVault {
    private let keychain: PickupTokenKeychainStore
    private var tokens: [String: String] = [:]

    public init(keychain: PickupTokenKeychainStore = .shared) {
        self.keychain = keychain
    }

    public func store(token: String, for reservationId: String, userId: String? = nil) {
        tokens[reservationId] = token
        keychain.save(token: token, for: reservationId, userId: userId)
    }

    public func token(for reservationId: String, userId: String? = nil) -> String? {
        if let cached = tokens[reservationId], !cached.isEmpty {
            return cached
        }
        if let persisted = keychain.token(for: reservationId, userId: userId) {
            tokens[reservationId] = persisted
            return persisted
        }
        return nil
    }

    public func clearAll() {
        tokens.removeAll()
        keychain.clearAll()
    }
}

private func repoBilingual(_ th: String, _ en: String) -> String {
    FoodLoopLanguageManager.currentLanguageThreadSafe == .english ? en : th
}

/// Production Firebase Repository Suite.
/// Strictly defers accessing `Auth.auth()`, `Firestore.firestore()`, `Functions.functions()`,
/// and `Storage.storage()` until after `FirebaseApp.configure()` has run.
public final class FirebaseRepositoryContainer:
    AuthRepository,
    ProviderRepository,
    ListingRepository,
    ReservationRepository,
    ImpactRepository,
    ReportRepository,
    @unchecked Sendable
{
    private let tokenVault = LocalPickupTokenVault()

    private var auth: Auth { Auth.auth() }
    private var db: Firestore { Firestore.firestore() }
    private var functions: Functions { Functions.functions(region: "asia-southeast1") }
    private var storage: Storage { Storage.storage() }

    public init() {}

    // MARK: - AuthRepository

    public func currentUser() async -> UserProfile? {
        guard let fbUser = auth.currentUser else { return nil }
        return await loadUserProfile(for: fbUser)
    }

    public func signIn(email: String, password: String) async throws -> UserProfile {
        do {
            let result = try await auth.signIn(withEmail: email, password: password)
            return await loadUserProfile(for: result.user)
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }

    public func signUp(
        displayName: String,
        email: String,
        password: String,
        consentVersion: String
    ) async throws -> UserProfile {
        do {
            let result = try await auth.createUser(withEmail: email, password: password)
            let uid = result.user.uid
            let payload: [String: Any] = [
                "displayName": displayName.trimmingCharacters(in: .whitespacesAndNewlines),
                "email": email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                "consentVersion": consentVersion,
                "selectedCityId": PilotCity.bangkok.id,
                "selectedZoneId": NSNull(),
                "createdAt": FieldValue.serverTimestamp(),
                "updatedAt": FieldValue.serverTimestamp()
            ]
            try await db.collection("users").document(uid).setData(payload)
            return UserProfile(
                id: uid,
                displayName: displayName,
                email: email,
                role: .seeker,
                consentVersion: consentVersion,
                selectedCityId: PilotCity.bangkok.id
            )
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }

    public func signInWithSocialProvider(
        provider: SocialAuthProvider,
        displayName: String,
        email: String,
        preferMerchantWorkspace: Bool,
        consentVersion: String
    ) async throws -> UserProfile {
        do {
            let outcome: FederatedAuthOutcome
            switch provider {
            case .apple:
                outcome = try await FirebaseSocialAuthCoordinator.shared.signInWithApple()
            case .google:
                outcome = try await FirebaseSocialAuthCoordinator.shared.signInWithGoogle()
            case .line:
                let isEn = FoodLoopLanguageManager.currentLanguageThreadSafe == .english
                throw FoodLoopError.invalidInput(
                    isEn
                        ? "LINE Login requires enabling the OpenID Connect provider (oidc.line) in Firebase Console."
                        : "การเข้าสู่ระบบด้วย LINE บนระบบจริงต้องเปิดใช้งาน OpenID Connect (oidc.line) ใน Firebase Console"
                )
            }

            guard let fbUser = auth.currentUser else {
                throw FoodLoopError.unauthenticated
            }

            // Ensure Firestore `users/{uid}` document exists (strictly client-allowed fields per firestore.rules).
            let userDocRef = db.collection("users").document(fbUser.uid)
            let snapshot = try? await userDocRef.getDocument()
            if snapshot?.exists != true {
                let resolvedName = [outcome.displayName, fbUser.displayName, displayName]
                    .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .first { !$0.isEmpty } ?? "ผู้ใช้งาน FoodLoop"
                let resolvedEmail = [outcome.email, fbUser.email, email]
                    .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                    .first { !$0.isEmpty } ?? "\(fbUser.uid)@privaterelay.foodloop.app"

                let payload: [String: Any] = [
                    "displayName": String(resolvedName.prefix(100)),
                    "email": resolvedEmail,
                    "consentVersion": consentVersion,
                    "selectedCityId": PilotCity.bangkok.id,
                    "selectedZoneId": NSNull(),
                    "createdAt": FieldValue.serverTimestamp(),
                    "updatedAt": FieldValue.serverTimestamp()
                ]
                try? await userDocRef.setData(payload)
            }

            return await loadUserProfile(for: fbUser)
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }

    public func changePassword(currentPassword: String, newPassword: String) async throws {
        guard let fbUser = auth.currentUser, let email = fbUser.email else {
            throw FoodLoopError.unauthenticated
        }
        guard newPassword.count >= 6 else {
            throw FoodLoopError.invalidInput(repoBilingual("รหัสผ่านใหม่ต้องมีอย่างน้อย 6 ตัวอักษร", "New password must be at least 6 characters."))
        }
        do {
            let credential = EmailAuthProvider.credential(withEmail: email, password: currentPassword)
            _ = try await fbUser.reauthenticate(with: credential)
            try await fbUser.updatePassword(to: newPassword)
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }

    public func signOut() async throws {
        do {
            try auth.signOut()
            await tokenVault.clearAll()
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }

    public func deleteAccount(reason: String?) async throws {
        guard auth.currentUser != nil else {
            throw FoodLoopError.unauthenticated
        }
        do {
            let trimmedReason = reason?.trimmingCharacters(in: .whitespacesAndNewlines)
            let payload: [String: Any] = [
                "reason": (trimmedReason?.isEmpty == false) ? (trimmedReason ?? "user_requested") : "user_requested"
            ]
            _ = try await functions.httpsCallable("deleteMyAccount").call(payload)
            try? auth.signOut()
            await tokenVault.clearAll()
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }

    public func updatePreferences(cityId: String, zoneId: String?) async throws -> UserProfile {
        guard let fbUser = auth.currentUser else { throw FoodLoopError.unauthenticated }
        do {
            let payload: [String: Any] = [
                "selectedCityId": cityId,
                "selectedZoneId": zoneId ?? NSNull(),
                "updatedAt": FieldValue.serverTimestamp()
            ]
            try await db.collection("users").document(fbUser.uid).updateData(payload)
            return await loadUserProfile(for: fbUser)
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }

    public func updateSeekerProfile(_ input: UpdateSeekerProfileInput) async throws -> UserProfile {
        guard let fbUser = auth.currentUser else { throw FoodLoopError.unauthenticated }
        let trimmedName = input.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedName.count >= 2, trimmedName.count <= 100 else {
            throw FoodLoopError.invalidInput(repoBilingual("กรุณากรอกชื่อแสดงผลระหว่าง 2 – 100 ตัวอักษร", "Display name must be between 2 and 100 characters."))
        }
        do {
            let trimmedPhone = input.phoneNumber?.trimmingCharacters(in: .whitespacesAndNewlines)
            let trimmedBio = input.pickupBio?.trimmingCharacters(in: .whitespacesAndNewlines)
            let payload: [String: Any] = [
                "displayName": trimmedName,
                "phoneNumber": (trimmedPhone?.isEmpty == false) ? (trimmedPhone as Any) : NSNull(),
                "avatarPresetId": input.avatarPresetId,
                "pickupBio": (trimmedBio?.isEmpty == false) ? String((trimmedBio ?? "").prefix(140)) : NSNull(),
                "personalAllergens": Array(Set(input.personalAllergens)).sorted(),
                "selectedCityId": input.selectedCityId,
                "selectedZoneId": input.selectedZoneId ?? NSNull(),
                "updatedAt": FieldValue.serverTimestamp()
            ]
            try await db.collection("users").document(fbUser.uid).updateData(payload)
            return await loadUserProfile(for: fbUser)
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }

    public func submitIdentityVerification(_ input: SubmitIdentityVerificationInput) async throws -> UserProfile {
        guard let fbUser = auth.currentUser else { throw FoodLoopError.unauthenticated }
        let lastFour = String(input.documentLastFourDigits.filter(\.isNumber).suffix(4))
        guard lastFour.count == 4, input.phoneOTPVerified, input.acceptedPDPAConsent else {
            throw FoodLoopError.invalidInput(repoBilingual("กรุณากรอกข้อมูลยืนยันตัวตนให้ครบถ้วน", "Please complete all identity verification fields."))
        }
        do {
            var payload: [String: Any] = [
                "legalFullName": input.legalFullName.trimmingCharacters(in: .whitespacesAndNewlines),
                "phoneNumber": input.phoneNumber.trimmingCharacters(in: .whitespacesAndNewlines),
                "documentType": input.documentType.rawValue,
                "documentLastFourDigits": lastFour,
                "selfieAttached": input.selfieAttached,
                "acceptedPDPAConsent": input.acceptedPDPAConsent
            ]
            if let allergens = input.personalAllergens {
                let cleaned = Array(Set(allergens.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty })).sorted()
                payload["personalAllergens"] = cleaned
                try? await db.collection("users").document(fbUser.uid).setData(
                    [
                        "personalAllergens": cleaned,
                        "updatedAt": FieldValue.serverTimestamp()
                    ],
                    merge: true
                )
            }
            _ = try await functions.httpsCallable("submitSeekerIdentityVerification").call(payload)
            return await loadUserProfile(for: fbUser)
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }

    private func loadUserProfile(for fbUser: FirebaseAuth.User) async -> UserProfile {
        let tokenResult = try? await fbUser.getIDTokenResult(forcingRefresh: false)
        let claimRole = (tokenResult?.claims["role"] as? String).flatMap(UserRole.init(rawValue:)) ?? .seeker
        let claimProviderId = tokenResult?.claims["providerId"] as? String

        if let doc = try? await db.collection("users").document(fbUser.uid).getDocument(),
           let dto = try? doc.data(as: UserProfileDTO.self)
        {
            var profile = DomainMappers.toDomain(dto, fallbackUid: fbUser.uid)
            profile.role = claimRole
            if let claimProviderId { profile.providerId = claimProviderId }
            return profile
        }

        return UserProfile(
            id: fbUser.uid,
            displayName: fbUser.displayName ?? fbUser.email?.components(separatedBy: "@").first ?? "ผู้ใช้งาน FoodLoop",
            email: fbUser.email ?? "",
            role: claimRole,
            providerId: claimProviderId
        )
    }

    // MARK: - ProviderRepository

    public func fetchApprovedProviders(cityId: String) async throws -> [ProviderProfile] {
        do {
            let snap = try await db.collection("providers")
                .whereField("cityId", isEqualTo: cityId)
                .whereField("verificationStatus", isEqualTo: VerificationStatus.approved.rawValue)
                .limit(to: 100)
                .getDocuments()
            return snap.documents.compactMap { doc in
                (try? doc.data(as: ProviderProfileDTO.self)).flatMap(DomainMappers.toDomain)
            }
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }

    public func fetchMyProvider(ownerUid: String) async throws -> ProviderProfile? {
        do {
            let snap = try await db.collection("providers")
                .whereField("ownerUid", isEqualTo: ownerUid)
                .limit(to: 1)
                .getDocuments()
            guard let doc = snap.documents.first else { return nil }
            let dto = try doc.data(as: ProviderProfileDTO.self)
            return DomainMappers.toDomain(dto)
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }

    public func fetchAllProvidersForAdmin() async throws -> [ProviderProfile] {
        do {
            let snap = try await db.collection("providers")
                .limit(to: 100)
                .getDocuments()
            return snap.documents.compactMap { doc in
                (try? doc.data(as: ProviderProfileDTO.self)).flatMap(DomainMappers.toDomain)
            }
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }

    public func submitApplication(_ input: ProviderApplicationInput) async throws -> ProviderProfile {
        let payload: [String: Any] = [
            "name": input.name,
            "contactName": input.contactName,
            "phone": input.phone,
            "cityId": input.cityId,
            "zoneId": input.zoneId,
            "pickupAddress": input.pickupAddress,
            "pickupInstructions": input.pickupInstructions,
            "openingHours": input.openingHours,
            "geoPoint": [
                "latitude": input.coordinate.latitude,
                "longitude": input.coordinate.longitude
            ]
        ]
        do {
            let result = try await functions.httpsCallable("submitProviderApplication").call(payload)
            guard let dict = result.data as? [String: Any], let id = dict["id"] as? String else {
                throw FoodLoopError.unexpected("ไม่สามารถอ่านข้อมูลใบสมัครร้านค้าได้")
            }
            let snap = try await db.collection("providers").document(id).getDocument()
            let dto = try snap.data(as: ProviderProfileDTO.self)
            guard let provider = DomainMappers.toDomain(dto) else {
                throw FoodLoopError.unexpected("ข้อมูลร้านค้าไม่สมบูรณ์")
            }
            return provider
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }

    public func updateStoreProfile(
        providerId: String,
        name: String,
        phone: String,
        pickupAddress: String,
        pickupInstructions: String,
        openingHours: String
    ) async throws -> ProviderProfile {
        do {
            try await db.collection("providers").document(providerId).updateData([
                "name": name,
                "phone": phone,
                "pickupAddress": pickupAddress,
                "pickupInstructions": pickupInstructions,
                "openingHours": openingHours,
                "updatedAt": FieldValue.serverTimestamp()
            ])
            let snap = try await db.collection("providers").document(providerId).getDocument()
            let dto = try snap.data(as: ProviderProfileDTO.self)
            guard let provider = DomainMappers.toDomain(dto) else {
                throw FoodLoopError.notFound("ไม่พบข้อมูลร้านค้า")
            }
            return provider
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }

    public func approveProvider(
        providerId: String,
        decision: VerificationStatus,
        reason: String
    ) async throws -> ProviderProfile {
        do {
            _ = try await functions.httpsCallable("approveProvider").call([
                "providerId": providerId,
                "decision": decision.rawValue,
                "reason": reason
            ])
            let snap = try await db.collection("providers").document(providerId).getDocument()
            let dto = try snap.data(as: ProviderProfileDTO.self)
            guard let provider = DomainMappers.toDomain(dto) else {
                throw FoodLoopError.notFound("ไม่พบข้อมูลร้านค้า")
            }
            return provider
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }

    // MARK: - ListingRepository

    public func observeListings(filter: ListingFilter) -> AsyncThrowingStream<[FoodListing], Error> {
        AsyncThrowingStream { continuation in
            var query: Query = db.collection("foodListings")
                .whereField("cityId", isEqualTo: filter.cityId)
                .whereField("status", isEqualTo: ListingStatus.published.rawValue)
                .whereField("pickupEndAt", isGreaterThan: Timestamp(date: Date()))

            if let zoneId = filter.zoneId {
                query = query.whereField("zoneId", isEqualTo: zoneId)
            }
            if let priceMode = filter.priceMode {
                query = query.whereField("priceMode", isEqualTo: priceMode.rawValue)
            }

            query = query
                .order(by: "pickupEndAt", descending: false)
                .limit(to: 50)

            let listener = query.addSnapshotListener { snapshot, error in
                if let error {
                    continuation.yield(with: .failure(FirebaseBootstrap.mapError(error)))
                    return
                }
                let listings = snapshot?.documents.compactMap { doc in
                    (try? doc.data(as: FoodListingDTO.self)).flatMap(DomainMappers.toDomain)
                } ?? []
                continuation.yield(listings)
            }

            continuation.onTermination = { _ in
                listener.remove()
            }
        }
    }

    public func fetchListingsPage(filter: ListingFilter, limit: Int, cursor: String?) async throws -> ListingPage {
        let clampedLimit = min(max(1, limit), 50)
        do {
            var query: Query = db.collection("foodListings")
                .whereField("cityId", isEqualTo: filter.cityId)
                .whereField("status", isEqualTo: ListingStatus.published.rawValue)
                .whereField("pickupEndAt", isGreaterThan: Timestamp(date: Date()))

            if let zoneId = filter.zoneId {
                query = query.whereField("zoneId", isEqualTo: zoneId)
            }
            if let priceMode = filter.priceMode {
                query = query.whereField("priceMode", isEqualTo: priceMode.rawValue)
            }

            query = query.order(by: "pickupEndAt", descending: false)

            if let cursor, !cursor.isEmpty {
                let cursorDoc = try await db.collection("foodListings").document(cursor).getDocument()
                if cursorDoc.exists {
                    query = query.start(afterDocument: cursorDoc)
                }
            }

            let snap = try await query.limit(to: clampedLimit + 1).getDocuments()
            let hasMore = snap.documents.count > clampedLimit
            let pageDocs = hasMore ? Array(snap.documents.prefix(clampedLimit)) : snap.documents
            let items = pageDocs.compactMap { doc in
                (try? doc.data(as: FoodListingDTO.self)).flatMap(DomainMappers.toDomain)
            }
            return ListingPage(
                items: items,
                nextCursor: hasMore ? pageDocs.last?.documentID : nil,
                hasMore: hasMore
            )
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }

    public func fetchNearbyListings(center: GeoCoordinate, radiusMeters: Double, limit: Int) async throws -> [FoodListing] {
        let bounds = GeohashEncoder.queryBounds(
            centerLatitude: center.latitude,
            centerLongitude: center.longitude,
            radiusMeters: radiusMeters
        )
        let perBoundLimit = max(10, limit)
        let now = Date()

        do {
            var uniqueById: [String: FoodListing] = [:]
            try await withThrowingTaskGroup(of: [FoodListing].self) { group in
                for bound in bounds {
                    group.addTask { [db] in
                        let snap = try await db.collection("foodListings")
                            .whereField("cityId", isEqualTo: PilotCity.bangkok.id)
                            .whereField("status", isEqualTo: ListingStatus.published.rawValue)
                            .order(by: "geohash")
                            .start(at: [bound.start])
                            .end(at: [bound.end])
                            .limit(to: perBoundLimit)
                            .getDocuments()
                        return snap.documents.compactMap { doc in
                            (try? doc.data(as: FoodListingDTO.self)).flatMap(DomainMappers.toDomain)
                        }
                    }
                }
                for try await batch in group {
                    for item in batch where item.isBookable(at: now) {
                        uniqueById[item.id] = item
                    }
                }
            }

            return uniqueById.values
                .filter { center.distanceMeters(to: $0.coordinate) <= radiusMeters }
                .sorted { center.distanceMeters(to: $0.coordinate) < center.distanceMeters(to: $1.coordinate) }
                .prefix(limit)
                .map { $0 }
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }

    public func observeProviderListings(ownerUid: String) -> AsyncThrowingStream<[FoodListing], Error> {
        AsyncThrowingStream { continuation in
            let query = db.collection("foodListings")
                .whereField("providerOwnerUid", isEqualTo: ownerUid)
                .order(by: "createdAt", descending: true)
                .limit(to: 50)

            let listener = query.addSnapshotListener { snapshot, error in
                if let error {
                    continuation.yield(with: .failure(FirebaseBootstrap.mapError(error)))
                    return
                }
                let listings = snapshot?.documents.compactMap { doc in
                    (try? doc.data(as: FoodListingDTO.self)).flatMap(DomainMappers.toDomain)
                } ?? []
                continuation.yield(listings)
            }

            continuation.onTermination = { _ in
                listener.remove()
            }
        }
    }

    public func observeListing(id: String) -> AsyncThrowingStream<FoodListing, Error> {
        AsyncThrowingStream { continuation in
            let listener = db.collection("foodListings").document(id).addSnapshotListener { snapshot, error in
                if let error {
                    continuation.yield(with: .failure(FirebaseBootstrap.mapError(error)))
                    return
                }
                guard let snapshot, snapshot.exists else { return }
                if let dto = try? snapshot.data(as: FoodListingDTO.self),
                   let listing = DomainMappers.toDomain(dto)
                {
                    continuation.yield(listing)
                }
            }
            continuation.onTermination = { _ in
                listener.remove()
            }
        }
    }

    public func fetchListing(id: String) async throws -> FoodListing {
        do {
            let doc = try await db.collection("foodListings").document(id).getDocument()
            let dto = try doc.data(as: FoodListingDTO.self)
            guard let listing = DomainMappers.toDomain(dto) else {
                throw FoodLoopError.notFound(repoBilingual("ไม่พบรายการอาหารนี้", "This food listing could not be found."))
            }
            return listing
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }

    public func uploadListingPhoto(ownerUid: String, jpegData: Data) async throws -> String {
        let listingKey = UUID().uuidString.lowercased()
        let path = "listings/\(ownerUid)/\(listingKey)/photo.jpg"
        let ref = storage.reference(withPath: path)
        let metadata = StorageMetadata()
        metadata.contentType = "image/jpeg"
        do {
            _ = try await ref.putDataAsync(jpegData, metadata: metadata)
            let url = try await ref.downloadURL()
            return url.absoluteString
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }

    public func publishListing(_ input: CreateListingInput) async throws -> FoodListing {
        var payload: [String: Any] = [
            "providerId": input.providerId,
            "title": input.title,
            "description": input.description,
            "category": input.category.rawValue,
            "imagePaths": input.imagePaths,
            "priceMode": input.priceMode.rawValue,
            "offerPriceSatang": input.offerPriceSatang,
            "totalQuantity": input.totalQuantity,
            "preparedAt": Int64(input.preparedAt.timeIntervalSince1970 * 1000),
            "pickupStartAt": Int64(input.pickupStartAt.timeIntervalSince1970 * 1000),
            "pickupEndAt": Int64(input.pickupEndAt.timeIntervalSince1970 * 1000),
            "storageMethod": input.storageMethod.rawValue,
            "storageAttestation": input.storageAttestation,
            "allergenDisclosure": input.allergenDisclosure,
            "allergenUnknown": input.allergenUnknown
        ]
        if let original = input.originalPriceSatang {
            payload["originalPriceSatang"] = original
        } else {
            payload["originalPriceSatang"] = NSNull()
        }

        do {
            let result = try await functions.httpsCallable("publishListing").call(payload)
            guard let dict = result.data as? [String: Any], let id = dict["id"] as? String else {
                throw FoodLoopError.unexpected(repoBilingual("ไม่สามารถสร้างรายการอาหารได้", "Unable to publish the food listing."))
            }
            return try await fetchListing(id: id)
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }

    public func updateListing(
        id: String,
        totalQuantity: Int?,
        status: ListingStatus?,
        reason: String?
    ) async throws -> FoodListing {
        try await updateListing(
            id: id,
            totalQuantity: totalQuantity,
            status: status,
            offerPriceSatang: nil,
            pickupEndAt: nil,
            reason: reason
        )
    }

    public func updateListing(
        id: String,
        totalQuantity: Int?,
        status: ListingStatus?,
        offerPriceSatang: Int?,
        pickupEndAt: Date?,
        reason: String?
    ) async throws -> FoodListing {
        var payload: [String: Any] = ["listingId": id]
        if let totalQuantity { payload["totalQuantity"] = totalQuantity }
        if let status { payload["status"] = status.rawValue }
        if let offerPriceSatang { payload["offerPriceSatang"] = offerPriceSatang }
        if let pickupEndAt { payload["pickupEndAt"] = Int64(pickupEndAt.timeIntervalSince1970 * 1000) }
        if let reason { payload["reason"] = reason }
        do {
            _ = try await functions.httpsCallable("updateListing").call(payload)
            return try await fetchListing(id: id)
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }

    // MARK: - ReservationRepository

    public func createReservation(
        listingId: String,
        quantity: Int,
        requestId: String
    ) async throws -> PickupPass {
        try await createReservation(
            listingId: listingId,
            quantity: quantity,
            requestId: requestId,
            couponCode: nil,
            paymentIntentId: nil
        )
    }

    public func createReservation(
        listingId: String,
        quantity: Int,
        requestId: String,
        couponCode: String?,
        paymentIntentId: String?
    ) async throws -> PickupPass {
        do {
            var payload: [String: Any] = [
                "listingId": listingId,
                "quantity": quantity,
                "requestId": requestId
            ]
            if let code = couponCode?.trimmingCharacters(in: .whitespacesAndNewlines), !code.isEmpty {
                payload["couponCode"] = code.uppercased()
            }
            if let intentId = paymentIntentId?.trimmingCharacters(in: .whitespacesAndNewlines), !intentId.isEmpty {
                payload["paymentIntentId"] = intentId
            }

            let result = try await functions.httpsCallable("createReservation").call(payload)
            guard let dict = result.data as? [String: Any],
                  let resDict = dict["reservation"] as? [String: Any],
                  let rawToken = dict["rawPickupToken"] as? String,
                  let resId = resDict["id"] as? String
            else {
                throw FoodLoopError.unexpected(repoBilingual("ไม่สามารถสร้างรายการจองได้", "Unable to create your reservation."))
            }

            let isReplay = (dict["idempotentReplay"] as? Bool) ?? false
            let doc = try await db.collection("reservations").document(resId).getDocument()
            let dto = try doc.data(as: ReservationDTO.self)
            guard let reservation = DomainMappers.toDomain(dto) else {
                throw FoodLoopError.unexpected(repoBilingual("ข้อมูลการจองไม่สมบูรณ์", "Reservation record is incomplete."))
            }
            await tokenVault.store(token: rawToken, for: reservation.id, userId: auth.currentUser?.uid)
            return PickupPass(reservation: reservation, rawPickupToken: rawToken, isIdempotentReplay: isReplay)
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }

    public func updateReservationPrepStage(
        reservationId: String,
        stageKey: String,
        note: String?
    ) async throws {
        var payload: [String: Any] = [
            "reservationId": reservationId,
            "stage": stageKey
        ]
        if let note, !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            payload["note"] = note
        }
        do {
            _ = try await functions.httpsCallable("updateReservationPrepStage").call(payload)
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }

    public func sendDinerArrivalPing(
        reservationId: String,
        status: DinerArrivalStatus
    ) async throws -> Reservation {
        do {
            _ = try await functions.httpsCallable("sendDinerArrivalPing").call([
                "reservationId": reservationId,
                "status": status.rawValue
            ])
            let doc = try await db.collection("reservations").document(reservationId).getDocument()
            let dto = try doc.data(as: ReservationDTO.self)
            guard let reservation = DomainMappers.toDomain(dto) else {
                throw FoodLoopError.notFound(repoBilingual("ไม่พบข้อมูลการจอง", "Reservation could not be found."))
            }
            return reservation
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }

    public func submitPickupRating(
        reservationId: String,
        stars: Int,
        tags: [String]
    ) async throws {
        do {
            _ = try await functions.httpsCallable("submitPickupRating").call([
                "reservationId": reservationId,
                "stars": stars,
                "tags": tags
            ])
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }

    public func createPromptPayCheckoutIntent(
        listingId: String,
        quantity: Int,
        couponCode: String?
    ) async throws -> ServerPromptPayIntent? {
        var payload: [String: Any] = [
            "listingId": listingId,
            "quantity": quantity
        ]
        if let code = couponCode?.trimmingCharacters(in: .whitespacesAndNewlines), !code.isEmpty {
            payload["couponCode"] = code.uppercased()
        }
        do {
            let result = try await functions.httpsCallable("createPromptPayCheckoutIntent").call(payload)
            guard let dict = result.data as? [String: Any],
                  let id = dict["id"] as? String,
                  let referenceCode = dict["referenceCode"] as? String,
                  let payable = dict["payableAmountSatang"] as? Int
            else {
                throw FoodLoopError.unexpected(repoBilingual("ไม่สามารถสร้างรายการพร้อมเพย์ได้", "Unable to initialize PromptPay checkout."))
            }
            let discount = (dict["discountSatang"] as? Int) ?? 0
            let appliedCode = dict["appliedCouponCode"] as? String
            let expiresMs = (dict["expiresAt"] as? Double) ?? (Date().addingTimeInterval(15 * 60).timeIntervalSince1970 * 1000)
            return ServerPromptPayIntent(
                id: id,
                referenceCode: referenceCode,
                payableAmountSatang: payable,
                discountSatang: discount,
                appliedCouponCode: appliedCode,
                expiresAt: Date(timeIntervalSince1970: expiresMs / 1000.0)
            )
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }

    public func cancelReservation(id: String, reason: String, requestId: String) async throws -> Reservation {
        do {
            _ = try await functions.httpsCallable("cancelReservation").call([
                "reservationId": id,
                "reason": reason,
                "requestId": requestId
            ])
            let doc = try await db.collection("reservations").document(id).getDocument()
            let dto = try doc.data(as: ReservationDTO.self)
            guard let reservation = DomainMappers.toDomain(dto) else {
                throw FoodLoopError.notFound(repoBilingual("ไม่พบข้อมูลการจอง", "Reservation could not be found."))
            }
            return reservation
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }

    public func observeReservation(id: String) -> AsyncThrowingStream<Reservation, Error> {
        AsyncThrowingStream { continuation in
            let listener = db.collection("reservations").document(id).addSnapshotListener { snapshot, error in
                if let error {
                    continuation.yield(with: .failure(FirebaseBootstrap.mapError(error)))
                    return
                }
                guard let snapshot, snapshot.exists else { return }
                if let dto = try? snapshot.data(as: ReservationDTO.self),
                   let reservation = DomainMappers.toDomain(dto)
                {
                    continuation.yield(reservation)
                }
            }
            continuation.onTermination = { _ in
                listener.remove()
            }
        }
    }

    public func observeMyReservations(seekerUid: String) -> AsyncThrowingStream<[Reservation], Error> {
        AsyncThrowingStream { continuation in
            let query = db.collection("reservations")
                .whereField("seekerUid", isEqualTo: seekerUid)
                .order(by: "createdAt", descending: true)
                .limit(to: 50)

            let listener = query.addSnapshotListener { snapshot, error in
                if let error {
                    continuation.yield(with: .failure(FirebaseBootstrap.mapError(error)))
                    return
                }
                let items = snapshot?.documents.compactMap { doc in
                    (try? doc.data(as: ReservationDTO.self)).flatMap(DomainMappers.toDomain)
                } ?? []
                continuation.yield(items)
            }

            continuation.onTermination = { _ in
                listener.remove()
            }
        }
    }

    public func observeProviderReservations(ownerUid: String) -> AsyncThrowingStream<[Reservation], Error> {
        AsyncThrowingStream { continuation in
            let query = db.collection("reservations")
                .whereField("providerOwnerUid", isEqualTo: ownerUid)
                .order(by: "pickupStartAt", descending: false)
                .limit(to: 100)

            let listener = query.addSnapshotListener { snapshot, error in
                if let error {
                    continuation.yield(with: .failure(FirebaseBootstrap.mapError(error)))
                    return
                }
                let items = snapshot?.documents.compactMap { doc in
                    (try? doc.data(as: ReservationDTO.self)).flatMap(DomainMappers.toDomain)
                } ?? []
                continuation.yield(items)
            }

            continuation.onTermination = { _ in
                listener.remove()
            }
        }
    }

    public func completePickup(rawToken: String?, referenceCode: String?) async throws -> PickupVerificationResult {
        var payload: [String: Any] = [:]
        if let rawToken { payload["rawToken"] = rawToken }
        if let referenceCode { payload["referenceCode"] = referenceCode }

        do {
            let result = try await functions.httpsCallable("completePickup").call(payload)
            guard let dict = result.data as? [String: Any],
                  let outcomeStr = dict["outcome"] as? String,
                  let outcome = PickupVerificationOutcome(rawValue: outcomeStr),
                  let message = dict["message"] as? String
            else {
                throw FoodLoopError.unexpected(repoBilingual("ไม่สามารถตรวจสอบผลการสแกน QR ได้", "Unable to verify the scanned pickup QR."))
            }

            var receipt: PickupReceipt? = nil
            if let r = dict["receipt"] as? [String: Any],
               let resId = r["reservationId"] as? String,
               let refCode = r["referenceCode"] as? String,
               let title = r["listingTitle"] as? String,
               let qty = r["quantity"] as? Int,
               let modeRaw = r["priceMode"] as? String,
               let mode = PriceMode(rawValue: modeRaw),
               let amount = r["amountDueSatang"] as? Int
            {
                let tsMs = (r["pickedUpAt"] as? Double) ?? Date().timeIntervalSince1970 * 1000
                receipt = PickupReceipt(
                    reservationId: resId,
                    referenceCode: refCode,
                    listingTitle: title,
                    quantity: qty,
                    priceMode: mode,
                    amountDueSatang: amount,
                    pickedUpAt: Date(timeIntervalSince1970: tsMs / 1000.0)
                )
            }

            return PickupVerificationResult(outcome: outcome, message: message, receipt: receipt)
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }

    public func cachedPickupToken(for reservationId: String) async -> String? {
        await tokenVault.token(for: reservationId, userId: auth.currentUser?.uid)
    }

    // MARK: - ImpactRepository

    public func fetchCityImpact(cityId: String) async throws -> ImpactSummary {
        try await fetchImpactDoc(id: "city_\(cityId)", scope: "city")
    }

    public func fetchProviderImpact(providerId: String) async throws -> ImpactSummary {
        try await fetchImpactDoc(id: "provider_\(providerId)", scope: "provider")
    }

    public func fetchSeekerImpact(seekerUid: String) async throws -> ImpactSummary {
        try await fetchImpactDoc(id: "seeker_\(seekerUid)", scope: "seeker")
    }

    private func fetchImpactDoc(id: String, scope: String) async throws -> ImpactSummary {
        do {
            let doc = try await db.collection("impactSummaries").document(id).getDocument()
            guard doc.exists, let dto = try? doc.data(as: ImpactSummaryDTO.self) else {
                return ImpactSummary(
                    id: id,
                    scope: scope,
                    totalUnits: 0,
                    freeUnits: 0,
                    discountedUnits: 0,
                    completedPickups: 0,
                    activeProvidersCount: 0,
                    weeklyUnits: []
                )
            }
            return ImpactSummary(
                id: id,
                scope: dto.scope,
                totalUnits: dto.totalUnits,
                freeUnits: dto.freeUnits,
                discountedUnits: dto.discountedUnits,
                completedPickups: dto.completedPickups,
                activeProvidersCount: dto.activeProvidersCount ?? 0,
                weeklyUnits: []
            )
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }

    // MARK: - ReportRepository

    public func submitReport(
        targetType: String,
        targetId: String,
        reason: String,
        description: String
    ) async throws -> SafetyReport {
        do {
            let result = try await functions.httpsCallable("reportListingOrProvider").call([
                "targetType": targetType,
                "targetId": targetId,
                "reason": reason,
                "description": description
            ])
            guard let dict = result.data as? [String: Any], let id = dict["id"] as? String else {
                throw FoodLoopError.unexpected(repoBilingual("ไม่สามารถส่งรายงานปัญหาได้", "Unable to submit your safety report."))
            }
            return SafetyReport(
                id: id,
                reporterUid: auth.currentUser?.uid ?? "",
                targetType: targetType,
                targetId: targetId,
                reason: reason,
                description: description,
                status: "open",
                createdAt: Date()
            )
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }

    public func fetchOpenReports() async throws -> [SafetyReport] {
        do {
            let snap = try await db.collection("reports")
                .whereField("status", isEqualTo: "open")
                .order(by: "createdAt", descending: true)
                .getDocuments()
            return snap.documents.compactMap { doc in
                (try? doc.data(as: SafetyReportDTO.self)).flatMap(DomainMappers.toDomain)
            }
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }

    public func pauseTarget(targetType: String, targetId: String, reason: String) async throws {
        do {
            _ = try await functions.httpsCallable("pauseProviderOrListing").call([
                "targetType": targetType,
                "targetId": targetId,
                "reason": reason
            ])
        } catch {
            throw FirebaseBootstrap.mapError(error)
        }
    }
}
