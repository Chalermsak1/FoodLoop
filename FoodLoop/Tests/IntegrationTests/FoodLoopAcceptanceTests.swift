@testable import FoodLoop
import XCTest

final class FoodLoopAcceptanceTests: XCTestCase {
    func testT01_UnapprovedProviderCannotPublish() async throws {
        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true)
        _ = try await engine.signUp(
            displayName: "เจ้าของร้านใหม่",
            email: "newstore@foodloop.app",
            password: "password123",
            consentVersion: PilotPolicy.consentVersion
        )

        let pending = try await engine.submitApplication(
            ProviderApplicationInput(
                name: "ร้านใหม่รอตรวจสอบ",
                contactName: "คุณบี",
                phone: "0819998888",
                cityId: "bangkok",
                zoneId: "silom",
                pickupAddress: "10 สีลม กรุงเทพฯ",
                pickupInstructions: "หน้าร้าน",
                openingHours: "10:00-20:00",
                coordinate: GeoCoordinate(latitude: 13.726, longitude: 100.523)
            )
        )
        XCTAssertEqual(pending.verificationStatus, .pending)

        let now = await engine.currentTime()
        do {
            _ = try await engine.publishListing(
                CreateListingInput(
                    providerId: pending.id,
                    title: "ข้าวกล่อง",
                    description: "ข้าวกล่องสดใหม่",
                    category: .cookedMeal,
                    imagePaths: ["demo/box.jpg"],
                    priceMode: .free,
                    originalPriceSatang: nil,
                    offerPriceSatang: 0,
                    totalQuantity: 5,
                    preparedAt: now.addingTimeInterval(-600),
                    pickupStartAt: now.addingTimeInterval(600),
                    pickupEndAt: now.addingTimeInterval(5400),
                    storageMethod: .hotAbove63C,
                    storageAttestation: true,
                    allergenDisclosure: ["ไข่"],
                    allergenUnknown: false
                )
            )
            XCTFail("Unapproved provider must be rejected from publishing")
        } catch let err as FoodLoopError {
            if case .permissionDenied = err {
                // Expected
            } else {
                XCTFail("Expected permissionDenied, got \(err)")
            }
        }
    }

    func testT04_T05_T08_T09_T13_EndToEndAtomicBookingAndQRReplay() async throws {
        let engine = InMemoryFoodLoopEngine(seedBangkokPilotData: true)

        // 1. Approved merchant publishes 1-unit listing
        _ = try await engine.signIn(email: "merchant@foodloop.app", password: "foodloop123")
        let now = await engine.currentTime()
        let listing = try await engine.publishListing(
            CreateListingInput(
                providerId: "prov_kruajaidee",
                title: "ข้าวกล่องชุดสุดท้าย",
                description: "อาหารปรุงสุกวันนี้",
                category: .cookedMeal,
                imagePaths: ["demo/last.jpg"],
                priceMode: .discounted,
                originalPriceSatang: 8000,
                offerPriceSatang: 4000,
                totalQuantity: 1,
                preparedAt: now.addingTimeInterval(-900),
                pickupStartAt: now.addingTimeInterval(900),
                pickupEndAt: now.addingTimeInterval(5400),
                storageMethod: .hotAbove63C,
                storageAttestation: true,
                allergenDisclosure: ["ไข่"],
                allergenUnknown: false
            )
        )

        // 2. T-04 & T-05: Seeker reserves final unit with idempotent retry
        _ = try await engine.signIn(email: "seeker@foodloop.app", password: "foodloop123")
        let pass = try await engine.createReservation(
            listingId: listing.id,
            quantity: 1,
            requestId: "swift-idem-req-001"
        )
        let retryPass = try await engine.createReservation(
            listingId: listing.id,
            quantity: 1,
            requestId: "swift-idem-req-001"
        )
        XCTAssertTrue(retryPass.isIdempotentReplay)
        XCTAssertEqual(retryPass.reservation.id, pass.reservation.id)
        XCTAssertEqual(retryPass.rawPickupToken, pass.rawPickupToken)

        // Second distinct booking on sold-out item MUST fail
        do {
            _ = try await engine.createReservation(
                listingId: listing.id,
                quantity: 1,
                requestId: "swift-oversell-attempt-002"
            )
            XCTFail("Oversell attempt must fail")
        } catch {
            // Expected sold-out rejection
        }

        // 3. T-08: Wrong merchant scans QR -> INVALID
        _ = try await engine.signIn(email: "siam@foodloop.app", password: "foodloop123")
        let wrongStoreResult = try await engine.completePickup(rawToken: pass.rawPickupToken, referenceCode: nil)
        XCTAssertEqual(wrongStoreResult.outcome, .invalid)

        // 4. Owning merchant scans QR -> VALID once; replay -> ALREADY_USED (T-09)
        _ = try await engine.signIn(email: "merchant@foodloop.app", password: "foodloop123")
        let beforeImpact = try await engine.fetchProviderImpact(providerId: "prov_kruajaidee")

        let validResult = try await engine.completePickup(rawToken: pass.rawPickupToken, referenceCode: nil)
        XCTAssertEqual(validResult.outcome, .valid)

        let afterFirstScan = try await engine.fetchProviderImpact(providerId: "prov_kruajaidee")
        XCTAssertEqual(afterFirstScan.totalUnits, beforeImpact.totalUnits + 1)

        let replayResult = try await engine.completePickup(rawToken: pass.rawPickupToken, referenceCode: nil)
        XCTAssertEqual(replayResult.outcome, .alreadyUsed)

        let afterReplay = try await engine.fetchProviderImpact(providerId: "prov_kruajaidee")
        XCTAssertEqual(afterReplay.totalUnits, afterFirstScan.totalUnits, "Replay must NEVER double-count impact")

        // 5. T-13: Admin suspends provider -> blocks new reservations on active listings
        _ = try await engine.signIn(email: "admin@foodloop.app", password: "foodloop123")
        try await engine.pauseTarget(targetType: "provider", targetId: "prov_kruajaidee", reason: "Safety audit pause")

        _ = try await engine.signIn(email: "seeker@foodloop.app", password: "foodloop123")
        do {
            _ = try await engine.createReservation(
                listingId: "list_krapow",
                quantity: 1,
                requestId: "swift-post-suspend-003"
            )
            XCTFail("Suspended provider must not accept new reservations")
        } catch {
            // Expected precondition failure
        }
    }
}
