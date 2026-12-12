@testable import FoodLoop
import MapKit
import UIKit
import XCTest

final class FoodLoopDomainTests: XCTestCase {
    func testSatangIntegerFormattingAndParsing() {
        XCTAssertEqual(THBFormatter.format(satang: 0), "฿0")
        XCTAssertEqual(THBFormatter.format(satang: 4500), "฿45")
        XCTAssertEqual(THBFormatter.format(satang: 3950), "฿39.50")

        XCTAssertEqual(THBFormatter.parseBahtStringToSatang("45"), 4500)
        XCTAssertEqual(THBFormatter.parseBahtStringToSatang("฿39.50"), 3950)
        XCTAssertEqual(THBFormatter.parseBahtStringToSatang("60.5"), 6050)
        XCTAssertNil(THBFormatter.parseBahtStringToSatang("-10"))
    }

    func testFreeAndDiscountedValidationRules_T02_T03() {
        let now = Date()
        let base = CreateListingInput(
            providerId: "prov_1",
            title: "ข้าวมันไก่",
            description: "ปรุงสดใหม่วันนี้",
            category: .cookedMeal,
            imagePaths: ["demo/a.jpg"],
            priceMode: .free,
            originalPriceSatang: nil,
            offerPriceSatang: 0,
            totalQuantity: 5,
            preparedAt: now.addingTimeInterval(-1200),
            pickupStartAt: now.addingTimeInterval(600),
            pickupEndAt: now.addingTimeInterval(5400),
            storageMethod: .hotAbove63C,
            storageAttestation: true,
            allergenDisclosure: ["ไข่"],
            allergenUnknown: false
        )
        XCTAssertTrue(ListingValidator.validate(base, now: now).isEmpty)

        // T-03: offer >= original MUST fail
        var invalidDiscount = base
        invalidDiscount.priceMode = .discounted
        invalidDiscount.originalPriceSatang = 6000
        invalidDiscount.offerPriceSatang = 6000
        XCTAssertFalse(ListingValidator.validate(invalidDiscount, now: now).isEmpty)

        // Valid discounted without original price (no percentage badge computed)
        var validNoOriginal = base
        validNoOriginal.priceMode = .discounted
        validNoOriginal.originalPriceSatang = nil
        validNoOriginal.offerPriceSatang = 3900
        XCTAssertTrue(ListingValidator.validate(validNoOriginal, now: now).isEmpty)
    }

    func testAllergenUnknownNeverDefaultsToAllergenFree_T12() {
        let now = Date()
        let listing = FoodListing(
            id: "l1",
            providerId: "p1",
            providerOwnerUid: "u1",
            providerName: "ร้านทดสอบ",
            cityId: "bangkok",
            zoneId: "pathumwan",
            pickupAddress: "123",
            pickupInstructions: "",
            coordinate: GeoCoordinate(latitude: 13.74, longitude: 100.53),
            title: "เบเกอรี่",
            description: "ขนมปังสด",
            category: .bakery,
            imagePaths: ["a.jpg"],
            priceMode: .discounted,
            originalPriceSatang: nil,
            offerPriceSatang: 3500,
            totalQuantity: 4,
            availableQuantity: 4,
            pickedUpQuantity: 0,
            preparedAt: now.addingTimeInterval(-600),
            pickupStartAt: now.addingTimeInterval(600),
            pickupEndAt: now.addingTimeInterval(3600),
            storageMethod: .ambientSealed,
            storageAttestation: true,
            allergenDisclosure: [],
            allergenUnknown: true,
            status: .published,
            createdAt: now
        )

        XCTAssertNil(listing.verifiedDiscountPercent, "Must not compute discount % without confirmed originalPriceSatang")
        XCTAssertTrue(listing.allergenDisplayText.contains("ไม่ทราบ"))
        XCTAssertFalse(listing.allergenDisplayText.contains("ไม่มีสารก่อภูมิแพ้"))
    }

    func testQRPayloadEncodesOpaqueTokenWithoutPII() {
        let token = "opaque_256bit_sample_token_xyz"
        let encoded = PickupQRPayload.encode(rawToken: token)
        XCTAssertEqual(encoded, "foodloop://pickup?t=\(token)")
        XCTAssertEqual(PickupQRPayload.extractToken(from: encoded), token)
    }

    func testSeekerProfileCustomizationAndPDPASafeIdentityVerification() async throws {
        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true)
        _ = try await engine.signIn(email: "seeker@foodloop.app", password: "foodloop123")

        // Customize profile
        let updated = try await engine.updateSeekerProfile(
            UpdateSeekerProfileInput(
                displayName: "เฉลิมศักดิ์ รักษ์โลก",
                phoneNumber: "081-234-5678",
                avatarPresetId: SeekerAvatarPreset.sprout.rawValue,
                pickupBio: "นำกล่องใส่อาหารมาเองเสมอ",
                personalAllergens: ["ถั่วลิสง", "อาหารทะเล"],
                selectedCityId: PilotCity.bangkok.id,
                selectedZoneId: "silom"
            )
        )
        XCTAssertEqual(updated.displayName, "เฉลิมศักดิ์ รักษ์โลก")
        XCTAssertEqual(updated.maskedPhoneDisplay, "081-XXX-5678")
        XCTAssertEqual(updated.selectedZoneId, "silom")
        XCTAssertEqual(updated.personalAllergens, ["ถั่วลิสง", "อาหารทะเล"])
        XCTAssertFalse(updated.identity.isVerified)

        // Must reject verification without PDPA consent or OTP
        do {
            _ = try await engine.submitIdentityVerification(
                SubmitIdentityVerificationInput(
                    legalFullName: "เฉลิมศักดิ์ ใจดี",
                    phoneNumber: "081-234-5678",
                    phoneOTPVerified: false,
                    documentType: .thaiNationalId,
                    documentLastFourDigits: "4829",
                    selfieAttached: true,
                    acceptedPDPAConsent: true
                )
            )
            XCTFail("Expected OTP validation error")
        } catch {}

        // Valid PDPA-safe verification stores masked last-4 digits only
        let verified = try await engine.submitIdentityVerification(
            SubmitIdentityVerificationInput(
                legalFullName: "เฉลิมศักดิ์ ใจดี",
                phoneNumber: "081-234-5678",
                phoneOTPVerified: true,
                documentType: .thaiNationalId,
                documentLastFourDigits: "4829",
                selfieAttached: true,
                acceptedPDPAConsent: true
            )
        )
        XCTAssertTrue(verified.identity.isVerified)
        XCTAssertEqual(verified.identity.maskedDocumentNumber, "•••• 4829")
        XCTAssertTrue(verified.identity.memberBadgeCode?.hasPrefix("FL-ID-") == true)
        XCTAssertEqual(verified.profileCompletionPercent, 100)
    }

    func testAllFiftyBangkokDistrictsAndCitywidePartnerCoverage() async throws {
        let zones = PilotCity.bangkok.zones
        XCTAssertEqual(zones.count, 50, "Bangkok must contain all 50 official BMA districts")
        XCTAssertEqual(Set(zones.map(\.id)).count, 50, "Every Bangkok district ID must be unique")
        XCTAssertEqual(Set(zones.map(\.districtGroup)).count, 6, "All 6 BMA district groups must be represented")

        // Verify legacy early-pilot aliases resolve cleanly to canonical BMA districts
        XCTAssertEqual(PilotCity.canonicalZoneId("silom"), "bang_rak")
        XCTAssertEqual(PilotCity.canonicalZoneId("sukhumvit"), "khlong_toei")
        XCTAssertEqual(PilotCity.canonicalZoneId("thonglor"), "watthana")
        XCTAssertEqual(PilotCity.zoneName(cityId: "bangkok", zoneId: "silom"), "เขตบางรัก")

        // Verify valid Bangkok GPS bounds for every district
        for zone in zones {
            XCTAssertTrue((13.45...14.00).contains(zone.latitude), "Invalid latitude for \(zone.id)")
            XCTAssertTrue((100.30...100.95).contains(zone.longitude), "Invalid longitude for \(zone.id)")
        }

        // Verify every single one of the 50 Bangkok districts has at least 1 approved partner store & bookable menu
        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true)
        let approvedProviders = try await engine.fetchApprovedProviders(cityId: "bangkok")
        let coveredDistricts = Set(approvedProviders.map { PilotCity.canonicalZoneId($0.zoneId) })
        XCTAssertEqual(coveredDistricts.count, 50, "All 50 Bangkok districts must have approved partner stores")
        XCTAssertGreaterThanOrEqual(approvedProviders.count, 50)

        var filter = ListingFilter()
        filter.cityId = "bangkok"
        var cityListings: [FoodListing] = []
        for try await items in engine.observeListings(filter: filter) {
            cityListings = items
            break
        }
        let districtsWithListings = Set(cityListings.map { PilotCity.canonicalZoneId($0.zoneId) })
        XCTAssertEqual(districtsWithListings.count, 50, "All 50 Bangkok districts must have live bookable listings")
    }

    @MainActor
    func testFoodPreparationSimulationStagesAndRealHandoverSync() async throws {
        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true)
        let seeker = try await engine.signIn(email: "seeker@foodloop.app", password: "foodloop123")

        var seekerRes: [Reservation] = []
        for try await list in engine.observeMyReservations(seekerUid: seeker.id) {
            seekerRes = list
            break
        }
        let active = try XCTUnwrap(seekerRes.first(where: { $0.status == .confirmed }))

        let store = FoodPreparationSimulationStore()
        store.reset(reservationId: active.id)
        XCTAssertEqual(store.stage(for: active), .orderReceived)
        XCTAssertEqual(store.advanceStage(for: active), .preparingInKitchen)
        XCTAssertEqual(store.advanceStage(for: active), .safetyCheckedAndPacked)
        XCTAssertEqual(store.advanceStage(for: active), .readyAtCounter)
        XCTAssertEqual(store.advanceStage(for: active), .handedOver)
        XCTAssertGreaterThanOrEqual(store.logs(for: active).count, 5)

        // Commit real merchant handover & verify store reflects picked-up reservation as .handedOver
        _ = try await engine.signIn(email: "merchant@foodloop.app", password: "foodloop123")
        let verifyResult = try await engine.completePickup(rawToken: nil, referenceCode: active.referenceCode)
        XCTAssertEqual(verifyResult.outcome, .valid)

        var updated = active
        updated.status = .pickedUp
        XCTAssertEqual(store.stage(for: updated), .handedOver)
    }

    func testPromptPayEMVCoQRPayloadAndCRC16Validation() {
        // Exact integer satang formatting without floating-point drift
        XCTAssertEqual(PromptPayQRBuilder.formatSatangAsEMVAmount(3900), "39.00")
        XCTAssertEqual(PromptPayQRBuilder.formatSatangAsEMVAmount(4550), "45.50")
        XCTAssertEqual(PromptPayQRBuilder.formatSatangAsEMVAmount(5), "0.05")

        let payload = PromptPayQRBuilder.buildPayload(
            proxyId: "0105569012882",
            amountSatang: 7800,
            reference: "PP20261124-4101"
        )
        XCTAssertTrue(payload.hasPrefix("000201010212")) // EMVCo Dynamic QR header
        XCTAssertTrue(payload.contains("A000000677010111")) // Official Thai PromptPay AID
        XCTAssertTrue(payload.contains("5303764")) // THB ISO 4217 currency code
        XCTAssertTrue(payload.contains("540578.00")) // Exact satang-derived amount tag
        XCTAssertTrue(payload.contains("5802TH")) // Country TH
        XCTAssertTrue(PromptPayQRBuilder.verifyCRC(payload), "CRC-16/CCITT-FALSE checksum must validate")
        XCTAssertFalse(PromptPayQRBuilder.verifyCRC(payload + "X"), "Tampered payload must fail CRC validation")
    }

    @MainActor
    func testPromptPayCheckoutConfirmationSettlementAndAutoRefund() async throws {
        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true)
        let seeker = try await engine.signIn(email: "seeker@foodloop.app", password: "foodloop123")
        let discountedListing = try await engine.fetchListing(id: "list_krapow")
        XCTAssertEqual(discountedListing.priceMode, .discounted)

        let payManager = PromptPayPaymentManager(seedPilotTransactions: false)
        let pendingTx = payManager.createPendingCheckout(
            listing: discountedListing,
            quantity: 2,
            seekerUid: seeker.id
        )
        XCTAssertEqual(pendingTx.status, .pending)
        XCTAssertEqual(pendingTx.amountSatang, discountedListing.offerPriceSatang * 2)
        XCTAssertTrue(PromptPayQRBuilder.verifyCRC(pendingTx.emvPayload))

        let pass = try await engine.createReservation(
            listingId: discountedListing.id,
            quantity: 2,
            requestId: "req-promptpay-test-01"
        )
        let paidTx = try XCTUnwrap(
            payManager.confirmSimulatedPayment(
                transactionId: pendingTx.id,
                bank: .kPlus,
                reservation: pass.reservation
            )
        )
        XCTAssertEqual(paidTx.status, .paid)
        XCTAssertEqual(paidTx.payerBankName, SimulatedThaiBank.kPlus.rawValue)
        XCTAssertNotNil(paidTx.slipNumber)
        XCTAssertEqual(payManager.transaction(forReservationId: pass.reservation.id)?.id, paidTx.id)

        // Merchant summary shows paid order in Escrow while reservation is confirmed (not yet picked up)
        let escrowSummary = payManager.merchantSummary(
            providerId: discountedListing.providerId,
            reservations: [pass.reservation]
        )
        XCTAssertEqual(escrowSummary.escrowPendingSatang, paidTx.amountSatang)
        XCTAssertEqual(escrowSummary.settledSatang, 0)

        // Eligible pre-window cancellation triggers automatic PromptPay refund
        let cancelled = try await engine.cancelReservation(
            id: pass.reservation.id,
            reason: "ติดธุระ",
            requestId: "req-cancel-pp-01"
        )
        XCTAssertTrue(cancelled.stockReturned)
        let refunded = try XCTUnwrap(
            payManager.processAutoRefund(forReservationId: cancelled.id, reason: "คืนเงินอัตโนมัติ")
        )
        XCTAssertEqual(refunded.status, .refunded)
        let afterRefundSummary = payManager.merchantSummary(
            providerId: discountedListing.providerId,
            reservations: [cancelled]
        )
        XCTAssertEqual(afterRefundSummary.refundedSatang, paidTx.amountSatang)
        XCTAssertEqual(afterRefundSummary.escrowPendingSatang, 0)
    }

    @MainActor
    func testSmartAllergenEngineMatchesSynonymsAndEnforcesT12UnknownSafety() async throws {
        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true)
        let padThai = try await engine.fetchListing(id: "list_padthai")
        let mangoStickyRice = try await engine.fetchListing(id: "list_mangostickyrice")

        // Direct match + Thai synonym match ("อาหารทะเล" matches "กุ้ง / สัตว์มีเปลือก")
        let conflict = AllergenSafetyEngine.assess(
            listing: padThai,
            personalAllergens: ["ถั่วลิสง", "อาหารทะเล"]
        )
        XCTAssertEqual(conflict, .directConflict(matched: ["ถั่วลิสง", "อาหารทะเล"]))
        XCTAssertFalse(
            AllergenSafetyEngine.passesSmartFilter(
                listing: padThai,
                personalAllergens: ["ถั่วลิสง"],
                hideConflicts: true
            )
        )

        // Compatible listing with known non-overlapping allergens
        let compatible = AllergenSafetyEngine.assess(
            listing: mangoStickyRice,
            personalAllergens: ["ถั่วลิสง"]
        )
        XCTAssertEqual(compatible, .compatible)
        XCTAssertTrue(
            AllergenSafetyEngine.passesSmartFilter(
                listing: mangoStickyRice,
                personalAllergens: ["ถั่วลิสง"],
                hideConflicts: true
            )
        )

        // T-12 invariant: Unknown allergen listing MUST NEVER resolve to .compatible
        var unknownListing = mangoStickyRice
        unknownListing.allergenUnknown = true
        unknownListing.allergenDisclosure = []
        let unknownAssessment = AllergenSafetyEngine.assess(
            listing: unknownListing,
            personalAllergens: ["ถั่วลิสง"]
        )
        XCTAssertEqual(unknownAssessment, .unverifiedListing)
        XCTAssertNotEqual(unknownAssessment, .compatible)
    }

    func testLastMileTravelEstimateAndGoogleMapsURL() {
        let shortWalk = PickupTravelEstimate(distanceMeters: 375)
        XCTAssertTrue(shortWalk.prefersWalking)
        XCTAssertEqual(shortWalk.walkingMinutes, 5)
        XCTAssertTrue(shortWalk.compactBadgeText.contains("เดิน ~5 นาที"))

        let longerTrip = PickupTravelEstimate(distanceMeters: 2_560)
        XCTAssertFalse(longerTrip.prefersWalking)
        XCTAssertGreaterThanOrEqual(longerTrip.drivingMinutes, 9)

        let coord = GeoCoordinate(latitude: 13.746500, longitude: 100.534700)
        let url = PickupNavigationService.googleMapsDirectionsURL(coordinate: coord, walking: true)
        XCTAssertNotNil(url)
        XCTAssertTrue(url?.absoluteString.contains("13.746500,100.534700") == true)
        XCTAssertTrue(url?.absoluteString.contains("travelmode=walking") == true)
    }

    @MainActor
    func testOfflinePickupPassCacheAndReminderLifecycle() async throws {
        let suiteName = "foodloop.unit.offline.cache.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let cache = OfflinePickupPassCache(defaults: defaults)
        let notifier = PickupNotificationManager(defaults: defaults)

        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true)
        _ = try await engine.signIn(email: "seeker@foodloop.app", password: "foodloop123")
        let listing = try await engine.fetchListing(id: "list_mangostickyrice")
        let pass = try await engine.createReservation(
            listingId: listing.id,
            quantity: 1,
            requestId: "req-offline-cache-test"
        )

        cache.save(pass: pass, coordinate: listing.coordinate)
        let cached = try XCTUnwrap(cache.cachedPass(forReservationId: pass.reservation.id))
        XCTAssertEqual(cached.rawPickupToken, pass.rawPickupToken)
        XCTAssertEqual(cached.coordinate, listing.coordinate)

        // Verify persisted per-user JSON contains ZERO PII (no email or phone number)
        let rawData = try XCTUnwrap(defaults.data(forKey: cache.activeStorageKey))
        let jsonText = String(decoding: rawData, as: UTF8.self)
        XCTAssertFalse(jsonText.contains("seeker@foodloop.app"))
        XCTAssertFalse(jsonText.contains("099-123-9832"))
        XCTAssertFalse(jsonText.contains("081-234-5678"))

        // Reminder scheduling & cancellation tracking
        let summary = await notifier.schedulePickupReminders(for: pass.reservation)
        XCTAssertEqual(summary.reservationId, pass.reservation.id)
        XCTAssertTrue(notifier.hasActiveReminder(forReservationId: pass.reservation.id))

        notifier.cancelReminders(forReservationId: pass.reservation.id)
        XCTAssertFalse(notifier.hasActiveReminder(forReservationId: pass.reservation.id))

        cache.remove(reservationId: pass.reservation.id)
        XCTAssertNil(cache.cachedPass(forReservationId: pass.reservation.id))
    }

    @MainActor
    func testMerchantTemplatesSurpriseBagT12AndQuickPublishFlow() async throws {
        let suiteName = "foodloop.unit.merchant.templates.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let templateStore = MerchantTemplateStore(defaults: defaults, seedPilotDefaults: true)
        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true)
        let deps = FoodLoopDependencies(
            authRepository: engine,
            providerRepository: engine,
            listingRepository: engine,
            reservationRepository: engine,
            impactRepository: engine,
            reportRepository: engine,
            isUsingLocalPilotEngine: true
        )
        let vm = ProviderWorkspaceViewModel(dependencies: deps)

        let merchantUser = try await engine.signIn(email: "merchant@foodloop.app", password: "foodloop123")
        let providerId = try XCTUnwrap(merchantUser.providerId)

        // Verify Surprise Bag preset strictly obeys T-12 for varying daily meal contents
        let mealSurprise = SurpriseBagPreset.cookedMealSurprise.makeTemplate(providerId: providerId)
        XCTAssertTrue(mealSurprise.isSurpriseBag)
        XCTAssertTrue(mealSurprise.allergenUnknown)
        XCTAssertEqual(mealSurprise.offerPriceSatang, 3_900)
        XCTAssertEqual(mealSurprise.verifiedDiscountPercent, 65)

        // Must reject quick-publish if food-safety storage attestation is NOT checked (Spec 5.2)
        do {
            _ = try await vm.quickPublishFromTemplate(
                mealSurprise,
                providerId: providerId,
                quantity: 4,
                pickupWindowMinutes: 120,
                storageAttestation: false,
                templateStore: templateStore
            )
            XCTFail("Expected validation error when storageAttestation is false")
        } catch {}

        // Valid 1-tap quick publish creates a live bookable listing & records template usage
        let published = try await vm.quickPublishFromTemplate(
            mealSurprise,
            providerId: providerId,
            quantity: 6,
            pickupWindowMinutes: 120,
            storageAttestation: true,
            templateStore: templateStore
        )
        XCTAssertEqual(published.title, mealSurprise.title)
        XCTAssertEqual(published.totalQuantity, 6)
        XCTAssertEqual(published.offerPriceSatang, 3_900)
        XCTAssertTrue(published.isBookable())
        XCTAssertTrue(published.allergenUnknown)
        XCTAssertTrue(templateStore.savedTemplates.contains(where: { $0.id == mealSurprise.id && $0.useCount >= 1 }))
    }

    @MainActor
    func testMerchantLiveKDSStageCountsBatchAcceptAndAdvancement() async throws {
        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true)
        let deps = FoodLoopDependencies(
            authRepository: engine,
            providerRepository: engine,
            listingRepository: engine,
            reservationRepository: engine,
            impactRepository: engine,
            reportRepository: engine,
            isUsingLocalPilotEngine: true
        )
        let vm = ProviderWorkspaceViewModel(dependencies: deps)
        let simStore = FoodPreparationSimulationStore()

        // Create a fresh seeker reservation for prov_bkk_1
        _ = try await engine.signIn(email: "seeker@foodloop.app", password: "foodloop123")
        let pass = try await engine.createReservation(
            listingId: "list_krapow",
            quantity: 1,
            requestId: "req-kds-test-01"
        )

        // Switch to merchant & observe workspace briefly to populate reservations
        let merchant = try await engine.signIn(email: "merchant@foodloop.app", password: "foodloop123")
        let observeTask = Task {
            await vm.observeWorkspace(ownerUid: merchant.id, providerId: merchant.providerId ?? "prov_kruajaidee")
        }
        try? await Task.sleep(for: .milliseconds(120))
        observeTask.cancel()

        XCTAssertFalse(vm.pendingReservations.isEmpty)
        simStore.setStage(.orderReceived, for: pass.reservation.id)
        let before = vm.kdsStageCounts(simStore: simStore)
        XCTAssertGreaterThanOrEqual(before.incoming, 1)

        // Batch-accept all incoming orders into kitchen prep
        let accepted = vm.acceptAllIncomingKDSOrders(simStore: simStore)
        XCTAssertGreaterThanOrEqual(accepted, 1)
        XCTAssertEqual(simStore.stage(for: pass.reservation), .preparingInKitchen)

        // Advance step-by-step through safety check to counter-ready
        let afterSafety = await vm.advanceKDSStage(for: pass.reservation, simStore: simStore)
        XCTAssertEqual(afterSafety, .safetyCheckedAndPacked)
        let afterReady = await vm.advanceKDSStage(for: pass.reservation, simStore: simStore)
        XCTAssertEqual(afterReady, .readyAtCounter)
    }

    @MainActor
    func testInstantRoleQuickSwitchPreservesSharedCrossRoleOrderFlow() async throws {
        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true)
        let deps = FoodLoopDependencies(
            authRepository: engine,
            providerRepository: engine,
            listingRepository: engine,
            reservationRepository: engine,
            impactRepository: engine,
            reportRepository: engine,
            isUsingLocalPilotEngine: true
        )
        let session = AppSessionViewModel(dependencies: deps)

        // 1. Launch Instant Demo as Seeker (1-tap 3-minute entry)
        await session.launchInstantDemo(for: .seeker)
        XCTAssertTrue(session.isSignedIn)
        XCTAssertTrue(session.hasPassedWelcome)
        XCTAssertEqual(session.activeWorkspace, .seeker)
        XCTAssertTrue(session.canUseInstantRoleQuickSwitch)

        // 2. Book a meal as Seeker
        let pass = try await engine.createReservation(
            listingId: "list_mangostickyrice",
            quantity: 1,
            requestId: "req-quickswitch-01"
        )
        XCTAssertEqual(pass.reservation.status, .confirmed)

        // 3. Instant 1-tap switch to Merchant workspace
        await session.quickSwitchWorkspace(to: .provider)
        XCTAssertEqual(session.activeWorkspace, .provider)
        XCTAssertEqual(session.myProvider?.id, "prov_kruajaidee")

        // 4. Verify the Seeker's fresh order is immediately verifiable by the Merchant
        let verify = try await engine.completePickup(
            rawToken: pass.rawPickupToken,
            referenceCode: nil
        )
        XCTAssertEqual(verify.outcome, .valid)

        // 5. Switch cleanly back to Seeker
        await session.quickSwitchWorkspace(to: .seeker)
        XCTAssertEqual(session.activeWorkspace, .seeker)
        XCTAssertEqual(session.currentUser?.role, .seeker)
    }

    @MainActor
    func testBilingualLanguageToggleAndDomainLocalization() {
        let original = FoodLoopLanguageManager.shared.language
        defer { FoodLoopLanguageManager.shared.set(original) }

        FoodLoopLanguageManager.shared.set(.english)
        XCTAssertTrue(FL.isEnglish)
        XCTAssertEqual(FL.t("ผู้รับอาหาร", "Diner"), "Diner")
        XCTAssertEqual(FL.listingTitle("ข้าวเหนียวมะม่วง"), "Mango Sticky Rice")
        XCTAssertEqual(FL.providerName("ร้านครัวใจดี (สาขากรุงเทพฯ)"), "Krua Jai Dee Kitchen (Bangkok)")
        XCTAssertEqual(FL.allergen("ถั่วลิสง"), "Peanuts")
        let pathumwan = PilotCity.bangkok.zones.first(where: { $0.id == "pathumwan" })
        XCTAssertEqual(FL.zoneName(pathumwan), "Pathum Wan District")

        FoodLoopLanguageManager.shared.toggle()
        XCTAssertFalse(FL.isEnglish)
        XCTAssertEqual(FL.t("ผู้รับอาหาร", "Diner"), "ผู้รับอาหาร")
        XCTAssertEqual(FL.listingTitle("ข้าวเหนียวมะม่วง"), "ข้าวเหนียวมะม่วง")
        XCTAssertEqual(FL.zoneName(pathumwan), "เขตปทุมวัน")
    }

    @MainActor
    func testAccessibilityVoiceOverSummaryAndReadAloudScripts() async throws {
        let original = FoodLoopLanguageManager.shared.language
        defer { FoodLoopLanguageManager.shared.set(original) }

        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true)
        let padThai = try await engine.fetchListing(id: "list_padthai")
        let conflict = AllergenSafetyEngine.assess(listing: padThai, personalAllergens: ["ถั่วลิสง"])
        let estimate = PickupTravelEstimate(distanceMeters: 650)

        FoodLoopLanguageManager.shared.set(.english)
        let enCard = FoodLoopAccessibilityText.listingCardSummary(
            listing: padThai,
            travelEstimate: estimate,
            allergenAssessment: conflict
        )
        XCTAssertTrue(enCard.contains("Fresh Prawn Pad Thai"))
        XCTAssertTrue(enCard.contains("Allergen warning"))
        XCTAssertTrue(enCard.contains("Peanuts"))

        let enDetail = FoodLoopAccessibilityText.listingDetailReadAloud(
            listing: padThai,
            travelEstimate: estimate,
            allergenAssessment: conflict
        )
        XCTAssertTrue(enDetail.contains("Storage method:"))

        FoodLoopLanguageManager.shared.set(.thai)
        let thCard = FoodLoopAccessibilityText.listingCardSummary(
            listing: padThai,
            travelEstimate: estimate,
            allergenAssessment: conflict
        )
        XCTAssertTrue(thCard.contains("คำเตือนสารก่อภูมิแพ้ของคุณ"))
        XCTAssertTrue(thCard.contains("ถั่วลิสง"))
    }

    @MainActor
    func testVisionAllergenScannerAndNaturalLanguageMealSearch() async throws {
        // 1. Test NaturalLanguage extraction over OCR lines (bilingual ingredient label)
        let extracted = SmartAllergenVisionScanner.extractAllergensAndCategory(
            from: [
                "ARTISAN BUTTER CROISSANT BOX",
                "Ingredients: Wheat Flour, Fresh Milk, Free-Range Egg, Roasted Peanuts"
            ],
            visualLabels: ["pastry", "bakery"]
        )
        XCTAssertEqual(extracted.suggestedCategory, .bakery)
        XCTAssertTrue(extracted.detectedAllergens.contains("แป้งสาลี / กลูเตน"))
        XCTAssertTrue(extracted.detectedAllergens.contains("นม"))
        XCTAssertTrue(extracted.detectedAllergens.contains("ไข่"))
        XCTAssertTrue(extracted.detectedAllergens.contains("ถั่วลิสง"))

        // 2. Test on-device Vision VNRecognizeTextRequest over generated sample label image
        let sampleImage = SmartAllergenVisionScanner.makeDemoIngredientLabelImage()
        let ocrResult = await SmartAllergenVisionScanner.analyze(image: sampleImage)
        XCTAssertFalse(ocrResult.recognizedTextLines.isEmpty)
        XCTAssertTrue(ocrResult.detectedAllergens.contains("ถั่วลิสง"))
        XCTAssertEqual(ocrResult.suggestedCategory, .bakery)

        // 3. Test NaturalLanguage bilingual query intent parsing & T-12 allergen exclusion
        let enIntent = SmartNaturalLanguageSearch.parse("free bakery no peanuts")
        XCTAssertEqual(enIntent.priceMode, .free)
        XCTAssertEqual(enIntent.category, .bakery)
        XCTAssertTrue(enIntent.excludedAllergens.contains("ถั่วลิสง"))

        let thIntent = SmartNaturalLanguageSearch.parse("เบเกอรี่ฟรี ไม่ใส่ถั่ว")
        XCTAssertEqual(thIntent.priceMode, .free)
        XCTAssertEqual(thIntent.category, .bakery)
        XCTAssertTrue(thIntent.excludedAllergens.contains("ถั่วลิสง"))

        // Verify a peanut-containing Pad Thai fails a "no peanuts" intent (T-12 safety)
        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true)
        let padThai = try await engine.fetchListing(id: "list_padthai")
        let noPeanutsIntent = SmartNaturalLanguageSearch.parse("pad thai no peanuts")
        XCTAssertFalse(SmartNaturalLanguageSearch.matches(listing: padThai, intent: noPeanutsIntent))

        // 4. Verify LocalAuthentication opt-in preference persistence
        let bio = BiometricSecurityManager.shared
        let prev = bio.isDigitalIDLockEnabled
        defer { bio.isDigitalIDLockEnabled = prev }
        bio.isDigitalIDLockEnabled = true
        XCTAssertTrue(bio.isDigitalIDLockEnabled)
        XCTAssertFalse(bio.biometryDisplayName.isEmpty)
    }

    @MainActor
    func testIdentityVerificationPersistsSensitivitiesAndDiscoverAutoFiltersSafeMeals() async throws {
        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true)
        _ = try await engine.signIn(email: "seeker@foodloop.app", password: "foodloop123")

        // 1. Identity verification captures personal allergens + food sensitivities
        let verified = try await engine.submitIdentityVerification(
            SubmitIdentityVerificationInput(
                legalFullName: "พลอย ศรีสุข",
                phoneNumber: "089-123-4567",
                phoneOTPVerified: true,
                documentType: .thaiNationalId,
                documentLastFourDigits: "8910",
                selfieAttached: true,
                acceptedPDPAConsent: true,
                personalAllergens: ["ถั่วลิสง", "เนื้อหมู"]
            )
        )
        XCTAssertTrue(verified.identity.isVerified)
        XCTAssertEqual(verified.personalAllergens, ["ถั่วลิสง", "เนื้อหมู"])

        // 2. Discover automatically filters out peanut conflicts, pork sensitivities, and T-12 undisclosed items
        let vm = DiscoveryViewModel(listingRepository: engine, providerRepository: engine)
        XCTAssertTrue(vm.hidePersonalAllergenConflicts, "Discover must auto-filter personal allergen conflicts by default")
        XCTAssertTrue(vm.hideUnverifiedAllergensForSensitiveUsers, "Discover must hide T-12 undisclosed items for allergic users")

        let observeTask = Task { await vm.observeStream() }
        try? await Task.sleep(for: .milliseconds(150))
        observeTask.cancel()

        let locationService = LocationService()
        let safeFeed = vm.sortedListings(using: locationService, personalAllergens: verified.personalAllergens)
        XCTAssertFalse(safeFeed.isEmpty)

        // Ensure zero peanut dishes, zero pork dishes, and zero undisclosed-allergen dishes appear
        XCTAssertFalse(safeFeed.contains(where: { $0.id == "list_padthai" }), "Peanut Pad Thai must be auto-filtered out")
        XCTAssertFalse(safeFeed.contains(where: { $0.title.contains("หมู") }), "Pork sensitivity items must be auto-filtered out")
        XCTAssertFalse(safeFeed.contains(where: { $0.allergenUnknown }), "Undisclosed-allergen items (T-12) must not appear for allergic users")

        // Safe consumable items (e.g., Mango Sticky Rice with coconut milk only) remain visible
        XCTAssertTrue(safeFeed.contains(where: { $0.id == "list_mangostickyrice" }))

        // Ending soon spotlight is also automatically filtered
        let spotlight = vm.endingSoonSpotlight(personalAllergens: verified.personalAllergens)
        XCTAssertFalse(spotlight.contains(where: { $0.allergenUnknown }))
        XCTAssertFalse(spotlight.contains(where: {
            AllergenSafetyEngine.assess(listing: $0, personalAllergens: verified.personalAllergens).isDirectConflict
        }))
    }

    @MainActor
    func testUserRegistrationPasswordPersistenceChangePasswordAndPerUserDataIsolation() async throws {
        // 1. PBKDF2 salted hashing produces unique salts and verifies accurately
        let hash1 = PasswordHasher.hash(password: "AliceSecret99!", iterations: 2_000)
        let hash2 = PasswordHasher.hash(password: "AliceSecret99!", iterations: 2_000)
        XCTAssertNotEqual(hash1.saltHex, hash2.saltHex)
        XCTAssertNotEqual(hash1.derivedKeyHex, hash2.derivedKeyHex)
        XCTAssertTrue(PasswordHasher.verify(password: "AliceSecret99!", against: hash1))
        XCTAssertFalse(PasswordHasher.verify(password: "WrongPassword1", against: hash1))

        // Create isolated temporary directory simulating disk persistence across cold app restarts
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("FoodLoopAccountTest_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let vault = LocalUserAccountPersistenceStore(directoryURL: tempDir, useKeychain: false)

        // --- App Session 1: Two distinct users register with their own passwords & create private data ---
        let engine1 = InMemoryFoodLoopEngine(seedBangkokPilotData: true, persistence: vault)

        let alice = try await engine1.signUp(
            displayName: "Alice Bangkok",
            email: "alice@example.com",
            password: "AliceSecret99!",
            consentVersion: PilotPolicy.consentVersion
        )
        _ = try await engine1.updateSeekerProfile(
            UpdateSeekerProfileInput(
                displayName: "Alice Bangkok",
                phoneNumber: "089-111-2222",
                avatarPresetId: SeekerAvatarPreset.sprout.rawValue,
                pickupBio: "Bring own container",
                personalAllergens: ["ถั่วลิสง", "นม"],
                selectedCityId: PilotCity.bangkok.id,
                selectedZoneId: "silom"
            )
        )
        _ = try await engine1.submitIdentityVerification(
            SubmitIdentityVerificationInput(
                legalFullName: "Alice Bangkok",
                phoneNumber: "089-111-2222",
                phoneOTPVerified: true,
                documentType: .thaiNationalId,
                documentLastFourDigits: "1234",
                selfieAttached: true,
                acceptedPDPAConsent: true,
                personalAllergens: ["ถั่วลิสง", "นม"]
            )
        )
        let passA = try await engine1.createReservation(
            listingId: "list_mangostickyrice",
            quantity: 1,
            requestId: "req_alice_001"
        )
        try await engine1.signOut()

        let bob = try await engine1.signUp(
            displayName: "Bob Siam",
            email: "bob@example.com",
            password: "BobPassword88#",
            consentVersion: PilotPolicy.consentVersion
        )
        _ = try await engine1.updateSeekerProfile(
            UpdateSeekerProfileInput(
                displayName: "Bob Siam",
                phoneNumber: "089-333-4444",
                avatarPresetId: SeekerAvatarPreset.sun.rawValue,
                pickupBio: nil,
                personalAllergens: ["กุ้ง / สัตว์มีเปลือก"],
                selectedCityId: PilotCity.bangkok.id,
                selectedZoneId: "pathumwan"
            )
        )
        let passB = try await engine1.createReservation(
            listingId: "list_krapow",
            quantity: 1,
            requestId: "req_bob_001"
        )
        try await engine1.signOut()

        // --- App Session 2 (Simulated Cold Restart): Verify registered login, wrong password rejection & data linkage ---
        let engine2 = InMemoryFoodLoopEngine(seedBangkokPilotData: true, persistence: vault)

        // Wrong password must be rejected
        do {
            _ = try await engine2.signIn(email: "alice@example.com", password: "NotAlicePassword")
            XCTFail("Expected wrong password rejection")
        } catch {}

        // Alice logs in with the exact password she created during registration
        let signedInAlice = try await engine2.signIn(email: "ALICE@example.com", password: "AliceSecret99!")
        XCTAssertEqual(signedInAlice.id, alice.id)
        XCTAssertEqual(signedInAlice.selectedZoneId, "silom")
        XCTAssertTrue(signedInAlice.identity.isVerified)
        XCTAssertEqual(signedInAlice.personalAllergens, ["ถั่วลิสง", "นม"])

        // Reservation ownership & token isolation: Alice only sees passA and cannot access Bob's token
        var aliceReservations: [Reservation] = []
        for try await list in engine2.observeMyReservations(seekerUid: alice.id) {
            aliceReservations = list
            break
        }
        XCTAssertTrue(aliceReservations.contains(where: { $0.id == passA.reservation.id }))
        XCTAssertFalse(aliceReservations.contains(where: { $0.id == passB.reservation.id }))
        let aliceOwnToken = await engine2.cachedPickupToken(for: passA.reservation.id)
        let bobTokenFromAlice = await engine2.cachedPickupToken(for: passB.reservation.id)
        XCTAssertEqual(aliceOwnToken, passA.rawPickupToken)
        XCTAssertNil(bobTokenFromAlice, "Alice must never be able to read Bob's pickup QR token")

        // Password change invalidates old password and persists new password across next restart
        try await engine2.changePassword(currentPassword: "AliceSecret99!", newPassword: "NewAlicePass2026!")
        try await engine2.signOut()

        // --- App Session 3 (Cold Restart After Password Change) ---
        let engine3 = InMemoryFoodLoopEngine(seedBangkokPilotData: true, persistence: vault)
        do {
            _ = try await engine3.signIn(email: "alice@example.com", password: "AliceSecret99!")
            XCTFail("Old password must fail after password change")
        } catch {}
        let aliceWithNewPass = try await engine3.signIn(email: "alice@example.com", password: "NewAlicePass2026!")
        XCTAssertEqual(aliceWithNewPass.id, alice.id)

        // Bob logs in with his own password and gets strictly his own data
        let signedInBob = try await engine3.signIn(email: "bob@example.com", password: "BobPassword88#")
        XCTAssertEqual(signedInBob.id, bob.id)
        XCTAssertEqual(signedInBob.personalAllergens, ["กุ้ง / สัตว์มีเปลือก"])
        XCTAssertFalse(signedInBob.identity.isVerified)

        // --- Per-User Local Stores Isolation (Favorites, Offline QR Cache, PromptPay History) ---
        let suiteName = "com.foodloop.test.isolation.\(UUID().uuidString)"
        let testDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { testDefaults.removePersistentDomain(forName: suiteName) }

        let favorites = FavoritesStore(defaults: testDefaults, activeUserId: alice.id)
        favorites.toggle("list_mangostickyrice")
        XCTAssertTrue(favorites.isFavorite("list_mangostickyrice"))

        favorites.switchUser(uid: bob.id)
        XCTAssertFalse(favorites.isFavorite("list_mangostickyrice"), "Bob must not see Alice's favorites")
        favorites.toggle("list_krapow")
        XCTAssertTrue(favorites.isFavorite("list_krapow"))

        favorites.switchUser(uid: alice.id)
        XCTAssertTrue(favorites.isFavorite("list_mangostickyrice"))
        XCTAssertFalse(favorites.isFavorite("list_krapow"), "Alice must not see Bob's favorites")

        let qrCache = OfflinePickupPassCache(defaults: testDefaults, activeUserId: alice.id)
        qrCache.save(pass: passA)
        XCTAssertEqual(qrCache.activePasses().count, 1)

        qrCache.switchUser(uid: bob.id)
        XCTAssertTrue(qrCache.activePasses().isEmpty, "Bob must not see Alice's cached QR passes")
        qrCache.save(pass: passB)
        XCTAssertEqual(qrCache.activePasses().map(\.reservationId), [passB.reservation.id])

        qrCache.switchUser(uid: alice.id)
        XCTAssertEqual(qrCache.activePasses().map(\.reservationId), [passA.reservation.id])

        // PromptPay transactions strictly linked by seekerUid and persisted across restart
        let payMgr1 = PromptPayPaymentManager(seedPilotTransactions: false, defaults: testDefaults)
        let krapowListing = try await engine3.fetchListing(id: "list_krapow")
        let bobTx = payMgr1.createPendingCheckout(listing: krapowListing, quantity: 1, seekerUid: bob.id)
        payMgr1.confirmSimulatedPayment(transactionId: bobTx.id, bank: .kPlus, reservation: passB.reservation)

        let payMgr2 = PromptPayPaymentManager(seedPilotTransactions: false, defaults: testDefaults)
        XCTAssertEqual(payMgr2.seekerTransactions(uid: bob.id).count, 1)
        XCTAssertTrue(payMgr2.seekerTransactions(uid: alice.id).isEmpty)
    }

    @MainActor
    func testRealityKitGrowthTiersAndShareableImpactCardRenderer() throws {
        // 1. Verify evidence-based growth tier progression & milestone math
        XCTAssertEqual(EcoHabitatGrowthTier.tier(for: 0), .sproutingSeed)
        XCTAssertEqual(EcoHabitatGrowthTier.tier(for: 9), .sproutingSeed)
        XCTAssertEqual(EcoHabitatGrowthTier.tier(for: 10), .communityGrove)
        XCTAssertEqual(EcoHabitatGrowthTier.tier(for: 44), .thrivingCanopy)
        XCTAssertEqual(EcoHabitatGrowthTier.tier(for: 502), .bangkokSanctuary)

        let groveProgress = EcoHabitatGrowthTier.milestoneProgress(for: 25)
        XCTAssertEqual(groveProgress.current, .communityGrove)
        XCTAssertEqual(groveProgress.next, .thrivingCanopy)
        XCTAssertEqual(groveProgress.remainingToNext, 15)
        XCTAssertEqual(groveProgress.progress, 0.5, accuracy: 0.001)

        let maxProgress = EcoHabitatGrowthTier.milestoneProgress(for: 502)
        XCTAssertEqual(maxProgress.current, .bangkokSanctuary)
        XCTAssertNil(maxProgress.next)
        XCTAssertEqual(maxProgress.progress, 1.0, accuracy: 0.001)
        XCTAssertEqual(maxProgress.remainingToNext, 0)

        // 2. Verify high-res Shareable Impact Card rendering via SwiftUI ImageRenderer (Feed 4:5 & Story 9:16)
        let payload = ShareableImpactCardPayload(
            displayTitle: "Krua Jai Dee Kitchen (Bangkok)",
            scopeBadgeTh: "ร้านค้าพันธมิตรยืนยันจริง",
            scopeBadgeEn: "Verified Partner Store",
            totalUnits: 44,
            freeUnits: 18,
            discountedUnits: 26,
            completedPickups: 32,
            activeProvidersCount: 0
        )
        XCTAssertEqual(payload.growthTier, .thrivingCanopy)
        XCTAssertTrue(payload.shareCaptionText.contains("44"))
        XCTAssertFalse(payload.shareCaptionText.contains("CO₂"), "Evidence-based rule: must never claim unverified CO2 savings")

        let feedImage = try XCTUnwrap(
            ImpactCardImageRenderer.render(payload: payload, theme: .emeraldForest, aspect: .feed4x5, scale: 2.0)
        )
        XCTAssertEqual(feedImage.size.width, ImpactCardAspect.feed4x5.canvasSize.width, accuracy: 1.0)
        XCTAssertEqual(feedImage.size.height, ImpactCardAspect.feed4x5.canvasSize.height, accuracy: 1.0)

        let storyImage = try XCTUnwrap(
            ImpactCardImageRenderer.render(payload: payload, theme: .sunlitCream, aspect: .story9x16, scale: 2.0)
        )
        XCTAssertEqual(storyImage.size.width, ImpactCardAspect.story9x16.canvasSize.width, accuracy: 1.0)
        XCTAssertEqual(storyImage.size.height, ImpactCardAspect.story9x16.canvasSize.height, accuracy: 1.0)
    }

    @MainActor
    func testPickupLiveActivityLifecycleDeepLinkAndBilingualSync() async throws {
        let now = Date()
        let reservation = Reservation(
            id: "res_live_activity_001",
            referenceCode: "FL-7721",
            listingId: "listing_live_001",
            listingTitle: "ข้าวผัดกะเพราไก่ไข่ดาว",
            providerId: "prov_bkk_01",
            providerOwnerUid: "merchant_uid_01",
            providerName: "ร้านครัวใจดี (สาขากรุงเทพฯ)",
            pickupAddress: "สยามสแควร์ ปทุมวัน กรุงเทพฯ",
            pickupInstructions: "เคาน์เตอร์รับอาหาร FoodLoop ชั้น 1",
            seekerUid: "seeker_uid_01",
            quantity: 2,
            status: .confirmed,
            priceMode: .free,
            amountDueSatang: 0,
            pickupStartAt: now.addingTimeInterval(-300),
            pickupEndAt: now.addingTimeInterval(24 * 60),
            requestId: "req_live_001",
            cancellationReason: nil,
            stockReturned: false,
            createdAt: now,
            pickedUpAt: nil
        )

        // 1. Deep link round-trip & safety checks
        let attributes = PickupLiveActivityManager.makeAttributes(for: reservation)
        XCTAssertEqual(attributes.reservationId, reservation.id)
        XCTAssertEqual(attributes.referenceCode, "FL-7721")
        XCTAssertTrue(attributes.isFreeMeal)
        XCTAssertEqual(attributes.quantity, 2)
        XCTAssertEqual(
            PickupLiveActivityManager.parseDeepLinkReservationId(from: attributes.deepLinkURL),
            reservation.id
        )
        XCTAssertNil(
            PickupLiveActivityManager.parseDeepLinkReservationId(from: URL(string: "https://example.com/pickup?reservationId=abc")!)
        )
        XCTAssertNotNil(attributes.safeCountdownRange(referenceDate: now))
        XCTAssertFalse(attributes.isUrgentWindow(referenceDate: now))
        XCTAssertTrue(attributes.isUrgentWindow(referenceDate: reservation.pickupEndAt.addingTimeInterval(-600)))
        XCTAssertNil(attributes.safeCountdownRange(referenceDate: reservation.pickupEndAt.addingTimeInterval(10)))

        // 2. Start, stage progression, bilingual TH ↔ EN refresh, handover, and cleanup
        let originalLanguage = FoodLoopLanguageManager.shared.language
        defer { FoodLoopLanguageManager.shared.set(originalLanguage) }
        FoodLoopLanguageManager.shared.set(.thai)

        let manager = PickupLiveActivityManager(useSystemActivityKit: false)
        let startedResult = await manager.startOrUpdate(for: reservation, stage: .orderReceived, etaMinutes: 6, now: now)
        let started = try XCTUnwrap(startedResult)
        XCTAssertTrue(manager.isTracking(reservationId: reservation.id))
        XCTAssertEqual(started.state.stage, .orderReceived)
        XCTAssertEqual(started.state.listingTitle, "ข้าวผัดกะเพราไก่ไข่ดาว")
        XCTAssertEqual(started.state.etaMinutes, 6)
        XCTAssertTrue(started.state.isThai)

        await manager.syncStage(.readyAtCounter, for: reservation.id, now: now.addingTimeInterval(120))
        let readySnap = try XCTUnwrap(manager.trackedSnapshot(for: reservation.id))
        XCTAssertEqual(readySnap.state.stage, .readyAtCounter)
        XCTAssertEqual(readySnap.state.progressFraction, 0.90, accuracy: 0.001)

        // Bilingual refresh to English should immediately translate dish & store in Live Activity ContentState
        FoodLoopLanguageManager.shared.set(.english)
        await manager.refreshLanguageForActiveTrackers(now: now.addingTimeInterval(180))
        let enSnap = try XCTUnwrap(manager.trackedSnapshot(for: reservation.id))
        XCTAssertFalse(enSnap.state.isThai)
        XCTAssertEqual(enSnap.state.listingTitle, "Basil Stir-Fry Chicken & Fried Egg")
        XCTAssertEqual(enSnap.state.providerName, "Krua Jai Dee Kitchen (Bangkok)")

        // Merchant QR handover transitions Live Activity to completed state and dismisses active tracking
        await manager.markPickedUp(reservationId: reservation.id, now: now.addingTimeInterval(300))
        let completedSnap = try XCTUnwrap(manager.trackedSnapshot(for: reservation.id))
        XCTAssertTrue(completedSnap.state.isCompleted)
        XCTAssertEqual(completedSnap.state.stage, .handedOver)
        XCTAssertEqual(completedSnap.state.status, .pickedUp)
        XCTAssertFalse(manager.isTracking(reservationId: reservation.id), "Completed pickup must dismiss active tracking")
        XCTAssertEqual(manager.activeTrackedCount, 0)

        // Ending activity removes active tracking cleanly
        await manager.endActivity(forReservationId: reservation.id, finalStatus: .cancelled, immediate: true)
        XCTAssertFalse(manager.isTracking(reservationId: reservation.id))
        XCTAssertEqual(manager.activeTrackedCount, 0)
    }

    @MainActor
    func testSmartLeaveNowLateRiskAndIndividualDishCareGuides() async throws {
        let now = Date()

        func makeRes(startOffsetMin: Double, endOffsetMin: Double, title: String = "ชอร์ตเค้กสตรอว์เบอร์รีครีมสดญี่ปุ่น") -> Reservation {
            Reservation(
                id: "res_smart_\(Int(endOffsetMin))",
                referenceCode: "FL-9021",
                listingId: "list_cake",
                listingTitle: title,
                providerId: "prov_01",
                providerOwnerUid: "owner_01",
                providerName: "สามย่าน บัตเตอร์เบค",
                pickupAddress: "สามย่านมิตรทาวน์ ชั้น B1",
                pickupInstructions: "เคาน์เตอร์เบเกอรี่ฝั่ง MRT สามย่าน",
                seekerUid: "seeker_01",
                quantity: 1,
                status: .confirmed,
                priceMode: .discounted,
                amountDueSatang: 6500,
                pickupStartAt: now.addingTimeInterval(startOffsetMin * 60),
                pickupEndAt: now.addingTimeInterval(endOffsetMin * 60),
                requestId: "req_smart",
                cancellationReason: nil,
                stockReturned: false,
                createdAt: now,
                pickedUpAt: nil
            )
        }

        // 1. Smart Leave Now: Plenty of time + kitchen still preparing -> .onTrack with future leave alert
        let walk6Min = PickupTravelEstimate(distanceMeters: 420) // 6 min walk
        let relaxedRes = makeRes(startOffsetMin: 15, endOffsetMin: 75)
        let onTrackPlan = SmartPickupAssistantEngine.makeLeaveNowPlan(
            reservation: relaxedRes,
            stage: .orderReceived,
            travelEstimate: walk6Min,
            now: now
        )
        XCTAssertEqual(onTrackPlan.urgency, .onTrack)
        XCTAssertFalse(onTrackPlan.isAtRiskOfMissing)
        XCTAssertFalse(onTrackPlan.shouldShowReleasePrompt)
        XCTAssertNotNil(onTrackPlan.leaveNowAlertDate)
        XCTAssertNotNil(onTrackPlan.proactiveLateCheckAlertDate)

        // 2. Smart Leave Now: Tight window (11 min left, 6 min walk + 5 min buffer = 0 slack) -> .atRisk + shows release prompt
        let tightRes = makeRes(startOffsetMin: -20, endOffsetMin: 11)
        let atRiskPlan = SmartPickupAssistantEngine.makeLeaveNowPlan(
            reservation: tightRes,
            stage: .readyAtCounter,
            travelEstimate: walk6Min,
            now: now
        )
        XCTAssertEqual(atRiskPlan.urgency, .atRisk)
        XCTAssertTrue(atRiskPlan.isAtRiskOfMissing)
        XCTAssertTrue(atRiskPlan.shouldShowReleasePrompt)

        // 3. Proactive Notification scheduling registers departure + late-check reminders cleanly
        let suiteName = "foodloop.unit.smart.leave.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let notifier = PickupNotificationManager(defaults: defaults)
        let scheduledCount = await notifier.scheduleSmartDepartureAndLateCheckAlerts(
            for: relaxedRes,
            plan: onTrackPlan,
            now: now
        )
        XCTAssertEqual(scheduledCount, 2)
        XCTAssertTrue(notifier.hasActiveReminder(forReservationId: relaxedRes.id))

        // 4. Individual Dish Storage & Reheating Guides (tailored per dish + T-12 allergen safety guardrail)
        let cakeGuide = SmartPickupAssistantEngine.makeDishCareGuide(
            listingTitle: "ชอร์ตเค้กสตรอว์เบอร์รีครีมสดญี่ปุ่น",
            category: .bakery,
            storageMethod: .chilledBelow5C
        )
        XCTAssertEqual(cakeGuide.archetype, .chilledCreamCake)
        XCTAssertFalse(cakeGuide.needsReheating)
        XCTAssertTrue(cakeGuide.reheatInstructionEn.lowercased().contains("chilled"))

        let croissantGuide = SmartPickupAssistantEngine.makeDishCareGuide(
            listingTitle: "ครัวซองต์เนยสดอบใหม่ (ชุด 2 ชิ้น)",
            category: .bakery,
            storageMethod: .ambientSealed
        )
        XCTAssertEqual(croissantGuide.archetype, .flakyBakery)
        XCTAssertTrue(croissantGuide.needsReheating)
        XCTAssertTrue(croissantGuide.reheatInstructionEn.contains("160°C"))

        let krapowGuide = SmartPickupAssistantEngine.makeDishCareGuide(
            listingTitle: "ข้าวผัดกะเพราไก่ไข่ดาว",
            category: .cookedMeal,
            storageMethod: .hotAbove63C,
            allergenUnknown: true
        )
        XCTAssertEqual(krapowGuide.archetype, .hotThaiRiceMeal)
        XCTAssertTrue(krapowGuide.needsReheating)
        XCTAssertNotNil(krapowGuide.safetyNoteTh)
        XCTAssertNotNil(krapowGuide.safetyNoteEn)

        let mangoGuide = SmartPickupAssistantEngine.makeDishCareGuide(
            listingTitle: "ข้าวเหนียวมะม่วง",
            category: .bakery,
            storageMethod: .chilledBelow5C
        )
        XCTAssertEqual(mangoGuide.archetype, .mangoStickyRice)
        XCTAssertTrue(mangoGuide.reheatInstructionTh.contains("ข้าวเหนียว"))
    }

    @MainActor
    func testMerchantVisionOCRSafetyScanAndPeakBatchAdvancementWithUndo() async throws {
        // 1. Real On-Device Apple Vision OCR Temperature & Packaging Seal Verification (Step 3)
        let hotPassImage = SmartFoodSafetyVisionScanner.makeThermometerAndSealLabelImage(
            storageMethod: .hotAbove63C,
            referenceCode: "#FL20261123-0041",
            simulateOutOfRange: false
        )
        let hotPass = await SmartFoodSafetyVisionScanner.analyze(
            image: hotPassImage,
            storageMethod: .hotAbove63C
        )
        XCTAssertTrue(hotPass.overallPassed, "Compliant hot meal (68.5°C + FoodLoop seal) must pass Vision OCR")
        XCTAssertEqual(hotPass.verdict, .passed)
        XCTAssertTrue(hotPass.temperaturePassed)
        XCTAssertTrue(hotPass.sealDetected)
        let hotTemp = try XCTUnwrap(hotPass.detectedTemperatureCelsius)
        XCTAssertGreaterThanOrEqual(hotTemp, 63.0)

        let hotFailImage = SmartFoodSafetyVisionScanner.makeThermometerAndSealLabelImage(
            storageMethod: .hotAbove63C,
            referenceCode: "#FL20261123-0041",
            simulateOutOfRange: true
        )
        let hotFail = await SmartFoodSafetyVisionScanner.analyze(
            image: hotFailImage,
            storageMethod: .hotAbove63C
        )
        XCTAssertFalse(hotFail.overallPassed, "Danger-zone hot meal (51.4°C) must be rejected by Vision OCR")
        XCTAssertEqual(hotFail.verdict, .temperatureOutOfRange)
        XCTAssertFalse(hotFail.temperaturePassed)

        let chilledImage = SmartFoodSafetyVisionScanner.makeThermometerAndSealLabelImage(
            storageMethod: .chilledBelow5C,
            referenceCode: "#FL20261123-0034",
            simulateOutOfRange: false
        )
        let chilledPass = await SmartFoodSafetyVisionScanner.analyze(
            image: chilledImage,
            storageMethod: .chilledBelow5C
        )
        XCTAssertTrue(chilledPass.overallPassed, "Compliant chilled item (3.8°C + FoodLoop seal) must pass")
        XCTAssertLessThanOrEqual(try XCTUnwrap(chilledPass.detectedTemperatureCelsius), 5.0)

        // 2. Deterministic Fahrenheit conversion & broken-seal safety rejection
        let fahrenheitPass = SmartFoodSafetyVisionScanner.evaluateSafety(
            from: ["CORE TEMP 155.0 °F", "FOODLOOP SAFETY SEAL", "SEALED INTACT"],
            rectangleCount: 1,
            storageMethod: .hotAbove63C
        )
        XCTAssertTrue(fahrenheitPass.overallPassed)
        XCTAssertEqual(fahrenheitPass.originalUnitSymbol, "°F")
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(fahrenheitPass.detectedTemperatureCelsius), 68.0)

        let brokenSealReject = SmartFoodSafetyVisionScanner.evaluateSafety(
            from: ["68.5 °C", "SEAL BROKEN / ฉีกขาด"],
            rectangleCount: 1,
            storageMethod: .hotAbove63C
        )
        XCTAssertFalse(brokenSealReject.overallPassed, "Broken packaging seal must fail even when temperature is compliant")
        XCTAssertEqual(brokenSealReject.verdict, .sealNotDetected)
        XCTAssertFalse(brokenSealReject.sealDetected)

        // 3. Peak-Hour KDS Batch Advancement, Stage Sweep, Vision Store Sync & 1-Tap Undo
        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true)
        let deps = FoodLoopDependencies(
            authRepository: engine,
            providerRepository: engine,
            listingRepository: engine,
            reservationRepository: engine,
            impactRepository: engine,
            reportRepository: engine,
            isUsingLocalPilotEngine: true
        )
        let vm = ProviderWorkspaceViewModel(dependencies: deps)
        let simStore = FoodPreparationSimulationStore()

        let suiteName = "com.foodloop.tests.batch.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let notifier = PickupNotificationManager(defaults: defaults)

        let merchant = try await engine.signIn(email: "merchant@foodloop.app", password: "foodloop123")
        let observeTask = Task {
            await vm.observeWorkspace(ownerUid: merchant.id, providerId: "prov_kruajaidee")
        }
        try? await Task.sleep(for: .milliseconds(150))
        observeTask.cancel()

        // Pilot seed includes 4 active peak-hour confirmed reservations for prov_kruajaidee
        XCTAssertGreaterThanOrEqual(vm.pendingReservations.count, 4)

        let res1 = try XCTUnwrap(vm.pendingReservations.first(where: { $0.id == "res_demo_001" }))
        let res2 = try XCTUnwrap(vm.pendingReservations.first(where: { $0.id == "res_demo_kds_002" }))
        let res3 = try XCTUnwrap(vm.pendingReservations.first(where: { $0.id == "res_demo_kds_003" }))
        let res4 = try XCTUnwrap(vm.pendingReservations.first(where: { $0.id == "res_demo_kds_004" }))

        // Vision OCR safety check auto-promotes preparing order -> Step 3 (.safetyCheckedAndPacked)
        simStore.setStage(.preparingInKitchen, for: res1.id)
        simStore.recordSafetyCheck(chilledPass, for: res1.id, advanceToSafetyStageIfEarlier: true)
        XCTAssertEqual(simStore.stage(for: res1), .safetyCheckedAndPacked)
        XCTAssertEqual(simStore.safetyCheck(for: res1.id)?.verdict, .passed)

        // Stage heterogeneous tickets across steps 1, 2, and 3
        simStore.setStage(.orderReceived, for: res3.id)
        simStore.setStage(.preparingInKitchen, for: res2.id)
        simStore.setStage(.safetyCheckedAndPacked, for: res4.id)

        // Multi-select Batch Advance (+1 stage each simultaneously, never bypassing QR handover)
        let stepAdvance = await vm.batchAdvanceKDSOrders(
            reservationIds: [res2.id, res3.id, res4.id],
            targetStage: nil,
            simStore: simStore,
            notificationManager: notifier
        )
        XCTAssertEqual(stepAdvance.updatedCount, 3)
        XCTAssertEqual(stepAdvance.notifiedReadyCount, 1, "Only res4 moved into .readyAtCounter")
        XCTAssertEqual(simStore.stage(for: res3), .preparingInKitchen)
        XCTAssertEqual(simStore.stage(for: res2), .safetyCheckedAndPacked)
        XCTAssertEqual(simStore.stage(for: res4), .readyAtCounter)

        // 1-Tap Undo reverts all 3 orders cleanly to their exact prior stages
        let reverted = vm.undoLastBatchAdvancement(simStore: simStore)
        XCTAssertEqual(reverted, 3)
        XCTAssertEqual(simStore.stage(for: res3), .orderReceived)
        XCTAssertEqual(simStore.stage(for: res2), .preparingInKitchen)
        XCTAssertEqual(simStore.stage(for: res4), .safetyCheckedAndPacked)

        // Stage-lane sweep: mark all safety-checked orders ready simultaneously
        let sweep = await vm.batchAdvanceStageGroup(
            from: .safetyCheckedAndPacked,
            to: .readyAtCounter,
            simStore: simStore,
            notificationManager: notifier
        )
        XCTAssertEqual(sweep.updatedCount, 2, "Both res1 and res4 were in .safetyCheckedAndPacked")
        XCTAssertEqual(sweep.notifiedReadyCount, 2)
        XCTAssertEqual(simStore.stage(for: res1), .readyAtCounter)
        XCTAssertEqual(simStore.stage(for: res4), .readyAtCounter)
    }

    @MainActor
    func testDietaryFiltersFollowWaitlistBYOCRatingsAutoDropsMarkdownNoShowAndESGExport() async throws {
        let now = Date()
        let suiteName = "com.foodloop.tests.growth.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        // 1. DietaryTag inference respects T-12 (never marks undisclosed mixed boxes Halal/Vegan)
        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true)
        let mango = try await engine.fetchListing(id: "list_mangostickyrice")
        let mangoTags = DietaryTag.inferredTags(for: mango)
        XCTAssertTrue(mangoTags.contains(.vegetarian))
        XCTAssertTrue(mangoTags.contains(.veganJay))
        XCTAssertTrue(mangoTags.contains(.halal))

        let mysteryListing = FoodListing(
            id: "list_mystery_t12",
            providerId: "prov_kruajaidee",
            providerOwnerUid: "demo_merchant",
            providerName: "ร้านครัวใจดี",
            cityId: "bangkok",
            zoneId: "pathumwan",
            pickupAddress: "123 ถนนพระราม 1",
            pickupInstructions: "รับที่เคาน์เตอร์",
            coordinate: GeoCoordinate(latitude: 13.7465, longitude: 100.5347),
            title: "ถุงสุ่มอาหารส่วนเกิน",
            description: "รวมเมนูสุ่มประจำวัน",
            category: .mixedBox,
            imagePaths: [],
            priceMode: .discounted,
            originalPriceSatang: 12000,
            offerPriceSatang: 5900,
            totalQuantity: 3,
            availableQuantity: 3,
            pickedUpQuantity: 0,
            preparedAt: now.addingTimeInterval(-30 * 60),
            pickupStartAt: now,
            pickupEndAt: now.addingTimeInterval(25 * 60),
            storageMethod: .ambientSealed,
            storageAttestation: true,
            allergenDisclosure: [],
            allergenUnknown: true,
            status: .published,
            createdAt: now
        )
        XCTAssertTrue(DietaryTag.inferredTags(for: mysteryListing).isEmpty, "T-12: undisclosed mystery box must never claim Halal/Vegan")

        // 2. Follow stores, Waitlist alerts, BYOC tracking, 2-tap ratings & Zero-PII presets
        let engStore = DinerEngagementStore(defaults: defaults, activeUserId: "seeker_a")
        XCTAssertTrue(engStore.toggleFollow(providerId: "prov_kruajaidee"))
        XCTAssertTrue(engStore.isFollowing(providerId: "prov_kruajaidee"))
        XCTAssertTrue(engStore.toggleWaitlist(listingId: "list_krapow"))
        XCTAssertTrue(engStore.isWaitlisted(listingId: "list_krapow"))

        engStore.setBYOC(true, forReservationId: "res_byoc_01")
        XCTAssertTrue(engStore.isBYOC(reservationId: "res_byoc_01"))

        let baseTrust = engStore.storeTrustSummary(forProviderId: "prov_kruajaidee")
        _ = engStore.submitRating(reservationId: "res_byoc_01", providerId: "prov_kruajaidee", stars: 5, tags: [.fresh, .friendly])
        let updatedTrust = engStore.storeTrustSummary(forProviderId: "prov_kruajaidee")
        XCTAssertEqual(updatedTrust.reviewCount, baseTrust.reviewCount + 1)

        let preset = engStore.sendPresetUpdate(forReservationId: "res_byoc_01", preset: .useFrontEntrance)
        XCTAssertEqual(engStore.latestPresetUpdate(forReservationId: "res_byoc_01")?.preset, preset.preset)

        // Per-user isolation for followed stores & waitlists
        engStore.switchUser(uid: "seeker_b")
        XCTAssertFalse(engStore.isWaitlisted(listingId: "list_krapow"))

        // 3. Last-Hour Smart Auto-Markdown (30 min before close -> -60% with floor; final 15 min -> Free ฿0)
        let autoStore = MerchantAutomationStore(defaults: defaults)
        autoStore.updateMarkdownConfig(
            AutoMarkdownConfig(
                isEnabled: true,
                triggerMinutesBeforeClose: 30,
                targetDiscountPercent: 60,
                minimumFloorSatang: 1500,
                switchToFreeInFinal15Min: true
            ),
            for: "prov_kruajaidee"
        )
        let clearance = try XCTUnwrap(autoStore.clearanceOffer(for: mysteryListing, now: now))
        XCTAssertFalse(clearance.isFreeClearance)
        XCTAssertLessThan(clearance.clearanceOfferSatang, mysteryListing.offerPriceSatang)
        XCTAssertGreaterThanOrEqual(clearance.clearanceOfferSatang, 1500)

        let finalCall = try XCTUnwrap(autoStore.clearanceOffer(for: mysteryListing, now: now.addingTimeInterval(15 * 60)))
        XCTAssertTrue(finalCall.isFreeClearance)
        XCTAssertEqual(finalCall.clearanceOfferSatang, 0)

        // 4. Scheduled Recurring Drop trigger, 1-Tap No-Show Relist, and ESG CSV export
        let deps = FoodLoopDependencies(
            authRepository: engine,
            providerRepository: engine,
            listingRepository: engine,
            reservationRepository: engine,
            impactRepository: engine,
            reportRepository: engine,
            isUsingLocalPilotEngine: true
        )
        let vm = ProviderWorkspaceViewModel(dependencies: deps)
        let simStore = FoodPreparationSimulationStore()
        let notifier = PickupNotificationManager(defaults: defaults)

        let merchant = try await engine.signIn(email: "merchant@foodloop.app", password: "foodloop123")
        let observeTask = Task {
            await vm.observeWorkspace(ownerUid: merchant.id, providerId: "prov_kruajaidee")
        }
        try? await Task.sleep(for: .milliseconds(140))
        observeTask.cancel()

        let sched = try XCTUnwrap(autoStore.schedules(for: "prov_kruajaidee").first)
        let dropped = try await vm.triggerRecurringDrop(
            sched,
            providerName: "ร้านครัวใจดี",
            automationStore: autoStore,
            engagementStore: engStore,
            notificationManager: notifier
        )
        XCTAssertEqual(dropped.title, sched.title)
        XCTAssertEqual(dropped.totalQuantity, sched.quantity)

        // Mark an existing confirmed reservation as No-Show & verify stock returns
        let targetRes = try XCTUnwrap(vm.pendingReservations.first(where: { $0.id == "res_demo_kds_002" }))
        let relisted = await vm.markNoShowAndRelist(
            targetRes,
            providerId: "prov_kruajaidee",
            simStore: simStore,
            engagementStore: engStore,
            notificationManager: notifier
        )
        XCTAssertNotNil(relisted)
        XCTAssertEqual(relisted?.status, .cancelledByProvider)

        // Verify UTF-8 BOM Business & ESG CSV report content
        let csv = MerchantAutomationStore.makeBusinessAndESGReportCSV(
            providerName: "ร้านครัวใจดี",
            listings: vm.listings,
            reservations: vm.reservations,
            impact: vm.impact,
            simStore: simStore,
            engagementStore: engStore,
            generatedAt: now
        )
        XCTAssertTrue(csv.hasPrefix("\u{FEFF}"))
        XCTAssertTrue(csv.contains("Verified Rescued Units (Total)"))
        XCTAssertTrue(csv.contains("BYOC Zero-Plastic Containers Saved"))
    }

    @MainActor
    func testEveryPartnerRestaurantExposesQueryableFullMenuAndFilters() async throws {
        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true)
        let vm = DiscoveryViewModel(listingRepository: engine, providerRepository: engine)
        await vm.loadProviders(cityId: PilotCity.bangkok.id)

        XCTAssertGreaterThanOrEqual(vm.approvedProviders.count, 50, "All 50+ Bangkok partner restaurants must load")

        // Every single approved partner restaurant MUST have at least 2 distinct menu dishes
        for provider in vm.approvedProviders {
            let fullMenu = vm.allListingsForProvider(provider.id)
            XCTAssertGreaterThanOrEqual(
                fullMenu.count,
                2,
                "Restaurant \(provider.name) (\(provider.id)) should expose a multi-dish menu"
            )
            XCTAssertTrue(
                fullMenu.contains(where: { $0.isBookable() }),
                "Restaurant \(provider.name) must have at least one bookable dish"
            )
        }

        // Verify Samyan Butterbake (`prov_samyan_bake`) exposes available + free + sold-out waitlist menu items
        let samyanMenu = vm.allListingsForProvider("prov_samyan_bake")
        XCTAssertGreaterThanOrEqual(samyanMenu.count, 3)

        let allSorted = RestaurantMenuCatalog.filter(listings: samyanMenu, tab: .all)
        XCTAssertTrue(allSorted.first?.isBookable() == true, "Bookable dishes must sort ahead of sold-out items")
        XCTAssertTrue(allSorted.last?.isBookable() == false, "Sold-out waitlist items must appear after bookable items")

        let availableOnly = RestaurantMenuCatalog.filter(listings: samyanMenu, tab: .available)
        XCTAssertTrue(availableOnly.allSatisfy { $0.isBookable() })
        XCTAssertEqual(availableOnly.count, 2)

        let freeOnly = RestaurantMenuCatalog.filter(listings: samyanMenu, tab: .free)
        XCTAssertEqual(freeOnly.count, 1)
        XCTAssertEqual(freeOnly.first?.priceMode, .free)

        let discountedOnly = RestaurantMenuCatalog.filter(listings: samyanMenu, tab: .discounted)
        XCTAssertEqual(discountedOnly.count, 2)

        // Verify bilingual in-store menu search works in both Thai and English
        let thSearch = RestaurantMenuCatalog.filter(listings: samyanMenu, searchQuery: "สตรอว์เบอร์รี")
        XCTAssertEqual(thSearch.count, 1)
        let enSearch = RestaurantMenuCatalog.filter(listings: samyanMenu, searchQuery: "matcha")
        XCTAssertEqual(enSearch.count, 1)
        XCTAssertEqual(enSearch.first?.id, "list_samyan_matcha_roll_soldout")
    }

    @MainActor
    func testFederatedSocialSignInSupportsAppleGoogleAndLINEForDinersAndMerchants() async throws {
        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true)

        // 1. First-time Google Sign-In creates a persisted Seeker profile
        let googleUser = try await engine.signInWithSocialProvider(
            provider: .google,
            displayName: "คุณพลอย กรุงเทพฯ",
            email: "ploy.bangkok@gmail.com",
            preferMerchantWorkspace: false,
            consentVersion: PilotPolicy.consentVersion
        )
        XCTAssertEqual(googleUser.role, .seeker)
        XCTAssertEqual(googleUser.email, "ploy.bangkok@gmail.com")
        XCTAssertTrue(googleUser.id.hasPrefix("social_google_"))

        // 2. Returning Google Sign-In with same email preserves the exact same UID
        let returningGoogle = try await engine.signInWithSocialProvider(
            provider: .google,
            displayName: "คุณพลอย อัปเดต",
            email: "PLOY.BANGKOK@gmail.com",
            preferMerchantWorkspace: false,
            consentVersion: PilotPolicy.consentVersion
        )
        XCTAssertEqual(returningGoogle.id, googleUser.id)
        XCTAssertEqual(returningGoogle.displayName, "คุณพลอย อัปเดต")

        // 3. LINE & Apple Sign-In create isolated per-provider accounts
        let lineUser = try await engine.signInWithSocialProvider(
            provider: .line,
            displayName: "พลอย · Bangkok",
            email: "ploy.bkk@line.me",
            preferMerchantWorkspace: false,
            consentVersion: PilotPolicy.consentVersion
        )
        XCTAssertNotEqual(lineUser.id, googleUser.id)
        XCTAssertTrue(lineUser.id.hasPrefix("social_line_"))

        let appleMerchant = try await engine.signInWithSocialProvider(
            provider: .apple,
            displayName: "ร้านครัวใจดี",
            email: "merchant.apple@foodloop.app",
            preferMerchantWorkspace: true,
            consentVersion: PilotPolicy.consentVersion
        )
        XCTAssertEqual(appleMerchant.role, .provider)
        XCTAssertNotNil(appleMerchant.providerId)
    }

    @MainActor
    func testPromotionsCatalogMatchesLiveDishesAcrossAllUserSegments() async throws {
        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true)
        let vm = DiscoveryViewModel(listingRepository: engine, providerRepository: engine)
        await vm.loadProviders(cityId: PilotCity.bangkok.id)

        XCTAssertEqual(FoodLoopPromotionCatalog.bannerPromotions.count, 7, "Banner carousel should balance 5 offers + 2 feature highlights")
        XCTAssertEqual(FoodLoopPromotionCatalog.allPromotions.count, 8)
        XCTAssertTrue(FoodLoopPromotionCatalog.bannerPromotions.allSatisfy { !$0.bannerAssetName.isEmpty && !$0.headerActionTh.isEmpty && !$0.stickerBadgeTh.isEmpty && !$0.promoCodeBadge.isEmpty })
        let distinctPosterStyles = Set(FoodLoopPromotionCatalog.bannerPromotions.map(\.posterStyle))
        XCTAssertEqual(distinctPosterStyles.count, PromotionPosterStyle.allCases.count, "Carousel should showcase all 4 bespoke commercial poster styles")
        XCTAssertTrue(FoodLoopPromotionCatalog.bannerPromotions.contains(where: { $0.action == .allStoresDirectory }))
        XCTAssertTrue(FoodLoopPromotionCatalog.bannerPromotions.contains(where: { $0.action == .cityImpact3D }))
        XCTAssertEqual(FoodLoopPromotionCatalog.allPromotions.last?.id, "promo_city_impact_3d", "3D Eco Garden promo should appear at the very bottom of the catalog")
        XCTAssertEqual(FoodLoopPromotionCatalog.bannerPromotions.last?.id, "promo_city_impact_3d")

        let impactPromo = try XCTUnwrap(FoodLoopPromotionCatalog.allPromotions.first(where: { $0.id == "promo_city_impact_3d" }))
        let impactMetric = FoodLoopPromotionCatalog.liveBadgeMetric(
            for: impactPromo,
            in: vm.allCityListings,
            partnerCount: vm.approvedProviders.count,
            cityRescuedUnits: 502
        )
        XCTAssertTrue(impactMetric?.contains("502") == true)

        for promo in FoodLoopPromotionCatalog.allPromotions {
            let matches = FoodLoopPromotionCatalog.matchingListings(for: promo, in: vm.allCityListings)
            XCTAssertFalse(
                matches.isEmpty,
                "Promotion \(promo.id) must match live bookable dishes in Bangkok inventory"
            )
            XCTAssertTrue(matches.allSatisfy { $0.isBookable() })
        }

        // Verify Free Community promo strictly matches free dishes and Deals promo strictly matches discounted dishes
        let freePromo = try XCTUnwrap(FoodLoopPromotionCatalog.allPromotions.first(where: { $0.id == "promo_free_community" }))
        let freeMatches = FoodLoopPromotionCatalog.matchingListings(for: freePromo, in: vm.allCityListings)
        XCTAssertTrue(freeMatches.allSatisfy { $0.priceMode == .free })

        let flashPromo = try XCTUnwrap(FoodLoopPromotionCatalog.allPromotions.first(where: { $0.id == "promo_last_hour_flash" }))
        let flashMatches = FoodLoopPromotionCatalog.matchingListings(for: flashPromo, in: vm.allCityListings)
        XCTAssertTrue(flashMatches.allSatisfy { $0.priceMode == .discounted })

        // Verify bidirectional & seamless 3x ring carousel navigation (auto-advance forward & manual scroll back)
        XCTAssertEqual(PromotionCarouselNavigator.nextIndex(after: 0, count: 7), 1)
        XCTAssertEqual(PromotionCarouselNavigator.nextIndex(after: 6, count: 7), 0)
        XCTAssertEqual(PromotionCarouselNavigator.previousIndex(before: 2, count: 7), 1)
        XCTAssertEqual(PromotionCarouselNavigator.previousIndex(before: 0, count: 7), 6)

        XCTAssertEqual(PromotionCarouselNavigator.loopSlotCount(for: 7), 21)
        XCTAssertEqual(PromotionCarouselNavigator.initialSlot(forLogicalIndex: 0, count: 7), 7)
        XCTAssertEqual(PromotionCarouselNavigator.initialSlot(forLogicalIndex: 2, count: 7), 9)
        XCTAssertEqual(PromotionCarouselNavigator.logicalIndex(forSlot: 6, count: 7), 6)
        XCTAssertEqual(PromotionCarouselNavigator.logicalIndex(forSlot: 14, count: 7), 0)
        XCTAssertNil(PromotionCarouselNavigator.recenteredSlotIfNeeded(for: 7, count: 7))
        XCTAssertEqual(PromotionCarouselNavigator.recenteredSlotIfNeeded(for: 14, count: 7), 7)
        XCTAssertEqual(PromotionCarouselNavigator.recenteredSlotIfNeeded(for: 6, count: 7), 13)
        XCTAssertEqual(PromotionCarouselNavigator.nearestSlot(from: 13, toLogicalIndex: 0, count: 7), 14)
        XCTAssertEqual(PromotionCarouselNavigator.nearestSlot(from: 7, toLogicalIndex: 6, count: 7), 6)
    }

    // MARK: - Performance Infrastructure Tests (Geohash, Pagination, Image Downsampling & Discovery Memoization)

    func testGeohashEncoderDeterministicBangkokLocalityAndBounds() {
        // Siam / Pathum Wan center
        let siamHash = GeohashEncoder.encode(latitude: 13.7465, longitude: 100.5347, precision: 6)
        let chidlomHash = GeohashEncoder.encode(latitude: 13.7442, longitude: 100.5430, precision: 6)
        let donMueangHash = GeohashEncoder.encode(latitude: 13.9136, longitude: 100.5897, precision: 6)

        XCTAssertEqual(siamHash.count, 6)
        XCTAssertEqual(siamHash.prefix(4), chidlomHash.prefix(4), "Nearby central Bangkok districts must share coarse geohash prefix")
        XCTAssertNotEqual(siamHash.prefix(4), donMueangHash.prefix(4), "Distant northern district should fall in a distinct geohash cell")

        let bounds = GeohashEncoder.queryBounds(centerLatitude: 13.7465, centerLongitude: 100.5347, radiusMeters: 2_500)
        XCTAssertFalse(bounds.isEmpty)
        XCTAssertTrue(
            bounds.contains(where: { siamHash >= $0.start && siamHash <= $0.end }),
            "Center geohash must fall inside at least one spatial query range"
        )
    }

    func testImagePipelineDownsamplesToTargetPixelBudgetAndCaches() throws {
        // Generate an oversized 1200x900 synthetic PNG in memory
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1200, height: 900))
        let largeImage = renderer.image { ctx in
            UIColor.systemGreen.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 1200, height: 900))
        }
        let pngData = try XCTUnwrap(largeImage.pngData())

        let downsampled = try XCTUnwrap(
            FoodLoopImagePipeline.downsample(data: pngData, maxPixelSize: 240, scale: 2.0)
        )
        let pixelW = Int(downsampled.size.width * downsampled.scale)
        let pixelH = Int(downsampled.size.height * downsampled.scale)
        XCTAssertLessThanOrEqual(max(pixelW, pixelH), 240, "Downsampled image must respect maxPixelSize budget")
        XCTAssertGreaterThan(min(pixelW, pixelH), 100, "Aspect ratio should be preserved without collapsing")

        let testURL = try XCTUnwrap(URL(string: "https://foodloop.app/test/perf-dish.png"))
        let key = FoodLoopImagePipeline.cacheKey(for: testURL, maxPixelSize: 240)
        FoodLoopImagePipeline.shared.store(downsampled, forKey: key)
        XCTAssertNotNil(FoodLoopImagePipeline.shared.cachedImage(for: testURL, maxPixelSize: 240))
        FoodLoopImagePipeline.shared.clearMemoryCache()
        XCTAssertNil(FoodLoopImagePipeline.shared.cachedImage(for: testURL, maxPixelSize: 240))
    }

    @MainActor
    func testListingCursorPaginationGeohashNearbyAndDiscoveryMemoization() async throws {
        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true)
        var filter = ListingFilter()
        filter.cityId = PilotCity.bangkok.id

        // 1. Verify deterministic cursor pagination with zero duplicates across pages
        let page1 = try await engine.fetchListingsPage(filter: filter, limit: 10, cursor: nil)
        XCTAssertEqual(page1.items.count, 10)
        XCTAssertTrue(page1.hasMore)
        let cursor1 = try XCTUnwrap(page1.nextCursor)

        let page2 = try await engine.fetchListingsPage(filter: filter, limit: 10, cursor: cursor1)
        XCTAssertEqual(page2.items.count, 10)
        let overlap = Set(page1.items.map(\.id)).intersection(Set(page2.items.map(\.id)))
        XCTAssertTrue(overlap.isEmpty, "Paginated cursor slices must never duplicate items")

        // 2. Verify Geohash spatial nearby query returns closest Pathum Wan listings first
        let siamCenter = GeoCoordinate(latitude: 13.7465, longitude: 100.5347)
        let nearby = try await engine.fetchNearbyListings(center: siamCenter, radiusMeters: 4_000, limit: 12)
        XCTAssertFalse(nearby.isEmpty)
        for idx in 1..<nearby.count {
            let prevDist = siamCenter.distanceMeters(to: nearby[idx - 1].coordinate)
            let currDist = siamCenter.distanceMeters(to: nearby[idx].coordinate)
            XCTAssertLessThanOrEqual(prevDist, currDist + 0.01, "Nearby results must be sorted by ascending distance")
        }

        // 3. Verify DiscoveryViewModel O(1) provider index + memoized sort stability + cache invalidation
        let vm = DiscoveryViewModel(listingRepository: engine, providerRepository: engine)
        let loc = LocationService()
        await vm.loadProviders(cityId: PilotCity.bangkok.id)
        let observeTask = Task { await vm.observeStream() }
        try await Task.sleep(for: .milliseconds(80))
        observeTask.cancel()

        let firstPass = vm.sortedListings(using: loc)
        let secondPass = vm.sortedListings(using: loc)
        XCTAssertEqual(firstPass.map(\.id), secondPass.map(\.id))
        XCTAssertFalse(firstPass.isEmpty)

        vm.sortOption = .lowestPrice
        let cheapestPass = vm.sortedListings(using: loc)
        XCTAssertGreaterThanOrEqual(cheapestPass.count, 1)
        if cheapestPass.count >= 2 {
            XCTAssertLessThanOrEqual(cheapestPass[0].offerPriceSatang, cheapestPass[1].offerPriceSatang)
        }

        if let firstProvider = vm.approvedProviders.first {
            XCTAssertFalse(vm.allListingsForProvider(firstProvider.id).isEmpty)
        }

        // 4. Verify battery-aware motion budget helper
        XCTAssertTrue(FoodLoopMotionBudget.shouldAnimate(scenePhase: .active, reduceMotion: false))
        XCTAssertFalse(FoodLoopMotionBudget.shouldAnimate(scenePhase: .background, reduceMotion: false))
        XCTAssertFalse(FoodLoopMotionBudget.shouldAnimate(scenePhase: .active, reduceMotion: true))
        XCTAssertGreaterThan(
            FoodLoopMotionBudget.frameInterval(standardFPS: 60, lowPowerFPS: 24, isLowPowerMode: true),
            FoodLoopMotionBudget.frameInterval(standardFPS: 60, lowPowerFPS: 24, isLowPowerMode: false)
        )
    }

    func testReleaseGuardrailsLockDemoSwitchesInReleaseMode() {
        // Release build (`isDebugBuild: false`) MUST NEVER permit pilot demo shortcuts or role elevation
        XCTAssertFalse(
            FoodLoopReleaseGuard.canLaunchInstantDemo(isUsingLocalPilotEngine: true, isDebugBuild: false)
        )
        XCTAssertFalse(
            FoodLoopReleaseGuard.canSwitchToSeededPilotAccount(isUsingLocalPilotEngine: true, isDebugBuild: false)
        )
        XCTAssertFalse(
            FoodLoopReleaseGuard.canQuickSwitchWorkspace(
                isUsingLocalPilotEngine: true,
                hasServerVerifiedProviderAccess: false,
                isDebugBuild: false
            )
        )
        // Server-verified approved providers MUST still be able to toggle between Diner & Merchant views in Release
        XCTAssertTrue(
            FoodLoopReleaseGuard.canQuickSwitchWorkspace(
                isUsingLocalPilotEngine: false,
                hasServerVerifiedProviderAccess: true,
                isDebugBuild: false
            )
        )
        // Debug build + Local Pilot Engine continues to allow instant evaluation showcase
        XCTAssertTrue(
            FoodLoopReleaseGuard.canLaunchInstantDemo(isUsingLocalPilotEngine: true, isDebugBuild: true)
        )
        XCTAssertTrue(
            FoodLoopReleaseGuard.canQuickSwitchWorkspace(
                isUsingLocalPilotEngine: true,
                hasServerVerifiedProviderAccess: false,
                isDebugBuild: true
            )
        )
    }

    @MainActor
    func testSelfServiceAccountDeletionCancelsBookingsReturnsStockAndClearsSession() async throws {
        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true)
        let deps = FoodLoopDependencies(
            authRepository: engine,
            providerRepository: engine,
            listingRepository: engine,
            reservationRepository: engine,
            impactRepository: engine,
            reportRepository: engine,
            isUsingLocalPilotEngine: true
        )
        let session = AppSessionViewModel(dependencies: deps)

        // 1. Register a brand-new Seeker account
        let signedUp = await session.signUp(
            displayName: "Nong Delete Test",
            email: "delete.me@foodloop.app",
            password: "StrongPassword1!",
            acceptedTerms: true
        )
        XCTAssertTrue(signedUp)
        XCTAssertTrue(session.isSignedIn)

        // 2. Book 1 unit of an active listing and verify availableQuantity decrements
        let beforeListing = try await engine.fetchListing(id: "list_mangostickyrice")
        let initialAvailable = beforeListing.availableQuantity
        XCTAssertGreaterThan(initialAvailable, 0)

        let pass = try await engine.createReservation(
            listingId: beforeListing.id,
            quantity: 1,
            requestId: "req-delete-account-test"
        )
        XCTAssertEqual(pass.reservation.status, .confirmed)
        let duringListing = try await engine.fetchListing(id: beforeListing.id)
        XCTAssertEqual(duringListing.availableQuantity, initialAvailable - 1)

        // 3. Delete account permanently
        let result = await session.deleteAccount(reason: "unit_test_pdpa_erasure")
        if case .failure(let error) = result {
            XCTFail("Expected account deletion to succeed, got error: \(error)")
        }

        // 4. Verify session cleared, stock returned, and old credentials permanently erased
        XCTAssertFalse(session.isSignedIn)
        XCTAssertNil(session.currentUser)
        XCTAssertFalse(session.hasPassedWelcome)

        let afterListing = try await engine.fetchListing(id: beforeListing.id)
        XCTAssertEqual(afterListing.availableQuantity, initialAvailable, "Uncollected stock must return upon account deletion")

        let reLogin = await session.signIn(email: "delete.me@foodloop.app", password: "StrongPassword1!")
        XCTAssertFalse(reLogin, "Deleted account credentials must no longer authenticate")
    }

    @MainActor
    func testSocialAuthNonceAndPushNotificationHelpers() {
        // 1. Cryptographically random Apple Sign-In nonces + deterministic SHA-256 hex digest
        let nonceA = SocialAuthNonceGenerator.randomNonceString(length: 32)
        let nonceB = SocialAuthNonceGenerator.randomNonceString(length: 32)
        XCTAssertEqual(nonceA.count, 32)
        XCTAssertNotEqual(nonceA, nonceB)

        let digest = SocialAuthNonceGenerator.sha256("foodloop-apple-nonce")
        XCTAssertEqual(digest.count, 64)
        XCTAssertEqual(digest, SocialAuthNonceGenerator.sha256("foodloop-apple-nonce"))

        // 2. APNs token hex formatting
        let tokenData = Data([0xDE, 0xAD, 0xBE, 0xEF, 0x01, 0x23])
        XCTAssertEqual(FoodLoopPushNotificationService.hexString(from: tokenData), "deadbeef0123")

        // 3. Remote push deep-link payload parsing (reservationId, listingId, and deepLink URL)
        XCTAssertEqual(
            FoodLoopPushNotificationService.parseDeepLinkPayload(from: ["reservationId": "res_991"]),
            .reservation(id: "res_991")
        )
        XCTAssertEqual(
            FoodLoopPushNotificationService.parseDeepLinkPayload(from: ["listingId": "list_padthai"]),
            .listing(id: "list_padthai")
        )
        XCTAssertEqual(
            FoodLoopPushNotificationService.parseDeepLinkPayload(
                from: ["deepLink": "foodloop://pickup-pass?reservationId=res_url_42"]
            ),
            .reservation(id: "res_url_42")
        )
        XCTAssertNil(FoodLoopPushNotificationService.parseDeepLinkPayload(from: [:]))

        // 4. AppSessionViewModel routes push deep links cleanly into Seeker reservation pass state
        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true)
        let deps = FoodLoopDependencies(
            authRepository: engine,
            providerRepository: engine,
            listingRepository: engine,
            reservationRepository: engine,
            impactRepository: engine,
            reportRepository: engine,
            isUsingLocalPilotEngine: true
        )
        let session = AppSessionViewModel(dependencies: deps)
        session.handlePushDeepLink(.reservation(id: "res_push_123"))
        XCTAssertTrue(session.hasPassedWelcome)
        XCTAssertEqual(session.activeWorkspace, .seeker)
        XCTAssertEqual(session.pendingDeepLinkReservationId, "res_push_123")
    }

    @MainActor
    func testCouponWalletClaimRedeemAndPromptPayDiscountMath() async throws {
        let suiteName = "com.foodloop.tests.coupons.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = FoodLoopCouponStore(defaults: defaults)
        store.switchUser(uid: "seeker_coupon_tester")
        XCTAssertEqual(store.availableClaimedCount, 0)

        // 1. Claim by promo code (case-insensitive & whitespace trimmed)
        let claimOutcome = store.claimByCode("  rescue20 ")
        guard case .claimed(let rescueCoupon) = claimOutcome else {
            return XCTFail("Expected RESCUE20 to claim cleanly")
        }
        XCTAssertEqual(rescueCoupon.code, "RESCUE20")
        XCTAssertEqual(store.availableClaimedCount, 1)
        XCTAssertEqual(store.claimByCode("RESCUE20"), .alreadyClaimed(rescueCoupon))
        XCTAssertEqual(store.claimByCode("UNKNOWN999"), .invalidCode)

        // 2. Claim percent-off FLASH15 and Bakery-only BAKERY25
        let flashOutcome = store.claimByCode("FLASH15")
        guard case .claimed(let flashCoupon) = flashOutcome else {
            return XCTFail("Expected FLASH15 to claim cleanly")
        }
        let bakeryOutcome = store.claimByCode("BAKERY25")
        guard case .claimed(let bakeryCoupon) = bakeryOutcome else {
            return XCTFail("Expected BAKERY25 to claim cleanly")
        }

        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true)
        let all = try await engine.fetchListingsPage(filter: ListingFilter(), limit: 60, cursor: nil).items
        let bakeryPaid = try XCTUnwrap(
            all.first(where: { $0.category == .bakery && $0.priceMode == .discounted && $0.offerPriceSatang >= 8_000 })
                ?? all.first(where: { $0.priceMode == .discounted && $0.offerPriceSatang >= 8_000 })
        )

        // RESCUE20 gives exact 2000 satang (฿20) off on eligible order
        XCTAssertEqual(store.discountSatang(for: rescueCoupon, listing: bakeryPaid, quantity: 1), 2_000)

        // FLASH15 gives 15% rounded to whole baht, capped at 3500 satang
        let flashDiscount = store.discountSatang(for: flashCoupon, listing: bakeryPaid, quantity: 1)
        XCTAssertGreaterThan(flashDiscount, 0)
        XCTAssertLessThanOrEqual(flashDiscount, 3_500)

        // Best eligible claimed coupon picks the highest savings automatically
        let best = try XCTUnwrap(store.bestEligibleClaimedCoupon(for: bakeryPaid, quantity: 1))
        if bakeryPaid.category == .bakery {
            XCTAssertEqual(best.id, bakeryCoupon.id, "BAKERY25 (฿25) should beat RESCUE20 (฿20) on eligible bakery")
        }

        // 3. PromptPayPaymentManager applies discount cleanly to EMVCo QR & updates dynamically
        let pm = PromptPayPaymentManager(seedPilotTransactions: false, defaults: defaults)
        let tx = pm.createPendingCheckout(
            listing: bakeryPaid,
            quantity: 1,
            seekerUid: "seeker_coupon_tester",
            discountSatang: 2_000
        )
        XCTAssertEqual(tx.amountSatang, bakeryPaid.offerPriceSatang - 2_000)

        let updated = try XCTUnwrap(pm.updatePendingCheckoutAmount(tx.id, amountSatang: bakeryPaid.offerPriceSatang))
        XCTAssertEqual(updated.amountSatang, bakeryPaid.offerPriceSatang)

        // 4. Marking redeemed removes it from available pool and blocks re-claim
        store.markRedeemed(id: rescueCoupon.id)
        XCTAssertTrue(store.isRedeemed(rescueCoupon.id))
        XCTAssertEqual(store.claimByCode("RESCUE20"), .alreadyRedeemed(rescueCoupon))
        XCTAssertEqual(store.discountSatang(for: rescueCoupon, listing: bakeryPaid, quantity: 1), 0)
    }

    @MainActor
    func testRescueClubStreakCheckInAndDailyLuckyBoxMysteryVoucher() async throws {
        let suite = "com.foodloop.rewards.test.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let rewards = FoodLoopRewardsStore(defaults: defaults)
        let coupons = FoodLoopCouponStore(defaults: defaults)
        rewards.switchUser(uid: "seeker_rewards_tester")
        coupons.switchUser(uid: "seeker_rewards_tester")

        // 1. Daily check-in works once per Bangkok day and increments streak + Eco Points
        let initialStreak = rewards.streakDays
        let initialPoints = rewards.ecoPoints
        XCTAssertEqual(rewards.currentTier, .leafGuardian)
        XCTAssertTrue(rewards.performDailyCheckIn())
        XCTAssertEqual(rewards.streakDays, initialStreak + 1)
        XCTAssertEqual(rewards.ecoPoints, initialPoints + 15)
        XCTAssertFalse(rewards.performDailyCheckIn(), "Second check-in on the same Bangkok calendar day must be idempotent")

        // 2. Daily Lucky Rescue Box unlocks a real Mystery Voucher directly into FoodLoopCouponStore
        let wonCoupon = rewards.unwrapDailyLuckyBox(couponStore: coupons)
        XCTAssertTrue(FoodLoopCouponCatalog.mysteryCoupons.contains(where: { $0.id == wonCoupon.id }))
        XCTAssertTrue(rewards.hasOpenedLuckyBoxToday)
        XCTAssertTrue(coupons.isClaimed(wonCoupon.id))
        XCTAssertTrue(coupons.allCoupons.contains(where: { $0.id == wonCoupon.id }))

        // Calling unwrap again on the same day returns the exact same voucher without duplicating points
        let pointsAfterUnwrap = rewards.ecoPoints
        let repeatWon = rewards.unwrapDailyLuckyBox(couponStore: coupons)
        XCTAssertEqual(repeatWon.id, wonCoupon.id)
        XCTAssertEqual(rewards.ecoPoints, pointsAfterUnwrap)

        // 3. Weekly mission reward grants points once and isolates cleanly across users
        let mission = try XCTUnwrap(RescueMissionCatalog.activeMissions.first)
        XCTAssertTrue(rewards.claimMissionReward(mission))
        XCTAssertFalse(rewards.claimMissionReward(mission))

        rewards.switchUser(uid: "another_seeker_uid")
        XCTAssertFalse(rewards.hasCheckedInToday)
        XCTAssertFalse(rewards.hasOpenedLuckyBoxToday)
    }

    @MainActor
    func testUnifiedCO2eImpactMathAndDynamicPromptPayReference() {
        XCTAssertEqual(FoodLoopImpactMath.estimatedKgCO2e(forMeals: 0), 0.0, accuracy: 0.0001)
        XCTAssertEqual(FoodLoopImpactMath.estimatedKgCO2e(forMeals: 1), 0.8, accuracy: 0.0001)
        XCTAssertEqual(FoodLoopImpactMath.estimatedKgCO2e(forMeals: 3), 2.4, accuracy: 0.0001)
        XCTAssertEqual(FoodLoopImpactMath.shortCO2eBadge(forMeals: 2), "~1.6 kg CO₂e")
        XCTAssertEqual(FoodLoopImpactMath.compactSavedBadge(forMeals: 2), "-1.6 kg CO₂e")

        // Verify dynamic Bangkok-date PromptPay reference never hardcodes an outdated pilot date
        var comps = DateComponents()
        comps.calendar = Calendar(identifier: .gregorian)
        comps.timeZone = TimeZone(identifier: "Asia/Bangkok")
        comps.year = 2026
        comps.month = 12
        comps.day = 8
        comps.hour = 21
        let sampleDate = comps.date!
        XCTAssertEqual(PromptPayPaymentManager.makeReferenceCode(date: sampleDate, sequence: 42), "PP20261208-0042")

        // Verify FCM store-drop topic sanitization
        XCTAssertEqual(
            FoodLoopPushNotificationService.storeDropTopicName(forProviderId: "prov_samyan_bake"),
            "store_drop_prov_samyan_bake"
        )
    }

    func testUserCloudEngagementSnapshotDeterministicMerge() {
        let local = UserCloudEngagementSnapshot(
            favoriteListingIds: ["lst_1", "lst_2"],
            followedProviderIds: ["prov_a"],
            waitlistedListingIds: ["lst_sold"],
            claimedCouponIds: ["cpn_rescue20"],
            redeemedCouponIds: ["cpn_byoc10"],
            streakDays: 4,
            ecoPoints: 350,
            totalSavedSatang: 50_000,
            totalCo2Grams: 4_000,
            updatedAtMs: 1_000
        )
        let remote = UserCloudEngagementSnapshot(
            favoriteListingIds: ["lst_2", "lst_3"],
            followedProviderIds: ["prov_b"],
            waitlistedListingIds: [],
            claimedCouponIds: ["cpn_flash15"],
            redeemedCouponIds: ["cpn_rescue20"],
            streakDays: 7,
            ecoPoints: 290,
            totalSavedSatang: 85_000,
            totalCo2Grams: 6_400,
            updatedAtMs: 2_000
        )

        let merged = local.merged(with: remote)
        XCTAssertEqual(merged.favoriteListingIds, ["lst_1", "lst_2", "lst_3"])
        XCTAssertEqual(merged.followedProviderIds, ["prov_a", "prov_b"])
        XCTAssertEqual(merged.waitlistedListingIds, ["lst_sold"])
        XCTAssertEqual(merged.claimedCouponIds, ["cpn_flash15", "cpn_rescue20"])
        XCTAssertEqual(merged.redeemedCouponIds, ["cpn_byoc10", "cpn_rescue20"])
        XCTAssertEqual(merged.streakDays, 7)
        XCTAssertEqual(merged.ecoPoints, 350)
        XCTAssertEqual(merged.totalSavedSatang, 85_000)
        XCTAssertEqual(merged.totalCo2Grams, 6_400)
        XCTAssertEqual(merged.updatedAtMs, 2_000)
    }

    @MainActor
    func testOfflinePickupPassCacheStoresTokenInKeychainNotUserDefaults() throws {
        let suiteName = "com.foodloop.test.keychain.cache.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let keyStore = PickupTokenKeychainStore(service: "com.foodloop.test.\(UUID().uuidString)", useKeychain: false)
        let cache = OfflinePickupPassCache(defaults: defaults, activeUserId: "uid_sec_1", tokenStore: keyStore)

        let res = Reservation(
            id: "res_sec_001",
            referenceCode: "#FL20261212-0077",
            listingId: "lst_sec_001",
            listingTitle: "ข้าวผัดกะเพราไก่ไข่ดาว",
            providerId: "prov_kruajaidee",
            providerOwnerUid: "owner_01",
            providerName: "ครัวใจดี",
            pickupAddress: "ปทุมวัน กรุงเทพฯ",
            pickupInstructions: "แสดง QR",
            seekerUid: "uid_sec_1",
            quantity: 1,
            status: .confirmed,
            priceMode: .discounted,
            amountDueSatang: 4500,
            pickupStartAt: Date().addingTimeInterval(600),
            pickupEndAt: Date().addingTimeInterval(3600),
            requestId: "req_sec_1",
            cancellationReason: nil,
            stockReturned: false,
            createdAt: Date(),
            pickedUpAt: nil
        )
        let secretToken = "fl_live_256bit_secret_token_99887766"
        cache.save(reservation: res, rawPickupToken: secretToken)

        // Plaintext UserDefaults payload must NEVER contain the raw 256-bit pickup token
        let rawDefaultsData = try XCTUnwrap(defaults.data(forKey: cache.activeStorageKey))
        let rawDefaultsText = String(decoding: rawDefaultsData, as: UTF8.self)
        XCTAssertFalse(rawDefaultsText.contains(secretToken))

        // Rehydrating from disk + tokenStore restores the secret token seamlessly
        let reloaded = OfflinePickupPassCache(defaults: defaults, activeUserId: "uid_sec_1", tokenStore: keyStore)
        XCTAssertEqual(reloaded.cachedPass(forReservationId: res.id)?.rawPickupToken, secretToken)

        // Removing the pass wipes the token from the secure store as well
        reloaded.remove(reservationId: res.id)
        XCTAssertNil(keyStore.token(for: res.id, userId: "uid_sec_1"))
    }

    @MainActor
    func testPromptPayRefreshUsesDynamicDateAndPerMerchantProxies() {
        let manager = PromptPayPaymentManager(seedPilotTransactions: false, defaults: nil)
        let listingA = FoodListing(
            id: "lst_pp_a",
            providerId: "prov_samyan_bake",
            providerOwnerUid: "owner_a",
            providerName: "Samyan Butterbake",
            cityId: "bangkok",
            zoneId: "pathumwan",
            pickupAddress: "Samyan",
            pickupInstructions: "Counter",
            coordinate: GeoCoordinate(latitude: 13.733, longitude: 100.528),
            title: "Shortcake",
            description: "Fresh",
            category: .bakery,
            imagePaths: [],
            priceMode: .discounted,
            originalPriceSatang: 12000,
            offerPriceSatang: 6000,
            totalQuantity: 5,
            availableQuantity: 5,
            pickedUpQuantity: 0,
            preparedAt: Date().addingTimeInterval(-1800),
            pickupStartAt: Date().addingTimeInterval(600),
            pickupEndAt: Date().addingTimeInterval(7200),
            storageMethod: .chilledBelow5C,
            storageAttestation: true,
            allergenDisclosure: ["dairy"],
            allergenUnknown: false,
            status: .published,
            createdAt: Date()
        )
        let listingB = FoodListing(
            id: "lst_pp_b",
            providerId: "prov_thonglor_bistro",
            providerOwnerUid: "owner_b",
            providerName: "Thonglor Bistro",
            cityId: "bangkok",
            zoneId: "watthana",
            pickupAddress: "Thonglor",
            pickupInstructions: "Front",
            coordinate: GeoCoordinate(latitude: 13.731, longitude: 100.581),
            title: "Bento",
            description: "Hot",
            category: .cookedMeal,
            imagePaths: [],
            priceMode: .discounted,
            originalPriceSatang: 14000,
            offerPriceSatang: 7000,
            totalQuantity: 5,
            availableQuantity: 5,
            pickedUpQuantity: 0,
            preparedAt: Date().addingTimeInterval(-1800),
            pickupStartAt: Date().addingTimeInterval(600),
            pickupEndAt: Date().addingTimeInterval(7200),
            storageMethod: .hotAbove63C,
            storageAttestation: true,
            allergenDisclosure: ["soy"],
            allergenUnknown: false,
            status: .published,
            createdAt: Date()
        )

        // Distinct merchants resolve distinct PromptPay proxy IDs
        XCTAssertNotEqual(manager.proxyId(for: listingA.providerId), manager.proxyId(for: listingB.providerId))
        manager.registerMerchantPromptPayProxy(providerId: "prov_thonglor_bistro", proxyId: "0105599887766")
        XCTAssertEqual(manager.proxyId(for: "prov_thonglor_bistro"), "0105599887766")

        // Refreshing a pending QR generates a live Bangkok-date reference (never hardcoded PP20261124)
        var comps = DateComponents()
        comps.calendar = Calendar(identifier: .gregorian)
        comps.timeZone = TimeZone(identifier: "Asia/Bangkok")
        comps.year = 2026
        comps.month = 12
        comps.day = 12
        comps.hour = 16
        let dec12 = comps.date!

        let tx = manager.createPendingCheckout(listing: listingA, quantity: 1, seekerUid: "u1", now: dec12)
        let refreshed = manager.refreshPendingCheckout(tx.id, now: dec12)
        XCTAssertNotNil(refreshed)
        XCTAssertTrue(refreshed!.referenceCode.hasPrefix("PP20261212-"))
        XCTAssertFalse(refreshed!.referenceCode.contains("20261124"))
    }

    func testFoodPreparationStageBackendKeysMatchCloudFunctionContract() {
        XCTAssertEqual(FoodPreparationStage.orderReceived.backendStageKey, "order_received")
        XCTAssertEqual(FoodPreparationStage.preparingInKitchen.backendStageKey, "preparing_in_kitchen")
        XCTAssertEqual(FoodPreparationStage.safetyCheckedAndPacked.backendStageKey, "safety_checked_and_packed")
        XCTAssertEqual(FoodPreparationStage.readyAtCounter.backendStageKey, "ready_at_counter")
        XCTAssertEqual(FoodPreparationStage.handedOver.backendStageKey, "handed_over")
    }

    @MainActor
    func testEndToEndCouponCheckoutKDSHandoverAndRatingFlow() async throws {
        let engine = InMemoryFoodLoopEngine()
        let deps = FoodLoopDependencies(
            authRepository: engine,
            providerRepository: engine,
            listingRepository: engine,
            reservationRepository: engine,
            impactRepository: engine,
            reportRepository: engine,
            isUsingLocalPilotEngine: true
        )
        let suiteName = "com.foodloop.e2e.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        // 1. Sign in as pilot seeker, collect RESCUE20 & find an eligible discounted listing
        _ = try await engine.signIn(email: "seeker@foodloop.app", password: "foodloop123")
        let couponStore = FoodLoopCouponStore(defaults: defaults)
        _ = couponStore.claimByCode("RESCUE20")
        let listings = try await engine.fetchListingsPage(filter: ListingFilter(cityId: "bangkok"), limit: 80, cursor: nil).items
        let targetListing = try XCTUnwrap(
            listings.first { $0.providerId == "prov_kruajaidee" && $0.priceMode == .discounted && $0.offerPriceSatang >= 6000 && $0.isBookable() }
                ?? listings.first { $0.priceMode == .discounted && $0.offerPriceSatang >= 6000 && $0.isBookable() }
        )
        let rescue20 = try XCTUnwrap(couponStore.allCoupons.first { $0.code == "RESCUE20" })
        let discount = couponStore.discountSatang(for: rescue20, listing: targetListing, quantity: 1)
        XCTAssertEqual(discount, 2000)

        // 2. Reserve + Confirm PromptPay checkout
        let pass = try await deps.reserveFoodUseCase.execute(
            listing: targetListing,
            quantity: 1,
            requestId: "e2e-req-\(UUID().uuidString)",
            couponCode: rescue20.code,
            paymentIntentId: nil
        )
        let paymentMgr = PromptPayPaymentManager(seedPilotTransactions: false, defaults: nil)
        let pendingTx = paymentMgr.createPendingCheckout(
            listing: targetListing,
            quantity: 1,
            seekerUid: pass.reservation.seekerUid,
            discountSatang: discount
        )
        let paidTx = paymentMgr.confirmSimulatedPayment(transactionId: pendingTx.id, bank: .kPlus, reservation: pass.reservation)
        XCTAssertEqual(paidTx?.status, .paid)
        XCTAssertEqual(paidTx?.amountSatang, targetListing.offerPriceSatang - 2000)

        // 3. Advance Merchant KDS stages up to readyAtCounter
        let simStore = FoodPreparationSimulationStore()
        simStore.setStage(.orderReceived, for: pass.reservation.id)
        XCTAssertEqual(simStore.advanceStage(for: pass.reservation), .preparingInKitchen)
        XCTAssertEqual(simStore.advanceStage(for: pass.reservation), .safetyCheckedAndPacked)
        XCTAssertEqual(simStore.advanceStage(for: pass.reservation), .readyAtCounter)

        // 4. Merchant completes single-use QR handover (replay must return ALREADY_USED)
        _ = try await engine.signIn(email: "merchant@foodloop.app", password: "foodloop123")
        let firstScan = try await deps.verifyPickupUseCase.verifyScannedPayload(pass.rawPickupToken)
        if pass.reservation.providerId == "prov_kruajaidee" {
            XCTAssertEqual(firstScan.outcome, .valid)
            let replayScan = try await deps.verifyPickupUseCase.verifyScannedPayload(pass.rawPickupToken)
            XCTAssertEqual(replayScan.outcome, .alreadyUsed)
        } else {
            XCTAssertEqual(firstScan.outcome, .invalid)
        }

        // 5. Submit post-pickup store rating & verify impact math
        let engagement = DinerEngagementStore(defaults: defaults, activeUserId: pass.reservation.seekerUid)
        let rating = engagement.submitRating(
            reservationId: pass.reservation.id,
            providerId: pass.reservation.providerId,
            stars: 5,
            tags: [.fresh, .friendly]
        )
        XCTAssertEqual(rating.stars, 5)
        XCTAssertEqual(FoodLoopImpactMath.estimatedKgCO2e(forMeals: pass.reservation.quantity), 0.8, accuracy: 0.0001)
    }

    @MainActor
    func testRealTimeSingleListingStockStreamReflectsReservationsAndRestocks() async throws {
        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true, persistence: nil)
        _ = try await engine.signIn(email: "seeker@foodloop.app", password: "foodloop123")

        var filter = ListingFilter()
        filter.cityId = PilotCity.bangkok.id
        var initialListings: [FoodListing] = []
        for try await batch in engine.observeListings(filter: filter) {
            initialListings = batch
            break
        }
        let target = try XCTUnwrap(initialListings.first { $0.isBookable() && $0.availableQuantity >= 2 })
        let startQty = target.availableQuantity

        let observerTask = Task<[Int], Error> {
            var observed: [Int] = []
            for try await updated in engine.observeListing(id: target.id) {
                observed.append(updated.availableQuantity)
                if observed.count >= 2 { break }
            }
            return observed
        }

        // Wait briefly for initial stream emission before reserving
        try? await Task.sleep(for: .milliseconds(80))
        let pass = try await engine.createReservation(
            listingId: target.id,
            quantity: 1,
            requestId: "live-stock-\(UUID().uuidString)"
        )
        let observedQuantities = try await observerTask.value

        XCTAssertEqual(observedQuantities.first, startQty)
        XCTAssertEqual(observedQuantities.last, startQty - 1)
        XCTAssertEqual(pass.reservation.quantity, 1)
    }

    @MainActor
    func testRealTimeReservationPrepStageSyncAcrossRepositoryAndSimulationStore() async throws {
        // 1. Round-trip all canonical backend stage keys
        for stage in FoodPreparationStage.allCases {
            XCTAssertEqual(FoodPreparationStage(backendStageKey: stage.backendStageKey), stage)
        }
        XCTAssertNil(FoodPreparationStage(backendStageKey: "invalid_stage"))

        // 2. Reserve a Krua Jai Dee listing and stream live preparationStage updates
        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true, persistence: nil)
        _ = try await engine.signIn(email: "seeker@foodloop.app", password: "foodloop123")

        var filter = ListingFilter()
        filter.cityId = PilotCity.bangkok.id
        var allListings: [FoodListing] = []
        for try await batch in engine.observeListings(filter: filter) {
            allListings = batch
            break
        }
        let target = try XCTUnwrap(
            allListings.first { $0.providerId == "prov_kruajaidee" && $0.isBookable() }
                ?? allListings.first { $0.isBookable() }
        )
        let pass = try await engine.createReservation(
            listingId: target.id,
            quantity: 1,
            requestId: "live-kds-\(UUID().uuidString)"
        )

        let streamTask = Task<[FoodPreparationStage?], Error> {
            var stages: [FoodPreparationStage?] = []
            for try await updated in engine.observeReservation(id: pass.reservation.id) {
                stages.append(updated.preparationStage)
                if updated.preparationStage == .readyAtCounter { break }
            }
            return stages
        }

        try? await Task.sleep(for: .milliseconds(60))
        try await engine.updateReservationPrepStage(
            reservationId: pass.reservation.id,
            stageKey: FoodPreparationStage.preparingInKitchen.backendStageKey,
            note: "กำลังจัดเตรียม"
        )
        try? await Task.sleep(for: .milliseconds(40))
        try await engine.updateReservationPrepStage(
            reservationId: pass.reservation.id,
            stageKey: FoodPreparationStage.readyAtCounter.backendStageKey,
            note: "พร้อมรับที่เคาน์เตอร์"
        )
        let observedStages = try await streamTask.value

        XCTAssertTrue(observedStages.contains(.preparingInKitchen))
        XCTAssertEqual(observedStages.last ?? nil, .readyAtCounter)

        // 3. Verify FoodPreparationSimulationStore syncs server stage immediately
        let simStore = FoodPreparationSimulationStore()
        var syncedReservation = pass.reservation
        syncedReservation.preparationStage = FoodPreparationStage.readyAtCounter
        simStore.syncFromServer(syncedReservation)
        XCTAssertEqual(simStore.stage(for: syncedReservation), .readyAtCounter)
    }

    @MainActor
    func testDiscoverySearchDebouncingRefreshAndPagination() async throws {
        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true, persistence: nil)
        let vm = DiscoveryViewModel(listingRepository: engine, providerRepository: engine)

        // 1. Rapid keystrokes debounce cleanly without committing intermediate partial strings
        vm.updateSearchInput("เ", debounceNanoseconds: 80_000_000)
        vm.updateSearchInput("เบ", debounceNanoseconds: 80_000_000)
        vm.updateSearchInput("เบเกอรี่", debounceNanoseconds: 80_000_000)
        XCTAssertEqual(vm.searchInputText, "เบเกอรี่")
        XCTAssertEqual(vm.smartSearchQuery, "", "Debounced query must not commit synchronously mid-typing")

        try? await Task.sleep(for: .milliseconds(140))
        XCTAssertEqual(vm.smartSearchQuery, "เบเกอรี่", "Final query must commit once debounce settles")

        // Clearing search is instantaneous
        vm.clearSearchImmediately()
        XCTAssertEqual(vm.searchInputText, "")
        XCTAssertEqual(vm.smartSearchQuery, "")

        // 2. Pull-to-refresh hydrates listings, city snapshot, and partner providers concurrently
        await vm.refreshFeed()
        XCTAssertFalse(vm.listings.isEmpty)
        XCTAssertFalse(vm.approvedProviders.isEmpty)
        XCTAssertFalse(vm.allCityListings.isEmpty)

        // 3. Cursor pagination fetches subsequent slices without duplicates
        let firstPage = try await engine.fetchListingsPage(filter: vm.filter, limit: 10, cursor: nil)
        XCTAssertEqual(firstPage.items.count, 10)
        XCTAssertTrue(firstPage.hasMore)
        let secondPage = try await engine.fetchListingsPage(filter: vm.filter, limit: 10, cursor: firstPage.nextCursor)
        XCTAssertFalse(secondPage.items.isEmpty)
        let firstIds = Set(firstPage.items.map { $0.id })
        let secondIds = Set(secondPage.items.map { $0.id })
        XCTAssertTrue(firstIds.intersection(secondIds).isEmpty, "Cursor pagination pages must never duplicate items")
    }

    @MainActor
    func testPromptPayQRPhotoExporterRendersHighResThaiSlipImage() throws {
        let mgr = PromptPayPaymentManager(seedPilotTransactions: false, defaults: nil)
        let now = Date()
        let listing = FoodListing(
            id: "list_qr_export_1",
            providerId: "prov_samyan_bake",
            providerOwnerUid: "owner_1",
            providerName: "สามย่าน บัตเตอร์เบค",
            cityId: PilotCity.bangkok.id,
            zoneId: "pathumwan",
            pickupAddress: "สามย่าน มิตรทาวน์",
            pickupInstructions: "รับที่เคาน์เตอร์หน้าประตู",
            coordinate: GeoCoordinate(latitude: 13.7335, longitude: 100.5285),
            title: "ชอร์ตเค้กสตรอว์เบอร์รีครีมสดญี่ปุ่น",
            description: "สดใหม่วันนี้",
            category: .bakery,
            imagePaths: ["demo/cake.jpg"],
            priceMode: .discounted,
            originalPriceSatang: 14000,
            offerPriceSatang: 6500,
            totalQuantity: 4,
            availableQuantity: 2,
            pickedUpQuantity: 0,
            preparedAt: now.addingTimeInterval(-3600),
            pickupStartAt: now,
            pickupEndAt: now.addingTimeInterval(7200),
            storageMethod: .chilledBelow5C,
            storageAttestation: true,
            allergenDisclosure: ["นมวัว", "กลูเตน"],
            allergenUnknown: false,
            status: .published,
            createdAt: now
        )
        let tx = mgr.createPendingCheckout(listing: listing, quantity: 1, seekerUid: "seeker_1")
        let rendered = try XCTUnwrap(PromptPayQRPhotoExporter.renderSlipImage(for: tx, scale: 2.0))
        let pixelWidth = rendered.size.width * rendered.scale
        let pixelHeight = rendered.size.height * rendered.scale
        XCTAssertGreaterThanOrEqual(pixelWidth, 700, "Rendered Thai PromptPay slip must be high-res for banking app scan")
        XCTAssertGreaterThanOrEqual(pixelHeight, 900)
    }

    @MainActor
    func testPickupQRBrightnessControllerBoostsZoomsAndRestoresSafely() {
        final class MockBrightnessAdapter: ScreenBrightnessAdjusting {
            var brightness: CGFloat
            init(_ initial: CGFloat) { self.brightness = initial }
        }

        // Standard dimmed device: boost -> zoom -> restore back to exact saved original
        let mock = MockBrightnessAdapter(0.35)
        let controller = PickupQRBrightnessController(adapter: mock)

        controller.boostForQR(targetLevel: 0.92)
        XCTAssertTrue(controller.isBoosted)
        XCTAssertEqual(controller.savedOriginalBrightness ?? -1, 0.35, accuracy: 0.001)
        XCTAssertEqual(mock.brightness, 0.92, accuracy: 0.001)

        controller.boostForZoomedQR()
        XCTAssertEqual(controller.savedOriginalBrightness ?? -1, 0.35, accuracy: 0.001, "Subsequent zoom boost must not overwrite saved original brightness")
        XCTAssertEqual(mock.brightness, 1.0, accuracy: 0.001)

        controller.restoreIfNeeded()
        XCTAssertFalse(controller.isBoosted)
        XCTAssertNil(controller.savedOriginalBrightness)
        XCTAssertEqual(mock.brightness, 0.35, accuracy: 0.001)

        // Already bright device (0.98): must never dim down to 0.92
        let brightMock = MockBrightnessAdapter(0.98)
        let brightController = PickupQRBrightnessController(adapter: brightMock)
        brightController.boostForQR(targetLevel: 0.92)
        XCTAssertEqual(brightMock.brightness, 0.98, accuracy: 0.001)
        brightController.restoreIfNeeded()
        XCTAssertEqual(brightMock.brightness, 0.98, accuracy: 0.001)
    }

    @MainActor
    func testMapPinGroupingByStoreAndSearchThisAreaFiltering() async throws {
        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true, persistence: nil)
        var filter = ListingFilter()
        filter.cityId = PilotCity.bangkok.id
        var allListings: [FoodListing] = []
        for try await batch in engine.observeListings(filter: filter) {
            allListings = batch
            break
        }
        XCTAssertGreaterThan(allListings.count, 10)

        // 1. Multiple dishes from the same merchant collapse cleanly into 1 store pin
        let grouped = MapPinGroupingEngine.groupByStore(allListings)
        let uniqueProviderIds = Set(allListings.map(\.providerId))
        XCTAssertEqual(grouped.count, uniqueProviderIds.count)
        let multiDishStore = try XCTUnwrap(grouped.first { $0.dishCount > 1 })
        XCTAssertEqual(multiDishStore.totalAvailableUnits, multiDishStore.listings.reduce(0) { $0 + $1.availableQuantity })

        // 2. "Search This Area" filters strictly to the visible viewport bounding box
        let focusRegion = MKCoordinateRegion(
            center: multiDishStore.coordinate.clCoordinate,
            span: MKCoordinateSpan(latitudeDelta: 0.012, longitudeDelta: 0.012)
        )
        let scopedGroups = MapPinGroupingEngine.groupByStore(allListings, within: focusRegion)
        XCTAssertTrue(scopedGroups.contains { $0.providerId == multiDishStore.providerId })
        XCTAssertLessThan(scopedGroups.count, grouped.count, "Tight viewport search must exclude distant Bangkok stores")

        // 3. Significant pan detection ignores micro-jitter and triggers on real pan
        let tinyJitter = MKCoordinateRegion(
            center: CLLocationCoordinate2D(
                latitude: focusRegion.center.latitude + 0.0002,
                longitude: focusRegion.center.longitude + 0.0002
            ),
            span: focusRegion.span
        )
        XCTAssertFalse(MapPinGroupingEngine.hasRegionSignificantlyChanged(from: focusRegion, to: tinyJitter))

        let pannedRegion = MKCoordinateRegion(
            center: CLLocationCoordinate2D(
                latitude: focusRegion.center.latitude + 0.025,
                longitude: focusRegion.center.longitude + 0.025
            ),
            span: focusRegion.span
        )
        XCTAssertTrue(MapPinGroupingEngine.hasRegionSignificantlyChanged(from: focusRegion, to: pannedRegion))
    }

    @MainActor
    func testDinerArrivalPingEndToEndRepositoryAndRealTimeStream() async throws {
        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true, persistence: nil)
        _ = try await engine.signIn(email: "seeker@foodloop.app", password: "foodloop123")

        var filter = ListingFilter()
        filter.cityId = PilotCity.bangkok.id
        var allListings: [FoodListing] = []
        for try await batch in engine.observeListings(filter: filter) {
            allListings = batch
            break
        }
        let target = try XCTUnwrap(allListings.first { $0.isBookable() })
        let pass = try await engine.createReservation(
            listingId: target.id,
            quantity: 1,
            requestId: "arrival-stream-\(UUID().uuidString)"
        )

        let streamTask = Task<[DinerArrivalStatus?], Error> {
            var statuses: [DinerArrivalStatus?] = []
            for try await updated in engine.observeReservation(id: pass.reservation.id) {
                statuses.append(updated.dinerArrivalStatus)
                if updated.dinerArrivalStatus == .runningLate10Min { break }
            }
            return statuses
        }

        try? await Task.sleep(for: .milliseconds(60))
        let firstPing = try await engine.sendDinerArrivalPing(reservationId: pass.reservation.id, status: .onMyWay5Min)
        XCTAssertEqual(firstPing.dinerArrivalStatus, .onMyWay5Min)
        XCTAssertNotNil(firstPing.dinerArrivalUpdatedAt)

        try? await Task.sleep(for: .milliseconds(40))
        let latePing = try await engine.sendDinerArrivalPing(reservationId: pass.reservation.id, status: .runningLate10Min)
        XCTAssertEqual(latePing.dinerArrivalStatus, .runningLate10Min)

        let received = try await streamTask.value
        XCTAssertTrue(received.contains(.onMyWay5Min))
        XCTAssertEqual(received.last ?? nil, .runningLate10Min)

        // Switching to merchant account cannot spoof diner arrival ping
        _ = try await engine.signIn(email: "merchant@foodloop.app", password: "foodloop123")
        do {
            _ = try await engine.sendDinerArrivalPing(reservationId: pass.reservation.id, status: .arrivedAtCounter)
            XCTFail("Expected non-owner diner arrival ping to throw permissionDenied")
        } catch {
            XCTAssertTrue(error is FoodLoopError)
        }
    }

    @MainActor
    func testKDSOrderAlertAudioManagerTriggersChimeOnNewOrdersOnlyAndRespectsMute() {
        final class MockSoundPlayer: KDSAlertSoundPlaying {
            var chimes = 0
            var haptics = 0
            func playNewOrderChime() { chimes += 1 }
            func playNewOrderHaptic() { haptics += 1 }
        }

        let mockPlayer = MockSoundPlayer()
        let manager = KDSOrderAlertAudioManager(soundPlayer: mockPlayer, defaults: nil)
        XCTAssertTrue(manager.isSoundEnabled)

        func makeOrder(_ id: String) -> Reservation {
            let now = Date()
            return Reservation(
                id: id,
                referenceCode: "#FL-\(id)",
                listingId: "lst_1",
                listingTitle: "Croissant",
                providerId: "prov_1",
                providerOwnerUid: "owner_1",
                providerName: "Store",
                pickupAddress: "Bangkok",
                pickupInstructions: "Counter",
                seekerUid: "seeker_1",
                quantity: 1,
                status: .confirmed,
                priceMode: .discounted,
                amountDueSatang: 4500,
                pickupStartAt: now,
                pickupEndAt: now.addingTimeInterval(3600),
                requestId: "req_\(id)",
                cancellationReason: nil,
                stockReturned: false,
                createdAt: now,
                pickedUpAt: nil
            )
        }

        // Initial hydration seeds silently (0 chimes)
        let initialNew = manager.processReservationsSnapshot([makeOrder("1")])
        XCTAssertTrue(initialNew.isEmpty)
        XCTAssertEqual(mockPlayer.chimes, 0)
        XCTAssertEqual(mockPlayer.haptics, 0)

        // New order arrives -> 1 chime + 1 haptic
        let firstArrival = manager.processReservationsSnapshot([makeOrder("1"), makeOrder("2")])
        XCTAssertEqual(firstArrival.map(\.id), ["2"])
        XCTAssertEqual(mockPlayer.chimes, 1)
        XCTAssertEqual(mockPlayer.haptics, 1)

        // Duplicate snapshot triggers no extra alert
        _ = manager.processReservationsSnapshot([makeOrder("1"), makeOrder("2")])
        XCTAssertEqual(mockPlayer.chimes, 1)
        XCTAssertEqual(mockPlayer.haptics, 1)

        // Muted mode -> haptic still fires, audio chime stays silent
        manager.isSoundEnabled = false
        let mutedArrival = manager.processReservationsSnapshot([makeOrder("1"), makeOrder("2"), makeOrder("3")])
        XCTAssertEqual(mutedArrival.map(\.id), ["3"])
        XCTAssertEqual(mockPlayer.chimes, 1, "Audio chime must stay muted when isSoundEnabled == false")
        XCTAssertEqual(mockPlayer.haptics, 2, "Haptic cue should still alert staff silently")
    }

    @MainActor
    func testOptimisticListingAndKDSStageUpdatesWithRollbackOnFailure() async throws {
        struct FailingListingRepo: ListingRepository {
            let base: InMemoryFoodLoopEngine
            func observeListings(filter: ListingFilter) -> AsyncThrowingStream<[FoodListing], Error> { base.observeListings(filter: filter) }
            func fetchListingsPage(filter: ListingFilter, limit: Int, cursor: String?) async throws -> ListingPage { try await base.fetchListingsPage(filter: filter, limit: limit, cursor: cursor) }
            func fetchNearbyListings(center: GeoCoordinate, radiusMeters: Double, limit: Int) async throws -> [FoodListing] { try await base.fetchNearbyListings(center: center, radiusMeters: radiusMeters, limit: limit) }
            func observeProviderListings(ownerUid: String) -> AsyncThrowingStream<[FoodListing], Error> { base.observeProviderListings(ownerUid: ownerUid) }
            func fetchListing(id: String) async throws -> FoodListing { try await base.fetchListing(id: id) }
            func uploadListingPhoto(ownerUid: String, jpegData: Data) async throws -> String { try await base.uploadListingPhoto(ownerUid: ownerUid, jpegData: jpegData) }
            func publishListing(_ input: CreateListingInput) async throws -> FoodListing { try await base.publishListing(input) }
            func updateListing(id: String, totalQuantity: Int?, status: ListingStatus?, reason: String?) async throws -> FoodListing {
                throw FoodLoopError.unexpected("Simulated kitchen Wi-Fi drop")
            }
            func updateListing(id: String, totalQuantity: Int?, status: ListingStatus?, offerPriceSatang: Int?, pickupEndAt: Date?, reason: String?) async throws -> FoodListing {
                throw FoodLoopError.unexpected("Simulated kitchen Wi-Fi drop")
            }
        }

        struct FailingPrepStageResRepo: ReservationRepository {
            let base: InMemoryFoodLoopEngine
            func createReservation(listingId: String, quantity: Int, requestId: String) async throws -> PickupPass { try await base.createReservation(listingId: listingId, quantity: quantity, requestId: requestId) }
            func cancelReservation(id: String, reason: String, requestId: String) async throws -> Reservation { try await base.cancelReservation(id: id, reason: reason, requestId: requestId) }
            func observeMyReservations(seekerUid: String) -> AsyncThrowingStream<[Reservation], Error> { base.observeMyReservations(seekerUid: seekerUid) }
            func observeProviderReservations(ownerUid: String) -> AsyncThrowingStream<[Reservation], Error> { base.observeProviderReservations(ownerUid: ownerUid) }
            func completePickup(rawToken: String?, referenceCode: String?) async throws -> PickupVerificationResult { try await base.completePickup(rawToken: rawToken, referenceCode: referenceCode) }
            func cachedPickupToken(for reservationId: String) async -> String? { await base.cachedPickupToken(for: reservationId) }
            func updateReservationPrepStage(reservationId: String, stageKey: String, note: String?) async throws {
                throw FoodLoopError.unexpected("Simulated KDS sync timeout")
            }
        }

        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true, persistence: nil)
        let merchant = try await engine.signIn(email: "merchant@foodloop.app", password: "foodloop123")
        let fetchedProvider = try await engine.fetchMyProvider(ownerUid: merchant.id)
        let provider = try XCTUnwrap(fetchedProvider)

        let failingDeps = FoodLoopDependencies(
            authRepository: engine,
            providerRepository: engine,
            listingRepository: FailingListingRepo(base: engine),
            reservationRepository: FailingPrepStageResRepo(base: engine),
            impactRepository: engine,
            reportRepository: engine,
            isUsingLocalPilotEngine: true
        )
        let vm = ProviderWorkspaceViewModel(dependencies: failingDeps)
        await vm.refreshWorkspace(ownerUid: merchant.id, providerId: provider.id)

        let target = try XCTUnwrap(vm.listings.first)
        let originalQty = target.totalQuantity
        let ok = await vm.updateListingDetails(target, totalQuantity: originalQty + 3, offerPriceSatang: nil, pickupEndAt: nil)
        XCTAssertFalse(ok, "Update must fail on simulated network drop")
        XCTAssertEqual(vm.listings.first(where: { $0.id == target.id })?.totalQuantity, originalQty, "Optimistic quantity update must roll back on error")
        XCTAssertNotNil(vm.errorMessage)

        let simStore = FoodPreparationSimulationStore()
        if let pendingRes = vm.pendingReservations.first {
            simStore.setStage(.orderReceived, for: pendingRes.id)
            let resultingStage = await vm.advanceKDSStage(for: pendingRes, simStore: simStore)
            XCTAssertEqual(resultingStage, .orderReceived, "Optimistic KDS stage advance must roll back when backend call fails")
            XCTAssertEqual(simStore.stage(for: pendingRes), .orderReceived)
        }
    }

    @MainActor
    func testRealTimePriceAndPickupCutoffUpdatePropagatesToLiveListingStream() async throws {
        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true, persistence: nil)
        let merchant = try await engine.signIn(email: "merchant@foodloop.app", password: "foodloop123")
        var merchantListings: [FoodListing] = []
        for try await batch in engine.observeProviderListings(ownerUid: merchant.id) {
            merchantListings = batch
            break
        }
        let target = try XCTUnwrap(merchantListings.first { $0.priceMode == .discounted && ($0.originalPriceSatang ?? 0) > 3000 })
        let loweredPrice = max(500, target.offerPriceSatang - 1000)
        let extendedEnd = target.pickupEndAt.addingTimeInterval(30 * 60)

        let streamTask = Task<[Int], Error> {
            var prices: [Int] = []
            for try await updated in engine.observeListing(id: target.id) {
                prices.append(updated.offerPriceSatang)
                if updated.offerPriceSatang == loweredPrice { break }
            }
            return prices
        }

        try? await Task.sleep(for: .milliseconds(60))
        let updated = try await engine.updateListing(
            id: target.id,
            totalQuantity: nil,
            status: nil,
            offerPriceSatang: loweredPrice,
            pickupEndAt: extendedEnd,
            reason: "Evening markdown"
        )
        XCTAssertEqual(updated.offerPriceSatang, loweredPrice)
        XCTAssertEqual(updated.pickupEndAt.timeIntervalSince1970, extendedEnd.timeIntervalSince1970, accuracy: 1.0)

        let streamedPrices = try await streamTask.value
        XCTAssertEqual(streamedPrices.last, loweredPrice)

        // Rejects offer price >= original price (T-03 invariant)
        if let orig = target.originalPriceSatang {
            do {
                _ = try await engine.updateListing(
                    id: target.id,
                    totalQuantity: nil,
                    status: nil,
                    offerPriceSatang: orig,
                    pickupEndAt: nil,
                    reason: nil
                )
                XCTFail("Expected T-03 violation when offerPriceSatang >= originalPriceSatang")
            } catch {
                XCTAssertTrue(error is FoodLoopError)
            }
        }
    }

    @MainActor
    func testSameStoreMultiItemBasketRulesAndAtomicCheckout() async throws {
        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true, persistence: nil)
        _ = try await engine.signIn(email: "seeker@foodloop.app", password: "foodloop123")

        var filter = ListingFilter()
        filter.cityId = PilotCity.bangkok.id
        var allListings: [FoodListing] = []
        for try await batch in engine.observeListings(filter: filter) {
            allListings = batch
            break
        }

        // Find a store with >= 2 bookable dishes + a dish from another store
        let grouped = Dictionary(grouping: allListings.filter { $0.isBookable() && $0.availableQuantity >= 2 }, by: \.providerId)
        let multiPair = try XCTUnwrap(grouped.first { $0.value.count >= 2 })
        let dishA = multiPair.value[0]
        let dishB = multiPair.value[1]
        let otherStoreDish = try XCTUnwrap(allListings.first { $0.providerId != multiPair.key && $0.isBookable() })

        let basket = SameStoreBasketStore()
        XCTAssertEqual(basket.add(listing: dishA, quantity: 1), .added(newQuantity: 1))
        XCTAssertEqual(basket.add(listing: dishB, quantity: 2), .added(newQuantity: 2))
        XCTAssertEqual(basket.distinctDishCount, 2)
        XCTAssertEqual(basket.totalItemCount, 3)

        // Adding a dish from a different store triggers store-switch prompt without mutating current basket
        let switchOutcome = basket.add(listing: otherStoreDish, quantity: 1)
        if case .requiresStoreSwitch(let existingName, let newName) = switchOutcome {
            XCTAssertEqual(existingName, dishA.providerName)
            XCTAssertEqual(newName, otherStoreDish.providerName)
        } else {
            XCTFail("Expected .requiresStoreSwitch when adding dish from another store")
        }
        XCTAssertEqual(basket.distinctDishCount, 2)

        // Atomic checkout reserves both dishes and clears basket
        let reserveUseCase = ReserveFoodUseCase(reservationRepository: engine)
        let passes = try await basket.checkoutAll(using: reserveUseCase)
        XCTAssertEqual(passes.count, 2)
        XCTAssertTrue(basket.isEmpty, "Basket must be cleared after all lines succeed")

        let updatedDishA = try await engine.fetchListing(id: dishA.id)
        let updatedDishB = try await engine.fetchListing(id: dishB.id)
        XCTAssertEqual(updatedDishA.availableQuantity, dishA.availableQuantity - 1)
        XCTAssertEqual(updatedDishB.availableQuantity, dishB.availableQuantity - 2)
    }
}
