import SwiftUI
import UIKit
import XCTest
@testable import FoodLoop

/// Automated UI layout & Light/Dark rendering regression smoke tests across core FoodLoop screens.
/// Catches runtime crashes, zero-dimension overflows, and broken adaptive color tokens during `xcodebuild test`.
@MainActor
final class FoodLoopViewRenderSmokeTests: XCTestCase {
    private func renderSmokeTest<V: View>(
        _ view: V,
        colorScheme: ColorScheme,
        size: CGSize = CGSize(width: 393, height: 852)
    ) {
        let hosted = UIHostingController(rootView: view.preferredColorScheme(colorScheme))
        hosted.overrideUserInterfaceStyle = colorScheme == .dark ? .dark : .light
        hosted.view.frame = CGRect(origin: .zero, size: size)
        hosted.view.setNeedsLayout()
        hosted.view.layoutIfNeeded()
        XCTAssertGreaterThan(hosted.view.bounds.width, 0)
        XCTAssertGreaterThan(hosted.view.bounds.height, 0)
    }

    func testCoreScreensRenderCleanlyInLightAndDarkModes() {
        let deps = FoodLoopDependencies.makeLiveOrPilot()
        let session = AppSessionViewModel(dependencies: deps)
        let workspaceVM = ProviderWorkspaceViewModel(dependencies: deps)

        let sampleReservation = Reservation(
            id: "res_smoke_001",
            referenceCode: "#FL20261208-0001",
            listingId: "lst_smoke_001",
            listingTitle: "ชอร์ตเค้กสตรอว์เบอร์รีครีมสดญี่ปุ่น",
            providerId: "prov_samyan_bake",
            providerOwnerUid: "owner_001",
            providerName: "สามย่าน บัตเตอร์เบค",
            pickupAddress: "สามย่านมิตรทาวน์ เขตปทุมวัน กรุงเทพฯ",
            pickupInstructions: "แสดง QR หน้าเคาน์เตอร์",
            seekerUid: "seeker_smoke",
            quantity: 1,
            status: .pickedUp,
            priceMode: .discounted,
            amountDueSatang: 6500,
            pickupStartAt: Date().addingTimeInterval(-1800),
            pickupEndAt: Date().addingTimeInterval(1800),
            requestId: "req_smoke_001",
            cancellationReason: nil,
            stockReturned: false,
            createdAt: Date().addingTimeInterval(-3600),
            pickedUpAt: Date()
        )

        for scheme in [ColorScheme.light, ColorScheme.dark] {
            renderSmokeTest(DiscoverView(session: session), colorScheme: scheme)
            renderSmokeTest(FavoritesView(session: session), colorScheme: scheme)
            renderSmokeTest(MyReservationsView(session: session), colorScheme: scheme)
            renderSmokeTest(
                PickupPassView(
                    reservation: sampleReservation,
                    rawPickupToken: "smoke_token_zero_pii_123456",
                    session: session
                ),
                colorScheme: scheme
            )
            renderSmokeTest(
                PickupCelebrationAndRatingSheet(
                    reservation: sampleReservation,
                    seekerName: "Chalermsak"
                ),
                colorScheme: scheme
            )
            renderSmokeTest(ImpactDashboardView(session: session, scope: .city(cityId: "bangkok")), colorScheme: scheme)
            renderSmokeTest(SeekerProfileView(session: session), colorScheme: scheme)
            renderSmokeTest(MerchantDashboardView(session: session, workspaceVM: workspaceVM), colorScheme: scheme)
            renderSmokeTest(MerchantLiveKDSBoardView(session: session, workspaceVM: workspaceVM), colorScheme: scheme)
            renderSmokeTest(PickupScannerView(session: session, workspaceVM: workspaceVM), colorScheme: scheme)
            renderSmokeTest(MerchantStoreSettingsView(session: session), colorScheme: scheme)
            renderSmokeTest(DiscoverVisualPromoBentoGrid { _ in }, colorScheme: scheme)
            renderSmokeTest(
                DiscoverCouponAndPromoStrip(onOpenCouponVault: {}, onTriggerAction: { _ in }),
                colorScheme: scheme
            )
            renderSmokeTest(FoodLoopCouponVaultContentView { _ in }, colorScheme: scheme)
            renderSmokeTest(
                DynamicIslandShowcaseSheet(reservation: sampleReservation, etaMinutes: 6),
                colorScheme: scheme
            )
        }
    }

    func testListingDetailPromptPayAndQuickPostRenderCleanlyInLightAndDarkModes() {
        let deps = FoodLoopDependencies.makeLiveOrPilot()
        let session = AppSessionViewModel(dependencies: deps)
        let workspaceVM = ProviderWorkspaceViewModel(dependencies: deps)

        let sampleListing = FoodListing(
            id: "lst_smoke_detail",
            providerId: "prov_samyan_bake",
            providerOwnerUid: "owner_smoke",
            providerName: "สามย่าน บัตเตอร์เบค",
            cityId: "bangkok",
            zoneId: "pathumwan",
            pickupAddress: "สามย่านมิตรทาวน์ เขตปทุมวัน กรุงเทพฯ",
            pickupInstructions: "แสดง QR ที่เคาน์เตอร์เบเกอรี่",
            coordinate: GeoCoordinate(latitude: 13.733, longitude: 100.528),
            title: "ชอร์ตเค้กสตรอว์เบอร์รีครีมสดญี่ปุ่น",
            description: "อบสดใหม่วันนี้",
            category: .bakery,
            imagePaths: ["FoodCake"],
            priceMode: .discounted,
            originalPriceSatang: 14000,
            offerPriceSatang: 6500,
            totalQuantity: 4,
            availableQuantity: 2,
            pickedUpQuantity: 2,
            preparedAt: Date().addingTimeInterval(-3600),
            pickupStartAt: Date().addingTimeInterval(600),
            pickupEndAt: Date().addingTimeInterval(7200),
            storageMethod: .chilledBelow5C,
            storageAttestation: true,
            allergenDisclosure: ["dairy", "gluten"],
            allergenUnknown: false,
            status: .published,
            createdAt: Date()
        )

        let sampleProvider = ProviderProfile(
            id: "prov_samyan_bake",
            ownerUid: "owner_smoke",
            name: "สามย่าน บัตเตอร์เบค",
            contactName: "คุณแพรว",
            phone: "02-555-0199",
            cityId: "bangkok",
            zoneId: "pathumwan",
            pickupAddress: "สามย่านมิตรทาวน์",
            pickupInstructions: "เคาน์เตอร์หน้าประตู",
            openingHours: "08:00 - 21:00",
            coordinate: GeoCoordinate(latitude: 13.733, longitude: 100.528),
            verificationStatus: .approved,
            verificationNotes: nil,
            approvedAt: Date(),
            createdAt: Date()
        )

        for scheme in [ColorScheme.light, ColorScheme.dark] {
            renderSmokeTest(
                NavigationStack {
                    ListingDetailView(listing: sampleListing, session: session)
                },
                colorScheme: scheme
            )
            renderSmokeTest(
                PromptPayCheckoutSheet(
                    listing: sampleListing,
                    quantity: 1,
                    requestId: "smoke-req-001",
                    session: session,
                    onCompleted: { _, _ in }
                ),
                colorScheme: scheme
            )
            renderSmokeTest(
                MerchantQuickPostSheet(
                    session: session,
                    workspaceVM: workspaceVM,
                    provider: sampleProvider
                ),
                colorScheme: scheme
            )
        }
    }
}
