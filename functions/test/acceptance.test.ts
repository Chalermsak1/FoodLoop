import assert from "node:assert/strict";
import { describe, it } from "node:test";
import { InMemoryTransactionalStore } from "../src/services/dataStore";
import { CallerContext, FoodLoopService } from "../src/services/foodLoopService";
import {
  AuditEventDoc,
  FoodListingDoc,
  ImpactEventDoc,
  ImpactSummaryDoc,
  ProviderDoc,
  PublishListingInput,
  ReservationDoc
} from "../src/types";
import { DomainError } from "../src/validators";

const ADMIN: CallerContext = { uid: "admin_1", role: "admin" };
const PROVIDER_A: CallerContext = { uid: "owner_a", role: "seeker" };
const PROVIDER_B: CallerContext = { uid: "owner_b", role: "seeker" };
const SEEKER_1: CallerContext = { uid: "seeker_1", role: "seeker" };
const SEEKER_2: CallerContext = { uid: "seeker_2", role: "seeker" };

async function setupApprovedProvider(
  service: FoodLoopService,
  owner: CallerContext,
  name: string
) {
  const pending = await service.submitProviderApplication(owner, {
    name,
    contactName: "คุณสมชาย",
    phone: "0812345678",
    cityId: "bangkok",
    zoneId: "pathumwan",
    pickupAddress: "123 ถนนพระราม 1 เขตปทุมวัน กรุงเทพฯ",
    pickupInstructions: "รับที่เคาน์เตอร์หน้าร้าน",
    openingHours: "10:00-21:00",
    geoPoint: { latitude: 13.7465, longitude: 100.5347 }
  });
  return service.approveProvider(ADMIN, {
    providerId: pending.id,
    decision: "approved",
    reason: "Verified storefront and food handling checklist"
  });
}

function makeListingInput(
  providerId: string,
  nowMs: number,
  overrides: Partial<PublishListingInput> = {}
): PublishListingInput {
  return {
    providerId,
    title: "ข้าวมันไก่ย่าง",
    description: "ข้าวมันไก่พร้อมน้ำจิ้มสูตรพิเศษ ปรุงสดวันนี้",
    category: "cooked_meal",
    imagePaths: ["listings/owner_a/list_1/photo.jpg"],
    priceMode: "discounted",
    originalPriceSatang: 9000, // 90 THB
    offerPriceSatang: 4500, // 45 THB
    totalQuantity: 5,
    preparedAt: nowMs - 30 * 60_000,
    pickupStartAt: nowMs + 30 * 60_000,
    pickupEndAt: nowMs + 150 * 60_000,
    storageMethod: "hot_above_63c",
    storageAttestation: true,
    allergenDisclosure: ["ไข่", "ถั่วเหลือง"],
    allergenUnknown: false,
    ...overrides
  };
}

describe("FoodLoop MVP Acceptance Tests (T-01 through T-14)", () => {
  it("T-01: Unapproved provider attempting to publish is rejected by backend", async () => {
    const store = new InMemoryTransactionalStore();
    const service = new FoodLoopService(store);

    const pending = await service.submitProviderApplication(PROVIDER_A, {
      name: "ครัวรอตรวจสอบ",
      contactName: "คุณเอ",
      phone: "0891112222",
      cityId: "bangkok",
      zoneId: "pathumwan",
      pickupAddress: "45 สยามสแควร์ เขตปทุมวัน",
      geoPoint: { latitude: 13.745, longitude: 100.534 }
    });
    assert.equal(pending.verificationStatus, "pending");

    await assert.rejects(
      () => service.publishListing(PROVIDER_A, makeListingInput(pending.id, store.now())),
      (err: unknown) => err instanceof DomainError && err.code === "permission-denied"
    );

    assert.equal(store.listDocs<FoodListingDoc>("foodListings").length, 0);
  });

  it("T-02: FREE listing enforces offerPriceSatang == 0, originalPriceSatang == null, and paymentMode == none", async () => {
    const store = new InMemoryTransactionalStore();
    const service = new FoodLoopService(store);
    const provider = await setupApprovedProvider(service, PROVIDER_A, "ร้านครัวใจดี");

    const freeListing = await service.publishListing(
      PROVIDER_A,
      makeListingInput(provider.id, store.now(), {
        title: "ข้าวเหนียวมะม่วง",
        priceMode: "free",
        originalPriceSatang: null,
        offerPriceSatang: 0
      })
    );

    assert.equal(freeListing.priceMode, "free");
    assert.equal(freeListing.offerPriceSatang, 0);
    assert.equal(freeListing.originalPriceSatang, null);

    const pass = await service.createReservation(SEEKER_1, {
      listingId: freeListing.id,
      quantity: 1,
      requestId: "req-free-0001"
    });
    assert.equal(pass.reservation.amountDueSatang, 0);
    assert.equal(pass.reservation.paymentMode, "none");

    // Reject FREE listing with non-zero price
    await assert.rejects(
      () =>
        service.publishListing(
          PROVIDER_A,
          makeListingInput(provider.id, store.now(), {
            priceMode: "free",
            originalPriceSatang: null,
            offerPriceSatang: 1000
          })
        ),
      (err: unknown) => err instanceof DomainError && err.code === "invalid-argument"
    );
  });

  it("T-03: DISCOUNTED listing with offerPriceSatang >= originalPriceSatang is rejected", async () => {
    const store = new InMemoryTransactionalStore();
    const service = new FoodLoopService(store);
    const provider = await setupApprovedProvider(service, PROVIDER_A, "ร้านครัวบ้านเรา");

    await assert.rejects(
      () =>
        service.publishListing(
          PROVIDER_A,
          makeListingInput(provider.id, store.now(), {
            priceMode: "discounted",
            originalPriceSatang: 6000,
            offerPriceSatang: 6000
          })
        ),
      (err: unknown) => err instanceof DomainError && err.code === "invalid-argument"
    );

    await assert.rejects(
      () =>
        service.publishListing(
          PROVIDER_A,
          makeListingInput(provider.id, store.now(), {
            priceMode: "discounted",
            originalPriceSatang: 5000,
            offerPriceSatang: 6500
          })
        ),
      (err: unknown) => err instanceof DomainError && err.code === "invalid-argument"
    );

    // Valid discounted without original price (no % discount calculation)
    const noOrig = await service.publishListing(
      PROVIDER_A,
      makeListingInput(provider.id, store.now(), {
        priceMode: "discounted",
        originalPriceSatang: null,
        offerPriceSatang: 3900
      })
    );
    assert.equal(noOrig.originalPriceSatang, null);
    assert.equal(noOrig.offerPriceSatang, 3900);
  });

  it("T-04: Concurrent race for the last 1 unit allows exactly 1 winner and never drops stock below 0", async () => {
    const store = new InMemoryTransactionalStore();
    const service = new FoodLoopService(store);
    const provider = await setupApprovedProvider(service, PROVIDER_A, "ร้านอร่อยย่านสยาม");

    const listing = await service.publishListing(
      PROVIDER_A,
      makeListingInput(provider.id, store.now(), { totalQuantity: 1 })
    );

    const results = await Promise.allSettled([
      service.createReservation(SEEKER_1, {
        listingId: listing.id,
        quantity: 1,
        requestId: "race-req-seeker-1"
      }),
      service.createReservation(SEEKER_2, {
        listingId: listing.id,
        quantity: 1,
        requestId: "race-req-seeker-2"
      })
    ]);

    const fulfilled = results.filter((r) => r.status === "fulfilled");
    const rejected = results.filter((r) => r.status === "rejected");

    assert.equal(fulfilled.length, 1, "Exactly one seeker must win the final unit");
    assert.equal(rejected.length, 1, "The second concurrent seeker must be rejected");

    const updatedListing = store.getDoc<FoodListingDoc>("foodListings", listing.id)!;
    assert.equal(updatedListing.availableQuantity, 0);
    assert.equal(updatedListing.status, "sold_out");
    assert.equal(store.listDocs<ReservationDoc>("reservations").length, 1);
  });

  it("T-05 & T-14: Duplicate request / timeout retry with same requestId returns same pass without double-decrement", async () => {
    const store = new InMemoryTransactionalStore();
    const service = new FoodLoopService(store);
    const provider = await setupApprovedProvider(service, PROVIDER_A, "ร้านครัวใจดี");
    const listing = await service.publishListing(
      PROVIDER_A,
      makeListingInput(provider.id, store.now(), { totalQuantity: 5 })
    );

    const first = await service.createReservation(SEEKER_1, {
      listingId: listing.id,
      quantity: 2,
      requestId: "idempotent-req-999"
    });
    assert.equal(first.idempotentReplay, false);

    // Simulate network drop and client retry with exact same requestId
    const retry = await service.createReservation(SEEKER_1, {
      listingId: listing.id,
      quantity: 2,
      requestId: "idempotent-req-999"
    });
    assert.equal(retry.idempotentReplay, true);
    assert.equal(retry.reservation.id, first.reservation.id);
    assert.equal(retry.rawPickupToken, first.rawPickupToken);

    const updatedListing = store.getDoc<FoodListingDoc>("foodListings", listing.id)!;
    assert.equal(updatedListing.availableQuantity, 3, "Stock decremented only once");
    assert.equal(store.listDocs<ReservationDoc>("reservations").length, 1);
  });

  it("T-06: Reservation after pickupEndAt is rejected server-side", async () => {
    const store = new InMemoryTransactionalStore();
    const service = new FoodLoopService(store);
    const provider = await setupApprovedProvider(service, PROVIDER_A, "ร้านครัวใจดี");
    const listing = await service.publishListing(
      PROVIDER_A,
      makeListingInput(provider.id, store.now(), {
        pickupStartAt: store.now() + 10 * 60_000,
        pickupEndAt: store.now() + 60 * 60_000
      })
    );

    // Advance server clock past pickupEndAt
    store.advanceMinutes(61);

    await assert.rejects(
      () =>
        service.createReservation(SEEKER_1, {
          listingId: listing.id,
          quantity: 1,
          requestId: "expired-booking-req"
        }),
      (err: unknown) => err instanceof DomainError && err.code === "failed-precondition"
    );
  });

  it("T-07: Seeker cancellation before pickupStartAt returns stock exactly once; after pickupStartAt does not auto-return", async () => {
    const store = new InMemoryTransactionalStore();
    const service = new FoodLoopService(store);
    const provider = await setupApprovedProvider(service, PROVIDER_A, "ร้านครัวใจดี");
    const listing = await service.publishListing(
      PROVIDER_A,
      makeListingInput(provider.id, store.now(), {
        totalQuantity: 2,
        pickupStartAt: store.now() + 30 * 60_000,
        pickupEndAt: store.now() + 120 * 60_000
      })
    );

    // Reservation 1: cancelled before pickupStartAt
    const res1 = await service.createReservation(SEEKER_1, {
      listingId: listing.id,
      quantity: 2,
      requestId: "cancel-before-start"
    });
    assert.equal(store.getDoc<FoodListingDoc>("foodListings", listing.id)!.status, "sold_out");

    const cancelled1 = await service.cancelReservation(SEEKER_1, {
      reservationId: res1.reservation.id,
      reason: "ติดธุระด่วน",
      requestId: "cancel-op-1"
    });
    assert.equal(cancelled1.status, "cancelled_by_seeker");
    assert.equal(cancelled1.stockReturned, true);
    assert.equal(store.getDoc<FoodListingDoc>("foodListings", listing.id)!.availableQuantity, 2);
    assert.equal(store.getDoc<FoodListingDoc>("foodListings", listing.id)!.status, "published");

    // Re-calling cancel with same requestId must NOT double-return stock
    await service.cancelReservation(SEEKER_1, {
      reservationId: res1.reservation.id,
      reason: "ติดธุระด่วน",
      requestId: "cancel-op-1"
    });
    assert.equal(store.getDoc<FoodListingDoc>("foodListings", listing.id)!.availableQuantity, 2);

    // Reservation 2: cancelled AFTER pickupStartAt -> stock NOT automatically returned
    const res2 = await service.createReservation(SEEKER_2, {
      listingId: listing.id,
      quantity: 1,
      requestId: "cancel-after-start"
    });
    store.advanceMinutes(35);

    const cancelled2 = await service.cancelReservation(SEEKER_2, {
      reservationId: res2.reservation.id,
      reason: "ไปรับไม่ทัน",
      requestId: "cancel-op-2"
    });
    assert.equal(cancelled2.status, "cancelled_by_seeker");
    assert.equal(cancelled2.stockReturned, false);
    assert.equal(store.getDoc<FoodListingDoc>("foodListings", listing.id)!.availableQuantity, 1);
  });

  it("T-08 & T-09: Wrong provider scan returns INVALID; valid scan returns VALID once; replay returns ALREADY_USED with zero double impact", async () => {
    const store = new InMemoryTransactionalStore();
    const service = new FoodLoopService(store);
    const providerA = await setupApprovedProvider(service, PROVIDER_A, "ร้าน A");
    await setupApprovedProvider(service, PROVIDER_B, "ร้าน B");

    const listing = await service.publishListing(
      PROVIDER_A,
      makeListingInput(providerA.id, store.now(), { totalQuantity: 5 })
    );

    const pass = await service.createReservation(SEEKER_1, {
      listingId: listing.id,
      quantity: 2,
      requestId: "pickup-flow-001"
    });

    // T-08: Provider B scans Provider A's QR -> INVALID, state untouched
    const wrongStore = await service.completePickup(PROVIDER_B, {
      rawToken: pass.rawPickupToken
    });
    assert.equal(wrongStore.outcome, "INVALID");
    assert.equal(
      store.getDoc<ReservationDoc>("reservations", pass.reservation.id)!.status,
      "confirmed"
    );
    assert.equal(store.listDocs<ImpactEventDoc>("impactEvents").length, 0);

    // Valid scan by owning Provider A -> VALID
    const valid = await service.completePickup(PROVIDER_A, {
      rawToken: pass.rawPickupToken
    });
    assert.equal(valid.outcome, "VALID");
    assert.equal(valid.receipt?.quantity, 2);
    assert.equal(valid.receipt?.amountDueSatang, 9000);

    const citySummary = store.getDoc<ImpactSummaryDoc>("impactSummaries", "city_bangkok")!;
    assert.equal(citySummary.totalUnits, 2);
    assert.equal(citySummary.discountedUnits, 2);
    assert.equal(citySummary.freeUnits, 0);
    assert.equal(citySummary.completedPickups, 1);

    // T-09: Replay same QR -> ALREADY_USED, impact untouched
    const replay = await service.completePickup(PROVIDER_A, {
      rawToken: pass.rawPickupToken
    });
    assert.equal(replay.outcome, "ALREADY_USED");
    assert.equal(store.listDocs<ImpactEventDoc>("impactEvents").length, 1);
    assert.equal(
      store.getDoc<ImpactSummaryDoc>("impactSummaries", "city_bangkok")!.totalUnits,
      2
    );
  });

  it("QR expired past grace period returns EXPIRED; manual reference fallback works with full backend checks", async () => {
    const store = new InMemoryTransactionalStore();
    const service = new FoodLoopService(store);
    const providerA = await setupApprovedProvider(service, PROVIDER_A, "ร้าน A");

    const listing = await service.publishListing(
      PROVIDER_A,
      makeListingInput(providerA.id, store.now(), {
        totalQuantity: 4,
        pickupStartAt: store.now() + 10 * 60_000,
        pickupEndAt: store.now() + 60 * 60_000
      })
    );

    const pass1 = await service.createReservation(SEEKER_1, {
      listingId: listing.id,
      quantity: 1,
      requestId: "manual-ref-req"
    });
    const pass2 = await service.createReservation(SEEKER_2, {
      listingId: listing.id,
      quantity: 1,
      requestId: "expired-qr-req"
    });

    // Manual reference code fallback succeeds for owning provider
    const manualValid = await service.completePickup(PROVIDER_A, {
      referenceCode: pass1.reservation.referenceCode
    });
    assert.equal(manualValid.outcome, "VALID");

    // Advance past pickupEndAt + 15m grace period -> EXPIRED
    store.advanceMinutes(80);
    const expiredResult = await service.completePickup(PROVIDER_A, {
      rawToken: pass2.rawPickupToken
    });
    assert.equal(expiredResult.outcome, "EXPIRED");
  });

  it("T-12: Allergen disclosure supports explicit allergenUnknown=true and rejects silent empty disclosure", async () => {
    const store = new InMemoryTransactionalStore();
    const service = new FoodLoopService(store);
    const provider = await setupApprovedProvider(service, PROVIDER_A, "ร้านเบเกอรี่");

    // Empty allergens with allergenUnknown=false MUST be rejected (never default to allergen-free)
    await assert.rejects(
      () =>
        service.publishListing(
          PROVIDER_A,
          makeListingInput(provider.id, store.now(), {
            allergenDisclosure: [],
            allergenUnknown: false
          })
        ),
      (err: unknown) => err instanceof DomainError && err.code === "invalid-argument"
    );

    // Explicit allergenUnknown=true succeeds and preserves flag
    const unknownAllergenListing = await service.publishListing(
      PROVIDER_A,
      makeListingInput(provider.id, store.now(), {
        allergenDisclosure: [],
        allergenUnknown: true
      })
    );
    assert.equal(unknownAllergenListing.allergenUnknown, true);
    assert.deepEqual(unknownAllergenListing.allergenDisclosure, []);
  });

  it("T-13: Suspending an active provider blocks new reservations immediately and records audit event", async () => {
    const store = new InMemoryTransactionalStore();
    const service = new FoodLoopService(store);
    const provider = await setupApprovedProvider(service, PROVIDER_A, "ร้านทดสอบ");

    const listing = await service.publishListing(
      PROVIDER_A,
      makeListingInput(provider.id, store.now(), { totalQuantity: 5 })
    );

    // Seeker reports food safety concern
    const report = await service.reportListingOrProvider(SEEKER_1, {
      targetType: "provider",
      targetId: provider.id,
      reason: "Food safety concern",
      description: "Packaging appeared unsealed at pickup counter."
    });
    assert.equal(report.status, "open");

    // Admin suspends provider
    const pauseResult = await service.pauseProviderOrListing(ADMIN, {
      targetType: "provider",
      targetId: provider.id,
      reason: "Investigating reported packaging incident"
    });
    assert.equal(pauseResult.status, "suspended");

    // New reservation against still-active listing MUST be blocked
    await assert.rejects(
      () =>
        service.createReservation(SEEKER_2, {
          listingId: listing.id,
          quantity: 1,
          requestId: "after-suspend-req"
        }),
      (err: unknown) => err instanceof DomainError && err.code === "failed-precondition"
    );

    // Verify audit trail captured moderation event
    const audits = store.listDocs<AuditEventDoc>("auditEvents");
    assert.ok(
      audits.some((a) => a.action === "suspend_provider" && a.targetId === provider.id),
      "Suspend action must write auditEvents record"
    );
  });

  it("Listing quantity adjustment cannot drop below already reserved units", async () => {
    const store = new InMemoryTransactionalStore();
    const service = new FoodLoopService(store);
    const provider = await setupApprovedProvider(service, PROVIDER_A, "ร้านครัวใจดี");

    const listing = await service.publishListing(
      PROVIDER_A,
      makeListingInput(provider.id, store.now(), { totalQuantity: 5 })
    );

    await service.createReservation(SEEKER_1, {
      listingId: listing.id,
      quantity: 3,
      requestId: "qty-update-res-1"
    });

    // Reducing totalQuantity to 2 (below 3 already reserved) MUST fail
    await assert.rejects(
      () =>
        service.updateListing(PROVIDER_A, {
          listingId: listing.id,
          totalQuantity: 2
        }),
      (err: unknown) => err instanceof DomainError && err.code === "failed-precondition"
    );

    // Reducing to 3 sets availableQuantity to 0 and status to sold_out
    const updated = await service.updateListing(PROVIDER_A, {
      listingId: listing.id,
      totalQuantity: 3
    });
    assert.equal(updated.availableQuantity, 0);
    assert.equal(updated.status, "sold_out");
  });

  it("Performance Rollups: geohash encoding and atomic provider activeListingCount sync across lifecycle", async () => {
    const store = new InMemoryTransactionalStore();
    const service = new FoodLoopService(store);
    const provider = await setupApprovedProvider(service, PROVIDER_A, "ร้านครัวใจดี");

    // Provider carries deterministic 6-char Bangkok geohash on creation
    assert.ok(provider.geohash && provider.geohash.length === 6, "Provider must have 6-char geohash");

    // Publishing 2 listings increments denormalized activeListingCount & tracks lowest offer price
    const freeListing = await service.publishListing(
      PROVIDER_A,
      makeListingInput(provider.id, store.now(), {
        title: "ขนมปังแจกฟรี",
        priceMode: "free",
        originalPriceSatang: null,
        offerPriceSatang: 0,
        totalQuantity: 1
      })
    );
    const paidListing = await service.publishListing(
      PROVIDER_A,
      makeListingInput(provider.id, store.now(), {
        title: "ข้าวผัดกะเพรา",
        priceMode: "discounted",
        originalPriceSatang: 10000,
        offerPriceSatang: 4500,
        totalQuantity: 2
      })
    );

    assert.equal(freeListing.geohash, provider.geohash);
    assert.equal(paidListing.geohash, provider.geohash);

    const afterPublish = await store.getDoc<ProviderDoc>("providers", provider.id);
    assert.equal(afterPublish?.activeListingCount, 2);
    assert.equal(afterPublish?.minOfferPriceSatang, 0);
    assert.equal(afterPublish?.coverImagePath, freeListing.imagePaths[0]);

    // Reserving the last unit of freeListing marks it sold_out and decrements activeListingCount to 1
    const pass = await service.createReservation(SEEKER_1, {
      listingId: freeListing.id,
      quantity: 1,
      requestId: "rollup-sellout-1"
    });
    const afterSellOut = await store.getDoc<ProviderDoc>("providers", provider.id);
    assert.equal(afterSellOut?.activeListingCount, 1);

    // Seeker cancels before pickupStartAt -> stock returns & activeListingCount restores back to 2
    await service.cancelReservation(SEEKER_1, {
      reservationId: pass.reservation.id,
      reason: "Changed plans",
      requestId: "rollup-cancel-1"
    });
    const afterCancel = await store.getDoc<ProviderDoc>("providers", provider.id);
    assert.equal(afterCancel?.activeListingCount, 2);

    // Pausing paidListing decrements activeListingCount to 1
    await service.updateListing(PROVIDER_A, {
      listingId: paidListing.id,
      status: "paused"
    });
    const afterPause = await store.getDoc<ProviderDoc>("providers", provider.id);
    assert.equal(afterPause?.activeListingCount, 1);
  });

  it("Account Deletion (deleteMyAccount): cancels active bookings, returns stock, wipes PII & devices", async () => {
    const store = new InMemoryTransactionalStore();
    const service = new FoodLoopService(store);
    const provider = await setupApprovedProvider(service, PROVIDER_A, "ร้านครัวใจดี");

    // Seed user profile & FCM device token
    store.seedDoc("users", {
      id: SEEKER_1.uid,
      displayName: "Ploy",
      email: "ploy@foodloop.app"
    });
    store.userDevices.set(SEEKER_1.uid, ["fcm_token_device_1_aaaaaaaaaaaaaaaaaa"]);

    const listing = await service.publishListing(
      PROVIDER_A,
      makeListingInput(provider.id, store.now(), { totalQuantity: 1 })
    );

    const pass = await service.createReservation(SEEKER_1, {
      listingId: listing.id,
      quantity: 1,
      requestId: "del-acct-res-1"
    });
    assert.equal((await store.getDoc<FoodListingDoc>("foodListings", listing.id))?.status, "sold_out");
    assert.equal((await store.getDoc<ProviderDoc>("providers", provider.id))?.activeListingCount, 0);

    // Execute self-service PDPA account deletion
    const delResult = await service.deleteMyAccount(SEEKER_1, { reason: "user_privacy_request" });
    assert.equal(delResult.deletedUid, SEEKER_1.uid);
    assert.equal(delResult.cancelledReservations, 1);
    assert.equal(delResult.deletedDevices, 1);
    assert.ok(store.deletedAuthUids.has(SEEKER_1.uid), "Firebase Auth user must be deleted");
    assert.equal(store.getDoc("users", SEEKER_1.uid), null, "User PII doc must be deleted");

    // Reservation cancelled & stock returned to published listing
    const updatedRes = store.getDoc<ReservationDoc>("reservations", pass.reservation.id);
    assert.equal(updatedRes?.status, "cancelled_by_seeker");
    assert.equal(updatedRes?.tokenConsumed, true);
    assert.equal(updatedRes?.stockReturned, true);

    const updatedListing = store.getDoc<FoodListingDoc>("foodListings", listing.id);
    assert.equal(updatedListing?.availableQuantity, 1);
    assert.equal(updatedListing?.status, "published");
    assert.equal(store.getDoc<ProviderDoc>("providers", provider.id)?.activeListingCount, 1);

    // Audit log recorded with zero PII
    const audits = store.listDocs<AuditEventDoc>("auditEvents");
    const delAudit = audits.find((a) => a.action === "account_deleted" && a.targetId === SEEKER_1.uid);
    assert.ok(delAudit, "account_deleted audit event must be written");
    assert.equal(delAudit?.metadata.email, undefined);
  });

  it("Scheduled Expiration Sweep: expires overdue reservations & closes expired listings with FCM notice", async () => {
    const store = new InMemoryTransactionalStore();
    const service = new FoodLoopService(store);
    const provider = await setupApprovedProvider(service, PROVIDER_A, "ร้านครัวใจดี");
    store.userDevices.set(SEEKER_1.uid, ["fcm_token_seeker_1_bbbbbbbbbbbbbbbb"]);

    const listing = await service.publishListing(
      PROVIDER_A,
      makeListingInput(provider.id, store.now(), {
        totalQuantity: 3,
        pickupStartAt: store.now() + 10 * 60_000,
        pickupEndAt: store.now() + 70 * 60_000
      })
    );

    const pass = await service.createReservation(SEEKER_1, {
      listingId: listing.id,
      quantity: 1,
      requestId: "sweep-exp-res-1"
    });

    // Before expiry: sweep touches nothing
    const earlySweep = await service.sweepExpiredListingsAndReservations();
    assert.equal(earlySweep.expiredReservations, 0);
    assert.equal(earlySweep.expiredListings, 0);

    // Advance past pickupEndAt + 15 min grace window (90 min total)
    store.advanceMinutes(90);

    const sweep = await service.sweepExpiredListingsAndReservations();
    assert.equal(sweep.expiredReservations, 1);
    assert.equal(sweep.expiredListings, 1);
    assert.equal(sweep.notifiedTokens, 1);
    assert.equal(store.sentPushes.length, 1);

    const expiredRes = store.getDoc<ReservationDoc>("reservations", pass.reservation.id);
    assert.equal(expiredRes?.status, "expired");
    assert.equal(expiredRes?.tokenConsumed, true);

    const closedListing = store.getDoc<FoodListingDoc>("foodListings", listing.id);
    assert.equal(closedListing?.status, "removed");
    assert.equal(closedListing?.availableQuantity, 0);
    assert.equal(store.getDoc<ProviderDoc>("providers", provider.id)?.activeListingCount, 0);

    // Second sweep is strictly idempotent
    const secondSweep = await service.sweepExpiredListingsAndReservations();
    assert.equal(secondSweep.expiredReservations, 0);
    assert.equal(secondSweep.expiredListings, 0);
  });

  it("Scheduled Auto-Markdown Sweep: lowers last-hour price cleanly once and respects safety floor", async () => {
    const store = new InMemoryTransactionalStore();
    const service = new FoodLoopService(store);
    const provider = await setupApprovedProvider(service, PROVIDER_A, "ร้านครัวใจดี");

    // 1. Listing closing in 120 minutes with 30% markdown inside last 45 minutes
    const normalListing = await service.publishListing(
      PROVIDER_A,
      makeListingInput(provider.id, store.now(), {
        title: "ข้าวกล่องพรีเมียม",
        priceMode: "discounted",
        originalPriceSatang: 12000,
        offerPriceSatang: 6000,
        pickupStartAt: store.now() + 10 * 60_000,
        pickupEndAt: store.now() + 120 * 60_000,
        autoMarkdownEnabled: true,
        autoMarkdownWindowMinutes: 45,
        autoMarkdownPercent: 30
      })
    );

    // 2. Listing close to ฿10 floor (฿12 with 50% off should clamp to ฿10 = 1000 satang)
    const floorListing = await service.publishListing(
      PROVIDER_A,
      makeListingInput(provider.id, store.now(), {
        title: "ขนมปังเนยสด",
        priceMode: "discounted",
        originalPriceSatang: 3500,
        offerPriceSatang: 1200,
        pickupStartAt: store.now() + 10 * 60_000,
        pickupEndAt: store.now() + 120 * 60_000,
        autoMarkdownEnabled: true,
        autoMarkdownWindowMinutes: 45,
        autoMarkdownPercent: 50
      })
    );

    // Too early (120 min remaining > 45 min window) -> 0 marked down
    const tooEarly = await service.runAutoMarkdownSweep();
    assert.equal(tooEarly.markedDownListings, 0);

    // Advance 85 minutes -> 35 minutes left (inside 45 min window)
    store.advanceMinutes(85);
    const sweep = await service.runAutoMarkdownSweep();
    assert.equal(sweep.markedDownListings, 2);

    const updatedNormal = store.getDoc<FoodListingDoc>("foodListings", normalListing.id);
    assert.equal(updatedNormal?.preMarkdownOfferPriceSatang, 6000);
    assert.equal(updatedNormal?.offerPriceSatang, 4200); // 6000 * 0.70 = 4200 satang (฿42)
    assert.ok(updatedNormal?.autoMarkdownAppliedAt);

    const updatedFloor = store.getDoc<FoodListingDoc>("foodListings", floorListing.id);
    assert.equal(updatedFloor?.offerPriceSatang, 1000); // Clamped safely at ฿10.00 floor
    assert.equal(store.getDoc<ProviderDoc>("providers", provider.id)?.minOfferPriceSatang, 1000);

    // Running again immediately MUST NOT double-discount
    const replaySweep = await service.runAutoMarkdownSweep();
    assert.equal(replaySweep.markedDownListings, 0);
    assert.equal(store.getDoc<FoodListingDoc>("foodListings", normalListing.id)?.offerPriceSatang, 4200);
  });
});
