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
});
