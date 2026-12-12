import * as assert from "node:assert/strict";
import * as crypto from "node:crypto";
import { describe, it } from "node:test";
import { InMemoryTransactionalStore } from "../src/services/dataStore";
import { FoodLoopService } from "../src/services/foodLoopService";

function setupApprovedBakery(store: InMemoryTransactionalStore) {
  const now = store.now();
  store.seedDoc("providers", {
    id: "prov_samyan_bake",
    ownerUid: "owner_bake_1",
    name: "Samyan ButterBake",
    phone: "0812345678",
    contactName: "Chef Mint",
    cityId: "bangkok",
    zoneId: "pathumwan",
    pickupAddress: "Samyan Mitrtown",
    pickupInstructions: "Show QR at counter",
    openingHours: "10:00 - 21:00",
    geoPoint: { latitude: 13.7336, longitude: 100.5284 },
    verificationStatus: "approved",
    activeListingCount: 1,
    createdAt: now - 86_400_000,
    updatedAt: now
  });

  store.seedDoc("foodListings", {
    id: "lst_shortcake_1",
    providerId: "prov_samyan_bake",
    providerOwnerUid: "owner_bake_1",
    providerName: "Samyan ButterBake",
    pickupAddress: "Samyan Mitrtown",
    pickupInstructions: "Show QR at counter",
    cityId: "bangkok",
    zoneId: "pathumwan",
    geoPoint: { latitude: 13.7336, longitude: 100.5284 },
    title: "Japanese Strawberry Shortcake",
    description: "Fresh baked today",
    category: "bakery",
    imagePaths: ["demo/cake.jpg"],
    priceMode: "discounted",
    originalPriceSatang: 16000,
    offerPriceSatang: 8500,
    totalQuantity: 5,
    availableQuantity: 5,
    preparedAt: now - 1_800_000,
    pickupStartAt: now - 600_000,
    pickupEndAt: now + 7_200_000,
    storageMethod: "chilled_below_5c",
    storageAttestation: true,
    allergenDisclosure: ["milk", "wheat", "egg"],
    allergenUnknown: false,
    status: "published",
    createdAt: now - 1_800_000,
    updatedAt: now
  });
}

describe("FoodLoop Production Hardening: Server Coupons, Verified Ratings & PromptPay HMAC", () => {
  it("validates server-side coupon discount, blocks double redemption, and enforces category rules", async () => {
    const store = new InMemoryTransactionalStore();
    setupApprovedBakery(store);
    const service = new FoodLoopService(store);
    const seeker = { uid: "seeker_coupon_1", role: "seeker" as const };

    // 1. Valid bakery coupon BAKERY25 applies ฿25 off ฿85 -> ฿60 payable
    const pass = await service.createReservation(seeker, {
      listingId: "lst_shortcake_1",
      quantity: 1,
      requestId: "req_coupon_1",
      couponCode: "bakery25"
    });
    assert.equal(pass.reservation.appliedCouponCode, "BAKERY25");
    assert.equal(pass.reservation.discountSatang, 2500);
    assert.equal(pass.reservation.amountDueSatang, 6000);

    // 2. Reusing the same coupon on a second booking is rejected server-side
    await assert.rejects(
      () =>
        service.createReservation(seeker, {
          listingId: "lst_shortcake_1",
          quantity: 1,
          requestId: "req_coupon_2",
          couponCode: "BAKERY25"
        }),
      /already been redeemed/i
    );

    // 3. Invalid coupon code is rejected
    await assert.rejects(
      () =>
        service.createReservation(seeker, {
          listingId: "lst_shortcake_1",
          quantity: 1,
          requestId: "req_coupon_3",
          couponCode: "FAKE999"
        }),
      /not recognized/i
    );
  });

  it("enforces PICKED_UP ownership before accepting store ratings and aggregates store score", async () => {
    const store = new InMemoryTransactionalStore();
    setupApprovedBakery(store);
    const service = new FoodLoopService(store);
    const seeker = { uid: "seeker_rate_1", role: "seeker" as const };
    const otherSeeker = { uid: "seeker_other", role: "seeker" as const };
    const merchant = { uid: "owner_bake_1", role: "provider" as const, providerId: "prov_samyan_bake" };

    const pass = await service.createReservation(seeker, {
      listingId: "lst_shortcake_1",
      quantity: 1,
      requestId: "req_rate_1"
    });

    // Cannot rate before QR handover completes
    await assert.rejects(
      () =>
        service.submitPickupRating(seeker, {
          reservationId: pass.reservation.id,
          stars: 5,
          tags: ["fresh"]
        }),
      /after QR handover/i
    );

    // Merchant completes QR pickup
    const verifyRes = await service.completePickup(merchant, { rawToken: pass.rawPickupToken });
    assert.equal(verifyRes.outcome, "VALID");

    // Different user cannot rate someone else's pickup
    await assert.rejects(
      () =>
        service.submitPickupRating(otherSeeker, {
          reservationId: pass.reservation.id,
          stars: 5,
          tags: ["fresh"]
        }),
      /only rate your own pickups/i
    );

    // Owning seeker submits 5-star praise
    const rated = await service.submitPickupRating(seeker, {
      reservationId: pass.reservation.id,
      stars: 5,
      tags: ["fresh", "friendly"]
    });
    assert.equal(rated.providerAverageRating, 5);
    assert.equal(rated.providerReviewCount, 1);

    // Duplicate rating for same pickup rejected
    await assert.rejects(
      () =>
        service.submitPickupRating(seeker, {
          reservationId: pass.reservation.id,
          stars: 4,
          tags: ["generous"]
        }),
      /already been rated/i
    );
  });

  it("creates dynamic-date PromptPay checkout intents and verifies HMAC-SHA256 webhooks", async () => {
    const store = new InMemoryTransactionalStore();
    setupApprovedBakery(store);
    const service = new FoodLoopService(store);
    const seeker = { uid: "seeker_pp_1", role: "seeker" as const };
    const secret = "test_promptpay_webhook_secret_2026";

    const intent = await service.createPromptPayCheckoutIntent(seeker, {
      listingId: "lst_shortcake_1",
      quantity: 1,
      couponCode: "RESCUE20"
    });
    assert.match(intent.referenceCode, /^PP\d{8}-[A-F0-9]{4}$/);
    assert.equal(intent.grossAmountSatang, 8500);
    assert.equal(intent.discountSatang, 2000);
    assert.equal(intent.payableAmountSatang, 6500);
    assert.equal(intent.status, "pending");

    const rawBody = JSON.stringify({ ref: intent.referenceCode, amount: 6500 });
    const validSig = crypto.createHmac("sha256", secret).update(rawBody, "utf8").digest("hex");

    // Tampered signature rejected
    await assert.rejects(
      () =>
        service.verifyPromptPayWebhook(
          intent.id,
          {
            referenceCode: intent.referenceCode,
            paidAmountSatang: 6500,
            gatewaySlipRef: "SLIP-001",
            rawBody,
            hmacSignatureHex: "00".repeat(32)
          },
          secret
        ),
      /Invalid PromptPay webhook signature/i
    );

    // Valid HMAC marks intent paid cleanly
    const paid = await service.verifyPromptPayWebhook(
      intent.id,
      {
        referenceCode: intent.referenceCode,
        paidAmountSatang: 6500,
        gatewaySlipRef: "SLIP-2026-9988",
        rawBody,
        hmacSignatureHex: validSig
      },
      secret
    );
    assert.equal(paid.status, "paid");
    assert.equal(paid.gatewaySlipRef, "SLIP-2026-9988");
    assert.ok(paid.paidAt);
  });

  it("verifies seeker identity with PDPA-masked document digits and rejects incomplete payloads", async () => {
    const store = new InMemoryTransactionalStore();
    const service = new FoodLoopService(store);
    const seeker = { uid: "seeker_kyc_1", role: "seeker" as const };

    await assert.rejects(
      () =>
        service.submitSeekerIdentityVerification(seeker, {
          legalFullName: "Ploy Srisuk",
          phoneNumber: "0812345678",
          documentType: "thai_national_id",
          documentLastFourDigits: "1234",
          selfieAttached: false,
          acceptedPDPAConsent: true
        }),
      /verification photo/i
    );

    const verified = await service.submitSeekerIdentityVerification(seeker, {
      legalFullName: "Ploy Srisuk",
      phoneNumber: "0812345678",
      documentType: "thai_national_id",
      documentLastFourDigits: "9042",
      selfieAttached: true,
      acceptedPDPAConsent: true,
      personalAllergens: ["peanuts", "shellfish"]
    });

    assert.equal(verified.identityStatus, "verified");
    assert.equal(verified.identityMaskedNumber, "X-XXXX-XXXXX-9042");
    assert.match(verified.identityMemberCode, /^FL-BKK-[A-F0-9]{6}$/);
    assert.ok(verified.identityVerifiedAt > 0);
  });

  it("syncs KDS kitchen stages with merchant authorization and dispatches proactive FCM pushes", async () => {
    const store = new InMemoryTransactionalStore();
    setupApprovedBakery(store);
    store.userDevices.set("owner_bake_1", ["fcm_token_merchant_owner_123456"]);
    store.userDevices.set("seeker_kds_1", ["fcm_token_diner_device_987654"]);
    const service = new FoodLoopService(store);
    const merchant = { uid: "owner_bake_1", role: "provider" as const, providerId: "prov_samyan_bake" };
    const seeker = { uid: "seeker_kds_1", role: "seeker" as const };

    // 1. Publishing a new listing broadcasts zero-PII store drop to followers (`store_drop_<providerId>`)
    const now = store.now();
    const newListing = await service.publishListing(merchant, {
      providerId: "prov_samyan_bake",
      title: "Matcha Croissant Duo",
      description: "Freshly baked today",
      category: "bakery",
      imagePaths: ["listings/owner_bake_1/croissant_1/photo.jpg"],
      priceMode: "discounted",
      originalPriceSatang: 14000,
      offerPriceSatang: 7000,
      totalQuantity: 1,
      preparedAt: now - 30 * 60_000,
      pickupStartAt: now + 30 * 60_000,
      pickupEndAt: now + 150 * 60_000,
      storageMethod: "ambient_sealed",
      storageAttestation: true,
      allergenDisclosure: ["gluten", "dairy"],
      allergenUnknown: false
    });
    assert.ok(
      store.sentTopicPushes.some((p) => p.topic === "store_drop_prov_samyan_bake"),
      "Expected store_drop topic push on publishListing"
    );

    // 2. Booking the last 1 unit notifies the merchant owner via multicast FCM
    const pass = await service.createReservation(seeker, {
      listingId: newListing.id,
      quantity: 1,
      requestId: "req_kds_push_1"
    });
    assert.ok(
      store.sentPushes.some(
        (p) =>
          p.tokens.includes("fcm_token_merchant_owner_123456") &&
          p.payload.data?.type === "merchant_new_reservation"
      ),
      "Expected merchant new reservation multicast push"
    );

    // 3. Unauthorized seeker cannot update KDS stage
    await assert.rejects(
      () =>
        service.updateReservationPrepStage(seeker, {
          reservationId: pass.reservation.id,
          stage: "ready_at_counter"
        }),
      /Only the store owner/i
    );

    // 4. Merchant marks order ready_at_counter -> updates doc & notifies diner via FCM
    const stageRes = await service.updateReservationPrepStage(merchant, {
      reservationId: pass.reservation.id,
      stage: "ready_at_counter"
    });
    assert.equal(stageRes.preparationStage, "ready_at_counter");
    assert.equal(stageRes.notifiedDiner, true);
    assert.ok(
      store.sentPushes.some(
        (p) =>
          p.tokens.includes("fcm_token_diner_device_987654") &&
          p.payload.data?.type === "order_ready_at_counter"
      ),
      "Expected diner ready_at_counter multicast push"
    );

    // 5. Cancelling before pickupStartAt returns sold-out stock & broadcasts listing_restock topic push
    await service.cancelReservation(seeker, {
      reservationId: pass.reservation.id,
      reason: "Plans changed",
      requestId: "req_cancel_restock_1"
    });
    assert.ok(
      store.sentTopicPushes.some((p) => p.topic === `listing_restock_${newListing.id}`),
      "Expected listing_restock topic push when sold-out listing returns to stock"
    );
  });

  it("delivers one-tap diner arrival/running-late pings to merchant KDS with ownership guards", async () => {
    const store = new InMemoryTransactionalStore();
    setupApprovedBakery(store);
    store.userDevices.set("owner_bake_1", ["fcm_token_merchant_owner_arrival_1"]);
    const service = new FoodLoopService(store);
    const seeker = { uid: "seeker_arrival_1", role: "seeker" as const };
    const intruder = { uid: "seeker_intruder_9", role: "seeker" as const };
    const merchant = { uid: "owner_bake_1", role: "provider" as const, providerId: "prov_samyan_bake" };

    const pass = await service.createReservation(seeker, {
      listingId: "lst_shortcake_1",
      quantity: 1,
      requestId: "req_arrival_ping_1"
    });

    // Unauthorized caller cannot send arrival pings for another user's reservation
    await assert.rejects(
      () =>
        service.sendDinerArrivalPing(intruder, {
          reservationId: pass.reservation.id,
          status: "on_my_way_5m"
        }),
      /Only the booking diner/i
    );

    // Owner sends "running_late_10m" -> updates reservation doc & pushes zero-PII alert to merchant
    const pingRes = await service.sendDinerArrivalPing(seeker, {
      reservationId: pass.reservation.id,
      status: "running_late_10m"
    });
    assert.equal(pingRes.dinerArrivalStatus, "running_late_10m");
    assert.equal(pingRes.notifiedMerchant, true);
    assert.ok(pingRes.dinerArrivalUpdatedAt > 0);
    assert.ok(
      store.sentPushes.some(
        (p) =>
          p.tokens.includes("fcm_token_merchant_owner_arrival_1") &&
          p.payload.data?.type === "diner_arrival_ping" &&
          p.payload.data?.arrivalStatus === "running_late_10m"
      ),
      "Expected merchant FCM push for diner running-late ping"
    );

    // After pickup completion, further arrival pings are rejected
    await service.completePickup(merchant, { rawToken: pass.rawPickupToken });
    await assert.rejects(
      () =>
        service.sendDinerArrivalPing(seeker, {
          reservationId: pass.reservation.id,
          status: "arrived_at_counter"
        }),
      /Cannot send arrival ping/i
    );
  });

  it("updates live offerPriceSatang and pickupEndAt while preserving T-02/T-03 and safety horizon", async () => {
    const store = new InMemoryTransactionalStore();
    setupApprovedBakery(store);
    const service = new FoodLoopService(store);
    const merchant = { uid: "owner_bake_1", role: "provider" as const, providerId: "prov_samyan_bake" };
    const now = store.now();

    // 1. Valid real-time markdown (฿85 -> ฿55) and +45 min pickup window extension
    const extendedEnd = now + 9_900_000;
    const updated = await service.updateListing(merchant, {
      listingId: "lst_shortcake_1",
      offerPriceSatang: 5500,
      pickupEndAt: extendedEnd,
      reason: "Rainy evening flash drop"
    });
    assert.equal(updated.offerPriceSatang, 5500);
    assert.equal(updated.pickupEndAt, extendedEnd);

    // 2. Rejects offerPriceSatang >= originalPriceSatang (T-03 invariant)
    await assert.rejects(
      () =>
        service.updateListing(merchant, {
          listingId: "lst_shortcake_1",
          offerPriceSatang: 16000
        }),
      /strictly less than originalPriceSatang/i
    );

    // 3. Rejects pickupEndAt beyond 24-hour food safety horizon from preparedAt
    await assert.rejects(
      () =>
        service.updateListing(merchant, {
          listingId: "lst_shortcake_1",
          pickupEndAt: now + 30 * 60 * 60 * 1000
        }),
      /food safety/i
    );
  });
});
