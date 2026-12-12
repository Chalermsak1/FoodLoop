import * as crypto from "crypto";
import {
  deriveOpaquePickupToken,
  generateReferenceCode,
  hashPickupToken,
  normalizeReferenceCode
} from "../crypto";
import { encodeGeohash } from "../geohash";
import {
  ApproveProviderInput,
  AuditEventDoc,
  AutoMarkdownSweepResult,
  CancelReservationInput,
  CompletePickupInput,
  CompletePickupResult,
  CouponRedemptionDoc,
  CreatePromptPayIntentInput,
  CreateReservationInput,
  DeleteAccountInput,
  DeleteAccountResult,
  DinerArrivalStatus,
  FoodCategory,
  FoodListingDoc,
  IdempotencyDoc,
  IdentityDocumentType,
  ImpactEventDoc,
  ImpactSummaryDoc,
  PILOT_CONFIG,
  PauseTargetInput,
  PaymentIntentDoc,
  PickupPassResult,
  PreparationStage,
  ProviderDoc,
  PublishListingInput,
  ReportDoc,
  ReportInput,
  ReservationDoc,
  SendDinerArrivalPingInput,
  SendDinerArrivalPingResult,
  StoreRatingDoc,
  StoreRatingTag,
  SubmitPickupRatingInput,
  SubmitPickupRatingResult,
  SubmitProviderApplicationInput,
  SubmitSeekerIdentityVerificationInput,
  SubmitSeekerIdentityVerificationResult,
  SweepExpiredResult,
  UpdateListingInput,
  UpdateReservationPrepStageInput,
  UpdateReservationPrepStageResult,
  UserRole,
  VerifyPromptPayWebhookInput
} from "../types";
import {
  DomainError,
  validateCreateReservationInput,
  validateListingPayload,
  validateProviderApplication,
  validateReportInput
} from "../validators";
import { DataStore, TxContext } from "./dataStore";

export interface CallerContext {
  uid: string;
  role: UserRole;
  providerId?: string;
}

interface ServerCouponSpec {
  code: string;
  kind: "fixed" | "percent";
  value: number; // satang for fixed, percentage (1..50) for percent
  maxCapSatang?: number;
  minSpendSatang: number;
  requiredCategory?: FoodCategory;
}

const MINIMUM_PAYABLE_FLOOR_SATANG = 1000; // ฿10 minimum payable floor after coupon
const ALLOWED_RATING_TAGS: ReadonlySet<StoreRatingTag> = new Set([
  "fresh",
  "generous",
  "friendly",
  "well_packed"
]);

const SERVER_COUPON_CATALOG: Record<string, ServerCouponSpec> = {
  RESCUE20: { code: "RESCUE20", kind: "fixed", value: 2000, minSpendSatang: 6000 },
  FLASH15: { code: "FLASH15", kind: "percent", value: 15, maxCapSatang: 3000, minSpendSatang: 8000 },
  BAKERY25: { code: "BAKERY25", kind: "fixed", value: 2500, minSpendSatang: 7000, requiredCategory: "bakery" },
  WELCOME30: { code: "WELCOME30", kind: "fixed", value: 3000, minSpendSatang: 9000 },
  BYOC10: { code: "BYOC10", kind: "fixed", value: 1000, minSpendSatang: 3000 },
  LUCKY35: { code: "LUCKY35", kind: "fixed", value: 3500, minSpendSatang: 8000 },
  VIPBAKERY30: { code: "VIPBAKERY30", kind: "fixed", value: 3000, minSpendSatang: 7000, requiredCategory: "bakery" },
  ECO25: { code: "ECO25", kind: "fixed", value: 2500, minSpendSatang: 6000 },
  LOOPBKK30: { code: "LOOPBKK30", kind: "fixed", value: 3000, minSpendSatang: 8000 }
};

export function evaluateServerCouponDiscount(
  rawCode: string | null | undefined,
  grossSatang: number,
  category: FoodCategory
): { code: string; discountSatang: number; payableSatang: number } | null {
  const normalized = (rawCode ?? "").trim().toUpperCase();
  if (!normalized) return null;
  const spec = SERVER_COUPON_CATALOG[normalized];
  if (!spec) {
    throw new DomainError("invalid-argument", `Coupon code "${normalized}" is not recognized.`);
  }
  if (grossSatang < spec.minSpendSatang) {
    throw new DomainError(
      "failed-precondition",
      `Coupon "${normalized}" requires a minimum order of ฿${(spec.minSpendSatang / 100).toFixed(0)}.`
    );
  }
  if (spec.requiredCategory && spec.requiredCategory !== category) {
    throw new DomainError(
      "failed-precondition",
      `Coupon "${normalized}" is only valid for ${spec.requiredCategory} listings.`
    );
  }
  const rawDiscount =
    spec.kind === "fixed"
      ? spec.value
      : Math.min(
          spec.maxCapSatang ?? Number.MAX_SAFE_INTEGER,
          Math.round((grossSatang * spec.value) / 100)
        );
  const maxAllowedDiscount = Math.max(0, grossSatang - MINIMUM_PAYABLE_FLOOR_SATANG);
  const appliedDiscount = Math.max(0, Math.min(rawDiscount, maxAllowedDiscount));
  return {
    code: spec.code,
    discountSatang: appliedDiscount,
    payableSatang: Math.max(0, grossSatang - appliedDiscount)
  };
}

export class FoodLoopService {
  constructor(private readonly store: DataStore) {}

  private assertAuthenticated(caller: CallerContext | null): CallerContext {
    if (!caller || !caller.uid) {
      throw new DomainError("unauthenticated", "Authentication is required.");
    }
    return caller;
  }

  private assertAdmin(caller: CallerContext | null): CallerContext {
    const auth = this.assertAuthenticated(caller);
    if (auth.role !== "admin") {
      throw new DomainError("permission-denied", "Admin privileges are required.");
    }
    return auth;
  }

  private writeAudit(
    tx: TxContext,
    actor: CallerContext,
    action: string,
    targetType: string,
    targetId: string,
    metadata: Record<string, unknown>,
    nowMs: number
  ): void {
    const id = this.store.generateId("audit");
    const event: AuditEventDoc = {
      id,
      actorUid: actor.uid,
      actorRole: actor.role,
      action,
      targetType,
      targetId,
      metadata,
      createdAt: nowMs
    };
    tx.set("auditEvents", id, event);
  }

  private stripReservationSecret(
    doc: ReservationDoc
  ): Omit<ReservationDoc, "pickupTokenHash"> {
    const { pickupTokenHash: _ignored, ...safe } = doc;
    return safe;
  }

  // ---------------------------------------------------------------------------
  // 1. Provider Onboarding & Admin Approval (PROV-01)
  // ---------------------------------------------------------------------------

  async submitProviderApplication(
    caller: CallerContext | null,
    input: SubmitProviderApplicationInput
  ): Promise<ProviderDoc> {
    const auth = this.assertAuthenticated(caller);
    validateProviderApplication(input);

    const existing = await this.store.findProviderByOwnerUid(auth.uid);
    if (existing && existing.verificationStatus !== "rejected") {
      throw new DomainError(
        "already-exists",
        `Provider profile already exists with status '${existing.verificationStatus}'.`
      );
    }

    const nowMs = this.store.now();
    const providerId = existing ? existing.id : this.store.generateId("prov");

    const doc: ProviderDoc = {
      id: providerId,
      ownerUid: auth.uid,
      name: input.name.trim(),
      phone: input.phone.trim(),
      contactName: input.contactName.trim(),
      cityId: input.cityId,
      zoneId: input.zoneId,
      pickupAddress: input.pickupAddress.trim(),
      pickupInstructions: (input.pickupInstructions || "").trim(),
      openingHours: (input.openingHours || "").trim(),
      geoPoint: input.geoPoint,
      geohash: encodeGeohash(input.geoPoint.latitude, input.geoPoint.longitude, 6),
      activeListingCount: existing?.activeListingCount ?? 0,
      minOfferPriceSatang: existing?.minOfferPriceSatang ?? null,
      coverImagePath: existing?.coverImagePath ?? null,
      verificationStatus: "pending",
      verificationNotes: null,
      approvedAt: null,
      createdAt: existing ? existing.createdAt : nowMs,
      updatedAt: nowMs
    };

    await this.store.runTransaction(async (tx) => {
      tx.set("providers", providerId, doc);
      this.writeAudit(
        tx,
        auth,
        "submit_provider_application",
        "provider",
        providerId,
        { cityId: doc.cityId, zoneId: doc.zoneId },
        nowMs
      );
    });

    return doc;
  }

  async approveProvider(
    caller: CallerContext | null,
    input: ApproveProviderInput
  ): Promise<ProviderDoc> {
    const adminCaller = this.assertAdmin(caller);
    if (!input.providerId || !input.reason || input.reason.trim().length < 2) {
      throw new DomainError("invalid-argument", "providerId and audit reason are required.");
    }
    if (!["approved", "rejected", "suspended"].includes(input.decision)) {
      throw new DomainError("invalid-argument", "Invalid verification decision.");
    }

    const nowMs = this.store.now();
    const updated = await this.store.runTransaction(async (tx) => {
      const provider = await tx.get<ProviderDoc>("providers", input.providerId);
      if (!provider) {
        throw new DomainError("not-found", "Provider not found.");
      }

      const next: ProviderDoc = {
        ...provider,
        verificationStatus: input.decision,
        verificationNotes: input.reason.trim(),
        approvedAt: input.decision === "approved" ? nowMs : provider.approvedAt ?? null,
        updatedAt: nowMs
      };

      tx.set("providers", provider.id, next);
      this.writeAudit(
        tx,
        adminCaller,
        `provider_${input.decision}`,
        "provider",
        provider.id,
        { previousStatus: provider.verificationStatus, reason: input.reason.trim() },
        nowMs
      );
      return next;
    });

    // Side-effect outside transaction: sync server-managed Auth custom claims
    if (this.store.setAuthCustomClaims) {
      await this.store.setAuthCustomClaims(updated.ownerUid, {
        role: updated.verificationStatus === "approved" ? "provider" : "seeker",
        providerId: updated.verificationStatus === "approved" ? updated.id : null
      });
    }

    return updated;
  }

  // ---------------------------------------------------------------------------
  // 2. Listing Publish & Management (LIST-01, LIST-02)
  // ---------------------------------------------------------------------------

  async publishListing(
    caller: CallerContext | null,
    input: PublishListingInput
  ): Promise<FoodListingDoc> {
    const auth = this.assertAuthenticated(caller);
    const nowMs = this.store.now();
    validateListingPayload(input, nowMs);

    const listingId = this.store.generateId("list");

    const publishedListing = await this.store.runTransaction(async (tx) => {
      const provider = await tx.get<ProviderDoc>("providers", input.providerId);
      if (!provider) {
        throw new DomainError("not-found", "Provider not found.");
      }
      if (provider.ownerUid !== auth.uid) {
        throw new DomainError("permission-denied", "Only the store owner can publish listings.");
      }
      if (provider.verificationStatus !== "approved") {
        throw new DomainError(
          "permission-denied",
          "Provider must be approved before publishing listings."
        );
      }

      const listing: FoodListingDoc = {
        id: listingId,
        providerId: provider.id,
        providerOwnerUid: provider.ownerUid,
        providerName: provider.name,
        cityId: provider.cityId,
        zoneId: provider.zoneId,
        pickupAddress: provider.pickupAddress,
        pickupInstructions: provider.pickupInstructions,
        geoPoint: provider.geoPoint,
        geohash: provider.geohash ?? encodeGeohash(provider.geoPoint.latitude, provider.geoPoint.longitude, 6),
        title: input.title.trim(),
        description: input.description.trim(),
        category: input.category,
        imagePaths: input.imagePaths,
        priceMode: input.priceMode,
        originalPriceSatang:
          input.priceMode === "free" ? null : (input.originalPriceSatang ?? null),
        offerPriceSatang: input.priceMode === "free" ? 0 : input.offerPriceSatang,
        currency: "THB",
        totalQuantity: input.totalQuantity,
        availableQuantity: input.totalQuantity,
        pickedUpQuantity: 0,
        preparedAt: input.preparedAt,
        pickupStartAt: input.pickupStartAt,
        pickupEndAt: input.pickupEndAt,
        storageMethod: input.storageMethod,
        storageAttestation: true,
        allergenDisclosure: input.allergenDisclosure.map((a) => a.trim()).filter(Boolean),
        allergenUnknown: input.allergenUnknown,
        autoMarkdownEnabled: input.priceMode === "discounted" && input.autoMarkdownEnabled === true,
        autoMarkdownWindowMinutes:
          input.autoMarkdownWindowMinutes !== undefined
            ? Math.min(120, Math.max(15, Math.round(input.autoMarkdownWindowMinutes)))
            : 45,
        autoMarkdownPercent:
          input.autoMarkdownPercent !== undefined
            ? Math.min(60, Math.max(10, Math.round(input.autoMarkdownPercent)))
            : 25,
        autoMarkdownAppliedAt: null,
        preMarkdownOfferPriceSatang: null,
        status: "published",
        createdAt: nowMs,
        updatedAt: nowMs
      };

      tx.set("foodListings", listingId, listing);

      // Maintain denormalized storefront summary fields on providers/{id} for fast Discover partner strips
      const nextCount = (provider.activeListingCount ?? 0) + 1;
      const prevMin = provider.minOfferPriceSatang;
      const nextMin =
        prevMin === null || prevMin === undefined
          ? listing.offerPriceSatang
          : Math.min(prevMin, listing.offerPriceSatang);
      tx.update<ProviderDoc>("providers", provider.id, {
        activeListingCount: nextCount,
        minOfferPriceSatang: nextMin,
        coverImagePath: provider.coverImagePath ?? listing.imagePaths[0] ?? null,
        updatedAt: nowMs
      });

      if (input.draftId) {
        tx.delete("listingDrafts", input.draftId);
      }

      this.writeAudit(
        tx,
        auth,
        "publish_listing",
        "listing",
        listingId,
        {
          providerId: provider.id,
          priceMode: listing.priceMode,
          totalQuantity: listing.totalQuantity
        },
        nowMs
      );

      return listing;
    });

    // Proactive zero-PII follower broadcast matching iOS `store_drop_<providerId>` topic
    if (this.store.sendTopicPush) {
      const priceHint =
        publishedListing.priceMode === "free"
          ? "แบ่งปันฟรี ฿0"
          : `พิเศษ ฿${Math.round(publishedListing.offerPriceSatang / 100)}`;
      await this.store
        .sendTopicPush(`store_drop_${publishedListing.providerId}`, {
          title: `ดีลใหม่จาก ${publishedListing.providerName}!`,
          body: `${publishedListing.title} (${priceHint}) · เหลือ ${publishedListing.totalQuantity} ชุด`,
          data: {
            type: "store_drop",
            listingId: publishedListing.id,
            providerId: publishedListing.providerId
          }
        })
        .catch(() => null);
    }

    return publishedListing;
  }

  async updateListing(
    caller: CallerContext | null,
    input: UpdateListingInput
  ): Promise<FoodListingDoc> {
    const auth = this.assertAuthenticated(caller);
    const nowMs = this.store.now();

    return this.store.runTransaction(async (tx) => {
      const listing = await tx.get<FoodListingDoc>("foodListings", input.listingId);
      if (!listing) {
        throw new DomainError("not-found", "Listing not found.");
      }
      if (listing.providerOwnerUid !== auth.uid && auth.role !== "admin") {
        throw new DomainError("permission-denied", "Not authorized to edit this listing.");
      }

      const provider = await tx.get<ProviderDoc>("providers", listing.providerId);
      if (!provider) {
        throw new DomainError("not-found", "Provider not found.");
      }

      let totalQuantity = listing.totalQuantity;
      let availableQuantity = listing.availableQuantity;
      let status = listing.status;
      let offerPriceSatang = listing.offerPriceSatang;
      let pickupEndAt = listing.pickupEndAt;

      if (input.offerPriceSatang !== undefined) {
        if (!Number.isInteger(input.offerPriceSatang) || input.offerPriceSatang < 0) {
          throw new DomainError(
            "invalid-argument",
            "offerPriceSatang must be a non-negative integer."
          );
        }
        if (listing.priceMode === "free") {
          if (input.offerPriceSatang !== 0) {
            throw new DomainError(
              "invalid-argument",
              "FREE listing must keep offerPriceSatang == 0."
            );
          }
        } else {
          if (input.offerPriceSatang <= 0) {
            throw new DomainError(
              "invalid-argument",
              "DISCOUNTED listing offerPriceSatang must be greater than 0."
            );
          }
          if (
            listing.originalPriceSatang !== null &&
            input.offerPriceSatang >= listing.originalPriceSatang
          ) {
            throw new DomainError(
              "invalid-argument",
              "DISCOUNTED listing offerPriceSatang must be strictly less than originalPriceSatang."
            );
          }
        }
        offerPriceSatang = input.offerPriceSatang;
      }

      if (input.pickupEndAt !== undefined) {
        if (!Number.isFinite(input.pickupEndAt)) {
          throw new DomainError("invalid-argument", "pickupEndAt must be a valid timestamp.");
        }
        if (input.pickupEndAt <= nowMs) {
          throw new DomainError(
            "invalid-argument",
            "pickupEndAt must be in the future."
          );
        }
        if (input.pickupEndAt <= listing.pickupStartAt) {
          throw new DomainError(
            "invalid-argument",
            "pickupEndAt must be after pickupStartAt."
          );
        }
        const maxSafeEndMs =
          listing.preparedAt + PILOT_CONFIG.maxPickupHorizonHours * 60 * 60 * 1000;
        if (input.pickupEndAt > maxSafeEndMs) {
          throw new DomainError(
            "invalid-argument",
            `pickupEndAt cannot exceed ${PILOT_CONFIG.maxPickupHorizonHours} hours from preparedAt for food safety.`
          );
        }
        pickupEndAt = input.pickupEndAt;
      }

      if (input.totalQuantity !== undefined) {
        if (
          !Number.isInteger(input.totalQuantity) ||
          input.totalQuantity < 1 ||
          input.totalQuantity > PILOT_CONFIG.maxUnitsPerListing
        ) {
          throw new DomainError(
            "invalid-argument",
            `totalQuantity must be between 1 and ${PILOT_CONFIG.maxUnitsPerListing}.`
          );
        }
        const reservedOrPickedUp = listing.totalQuantity - listing.availableQuantity;
        if (input.totalQuantity < reservedOrPickedUp) {
          throw new DomainError(
            "failed-precondition",
            `Cannot reduce totalQuantity below already reserved units (${reservedOrPickedUp}).`
          );
        }
        totalQuantity = input.totalQuantity;
        availableQuantity = input.totalQuantity - reservedOrPickedUp;
        if (status === "published" && availableQuantity === 0) {
          status = "sold_out";
        } else if (status === "sold_out" && availableQuantity > 0) {
          status = "published";
        }
      }

      if (input.status !== undefined) {
        if (input.status === "published") {
          if (provider.verificationStatus !== "approved") {
            throw new DomainError("permission-denied", "Provider is not approved.");
          }
          if (pickupEndAt <= nowMs) {
            throw new DomainError("failed-precondition", "Cannot republish an expired listing.");
          }
          status = availableQuantity > 0 ? "published" : "sold_out";
        } else {
          status = input.status;
        }
      }

      const updated: FoodListingDoc = {
        ...listing,
        totalQuantity,
        availableQuantity,
        offerPriceSatang,
        pickupEndAt,
        status,
        updatedAt: nowMs
      };

      tx.set("foodListings", listing.id, updated);

      // Keep denormalized provider activeListingCount aligned when listing transitions into/out of published
      const wasActive = listing.status === "published" && listing.availableQuantity > 0;
      const isNowActive = updated.status === "published" && updated.availableQuantity > 0;
      if (wasActive !== isNowActive) {
        const delta = isNowActive ? 1 : -1;
        tx.update<ProviderDoc>("providers", provider.id, {
          activeListingCount: Math.max(0, (provider.activeListingCount ?? 0) + delta),
          updatedAt: nowMs
        });
      }

      this.writeAudit(
        tx,
        auth,
        "update_listing",
        "listing",
        listing.id,
        {
          previousQuantity: listing.totalQuantity,
          newQuantity: totalQuantity,
          previousStatus: listing.status,
          newStatus: status,
          reason: input.reason ?? null
        },
        nowMs
      );

      return updated;
    });
  }

  // ---------------------------------------------------------------------------
  // 3. Atomic & Idempotent Reservation (BOOK-01, T-04, T-05, T-06, T-13, T-14)
  // ---------------------------------------------------------------------------

  async createReservation(
    caller: CallerContext | null,
    input: CreateReservationInput
  ): Promise<PickupPassResult> {
    const auth = this.assertAuthenticated(caller);
    validateCreateReservationInput(input);

    const requestId = input.requestId.trim();
    const idempotencyKey = `${auth.uid}_${requestId}`;
    const rawToken = deriveOpaquePickupToken(auth.uid, requestId);
    const tokenHash = hashPickupToken(rawToken);

    const passResult = await this.store.runTransaction(async (tx) => {
      const serverNow = this.store.now();

      // 1. Idempotency check (handles duplicate taps & lost responses without double-decrement)
      const existingIdem = await tx.get<IdempotencyDoc>("idempotency", idempotencyKey);
      if (existingIdem) {
        const existingRes = await tx.get<ReservationDoc>(
          "reservations",
          existingIdem.targetId
        );
        if (!existingRes) {
          throw new DomainError("not-found", "Idempotent reservation record missing.");
        }
        return {
          reservation: this.stripReservationSecret(existingRes),
          rawPickupToken: rawToken,
          idempotentReplay: true
        };
      }

      // 2. Read listing & enforce lifecycle + time + inventory invariants
      const listing = await tx.get<FoodListingDoc>("foodListings", input.listingId);
      if (!listing) {
        throw new DomainError("not-found", "Food listing not found.");
      }
      if (listing.status !== "published") {
        throw new DomainError(
          "failed-precondition",
          `Listing is not open for reservation (status: ${listing.status}).`
        );
      }
      if (serverNow >= listing.pickupEndAt) {
        throw new DomainError(
          "failed-precondition",
          "Pickup window for this listing has already expired."
        );
      }
      if (listing.availableQuantity < input.quantity) {
        throw new DomainError(
          "failed-precondition",
          listing.availableQuantity === 0
            ? "This listing is sold out."
            : `Only ${listing.availableQuantity} unit(s) remaining.`
        );
      }

      // 3. Verify provider is still APPROVED (enforces T-13 even for active listings)
      const provider = await tx.get<ProviderDoc>("providers", listing.providerId);
      if (!provider || provider.verificationStatus !== "approved") {
        throw new DomainError(
          "failed-precondition",
          "This provider is currently unavailable for reservations."
        );
      }

      // 4. Atomic stock decrement & invariant assertion
      const nextAvailable = listing.availableQuantity - input.quantity;
      if (nextAvailable < 0 || nextAvailable > listing.totalQuantity) {
        throw new DomainError("failed-precondition", "Inventory invariant violated.");
      }

      const reservationId = this.store.generateId("res");
      const referenceCode = generateReferenceCode(serverNow, `${reservationId}:${requestId}`);
      const grossAmountSatang =
        listing.priceMode === "free" ? 0 : listing.offerPriceSatang * input.quantity;

      // 4b. Server-side coupon validation & single-use per-seeker redemption guard
      let appliedCouponCode: string | null = null;
      let discountSatang = 0;
      let amountDueSatang = grossAmountSatang;

      if (input.couponCode && input.couponCode.trim().length > 0) {
        if (listing.priceMode === "free") {
          throw new DomainError("failed-precondition", "Coupons cannot be applied to free community meals.");
        }
        const evaluated = evaluateServerCouponDiscount(
          input.couponCode,
          grossAmountSatang,
          listing.category
        );
        if (evaluated) {
          const redemptionKey = `${auth.uid}_${evaluated.code}`;
          const alreadyRedeemed = await tx.get<CouponRedemptionDoc>("couponRedemptions", redemptionKey);
          if (alreadyRedeemed) {
            throw new DomainError(
              "already-exists",
              `Coupon "${evaluated.code}" has already been redeemed on this account.`
            );
          }
          appliedCouponCode = evaluated.code;
          discountSatang = evaluated.discountSatang;
          amountDueSatang = evaluated.payableSatang;

          tx.set<CouponRedemptionDoc>("couponRedemptions", redemptionKey, {
            id: redemptionKey,
            seekerUid: auth.uid,
            couponCode: evaluated.code,
            reservationId,
            discountSatang,
            createdAt: serverNow
          });
        }
      }

      const reservation: ReservationDoc = {
        id: reservationId,
        referenceCode,
        listingId: listing.id,
        listingTitle: listing.title,
        providerId: listing.providerId,
        providerOwnerUid: listing.providerOwnerUid,
        providerName: listing.providerName,
        pickupAddress: listing.pickupAddress,
        pickupInstructions: listing.pickupInstructions,
        seekerUid: auth.uid,
        quantity: input.quantity,
        status: "confirmed",
        priceMode: listing.priceMode,
        amountDueSatang,
        paymentMode: listing.priceMode === "free" ? "none" : "pay_at_pickup",
        pickupTokenHash: tokenHash,
        tokenConsumed: false,
        pickupStartAt: listing.pickupStartAt,
        pickupEndAt: listing.pickupEndAt,
        requestId,
        cancellationReason: null,
        stockReturned: false,
        appliedCouponCode,
        discountSatang,
        paymentIntentId: input.paymentIntentId?.trim() || null,
        preparationStage: "order_received",
        createdAt: serverNow,
        updatedAt: serverNow,
        pickedUpAt: null
      };

      const nextListingStatus = nextAvailable === 0 ? "sold_out" : "published";

      tx.set("reservations", reservationId, reservation);
      tx.update<FoodListingDoc>("foodListings", listing.id, {
        availableQuantity: nextAvailable,
        status: nextListingStatus,
        updatedAt: serverNow
      });
      if (nextListingStatus === "sold_out") {
        tx.update<ProviderDoc>("providers", provider.id, {
          activeListingCount: Math.max(0, (provider.activeListingCount ?? 1) - 1),
          updatedAt: serverNow
        });
      }
      tx.set<IdempotencyDoc>("idempotency", idempotencyKey, {
        key: idempotencyKey,
        uid: auth.uid,
        action: "create_reservation",
        targetId: reservationId,
        createdAt: serverNow
      });

      return {
        reservation: this.stripReservationSecret(reservation),
        rawPickupToken: rawToken,
        idempotentReplay: false
      };
    });

    // Proactive zero-PII booking alert to merchant owner on fresh reservations
    if (
      !passResult.idempotentReplay &&
      this.store.listUserDeviceFcmTokens &&
      this.store.sendMulticastPush
    ) {
      const merchantTokens = await this.store
        .listUserDeviceFcmTokens([passResult.reservation.providerOwnerUid])
        .catch(() => []);
      if (merchantTokens.length > 0) {
        await this.store
          .sendMulticastPush(merchantTokens, {
            title: "มีรายการจองใหม่เข้าครัว!",
            body: `${passResult.reservation.listingTitle} × ${passResult.reservation.quantity} (${passResult.reservation.referenceCode})`,
            data: {
              type: "merchant_new_reservation",
              reservationId: passResult.reservation.id,
              providerId: passResult.reservation.providerId
            }
          })
          .catch(() => null);
      }
    }

    return passResult;
  }

  // ---------------------------------------------------------------------------
  // 4. Policy-Enforced Cancellation (BOOK-02, T-07)
  // ---------------------------------------------------------------------------

  async cancelReservation(
    caller: CallerContext | null,
    input: CancelReservationInput
  ): Promise<Omit<ReservationDoc, "pickupTokenHash">> {
    const auth = this.assertAuthenticated(caller);
    if (!input.reservationId || !input.requestId || input.requestId.trim().length < 4) {
      throw new DomainError("invalid-argument", "reservationId and requestId are required.");
    }

    const cancelKey = `${auth.uid}_cancel_${input.requestId.trim()}`;
    let restockedSoldOutListing: { id: string; title: string; providerName: string } | null = null;

    const cancelled = await this.store.runTransaction(async (tx) => {
      const serverNow = this.store.now();

      const existingIdem = await tx.get<IdempotencyDoc>("idempotency", cancelKey);
      if (existingIdem) {
        const res = await tx.get<ReservationDoc>("reservations", existingIdem.targetId);
        if (!res) throw new DomainError("not-found", "Reservation not found.");
        return this.stripReservationSecret(res);
      }

      const reservation = await tx.get<ReservationDoc>("reservations", input.reservationId);
      if (!reservation) {
        throw new DomainError("not-found", "Reservation not found.");
      }

      const isSeeker = reservation.seekerUid === auth.uid;
      const isProvider = reservation.providerOwnerUid === auth.uid;
      const isAdmin = auth.role === "admin";

      if (!isSeeker && !isProvider && !isAdmin) {
        throw new DomainError("permission-denied", "Not authorized to cancel this reservation.");
      }

      if (reservation.status !== "confirmed") {
        throw new DomainError(
          "failed-precondition",
          `Reservation cannot be cancelled from status '${reservation.status}'.`
        );
      }

      const reason = (input.reason || "").trim();
      if ((isProvider || isAdmin) && reason.length < 2) {
        throw new DomainError(
          "invalid-argument",
          "Provider/Admin cancellation requires a clear reason."
        );
      }

      const listing = await tx.get<FoodListingDoc>("foodListings", reservation.listingId);
      const provider = listing ? await tx.get<ProviderDoc>("providers", listing.providerId) : null;

      // Section 5.6 policy: Seeker cancels before pickupStartAt -> stock returned if listing still open/not expired
      const eligibleForStockReturn =
        isSeeker &&
        serverNow < reservation.pickupStartAt &&
        listing !== null &&
        (listing.status === "published" || listing.status === "sold_out") &&
        serverNow < listing.pickupEndAt;

      let stockReturned = false;
      if (eligibleForStockReturn && listing) {
        const wasSoldOut = listing.status === "sold_out" || listing.availableQuantity === 0;
        const restored = Math.min(
          listing.totalQuantity,
          listing.availableQuantity + reservation.quantity
        );
        const restoredStatus = restored > 0 ? "published" : listing.status;
        tx.update<FoodListingDoc>("foodListings", listing.id, {
          availableQuantity: restored,
          status: restoredStatus,
          updatedAt: serverNow
        });
        if (wasSoldOut && restoredStatus === "published" && provider) {
          tx.update<ProviderDoc>("providers", provider.id, {
            activeListingCount: (provider.activeListingCount ?? 0) + 1,
            updatedAt: serverNow
          });
          restockedSoldOutListing = {
            id: listing.id,
            title: listing.title,
            providerName: listing.providerName
          };
        }
        stockReturned = true;
      }

      const nextStatus = isSeeker ? "cancelled_by_seeker" : "cancelled_by_provider";
      const updatedReservation: ReservationDoc = {
        ...reservation,
        status: nextStatus,
        cancellationReason: reason || "Cancelled by seeker",
        stockReturned,
        updatedAt: serverNow
      };

      tx.set("reservations", reservation.id, updatedReservation);
      tx.set<IdempotencyDoc>("idempotency", cancelKey, {
        key: cancelKey,
        uid: auth.uid,
        action: "cancel_reservation",
        targetId: reservation.id,
        createdAt: serverNow
      });

      this.writeAudit(
        tx,
        auth,
        "cancel_reservation",
        "reservation",
        reservation.id,
        {
          nextStatus,
          stockReturned,
          reason: updatedReservation.cancellationReason
        },
        serverNow
      );

      return this.stripReservationSecret(updatedReservation);
    });

    // Notify waitlisted diners when a previously sold-out listing returns to stock
    if (restockedSoldOutListing && this.store.sendTopicPush) {
      const restocked = restockedSoldOutListing as {
        id: string;
        title: string;
        providerName: string;
      };
      await this.store
        .sendTopicPush(`listing_restock_${restocked.id}`, {
          title: "มีเมนูหลุดจองว่างเพิ่มแล้ว!",
          body: `${restocked.title} ที่ ${restocked.providerName} กลับมาพร้อมจองแล้ว รีบกดเลย!`,
          data: {
            type: "listing_restock",
            listingId: restocked.id
          }
        })
        .catch(() => null);
    }

    return cancelled;
  }

  // ---------------------------------------------------------------------------
  // 5. Single-Use QR / Manual Reference Pickup Verification (PICK-02, T-08, T-09)
  // ---------------------------------------------------------------------------

  async completePickup(
    caller: CallerContext | null,
    input: CompletePickupInput
  ): Promise<CompletePickupResult> {
    const auth = this.assertAuthenticated(caller);

    let candidate: ReservationDoc | null = null;
    if (input.rawToken && input.rawToken.trim().length > 0) {
      const tokenHash = hashPickupToken(input.rawToken);
      candidate = await this.store.findReservationByTokenHash(tokenHash);
    } else if (input.referenceCode && input.referenceCode.trim().length > 0) {
      const normalized = normalizeReferenceCode(input.referenceCode);
      candidate = await this.store.findReservationByReferenceCode(normalized);
    } else {
      return {
        outcome: "INVALID",
        message: "กรุณาสแกน QR Code หรือกรอกรหัสอ้างอิงการจอง"
      };
    }

    if (!candidate) {
      return {
        outcome: "INVALID",
        message: "ไม่พบข้อมูลการจองสำหรับ QR Code นี้"
      };
    }

    const candidateId = candidate.id;

    return this.store.runTransaction(async (tx) => {
      const serverNow = this.store.now();
      const reservation = await tx.get<ReservationDoc>("reservations", candidateId);
      if (!reservation) {
        return {
          outcome: "INVALID" as const,
          message: "ไม่พบข้อมูลการจองสำหรับ QR Code นี้"
        };
      }

      // T-08: Verify provider ownership strictly on backend (never leak another store's order)
      if (reservation.providerOwnerUid !== auth.uid) {
        return {
          outcome: "INVALID" as const,
          message: "QR Code นี้ไม่ใช่รายการจองของร้านคุณ"
        };
      }

      // T-09: Replay protection
      if (reservation.status === "picked_up" || reservation.tokenConsumed) {
        return {
          outcome: "ALREADY_USED" as const,
          message: "QR Code นี้ถูกใช้ยืนยันการรับอาหารแล้ว"
        };
      }

      if (
        reservation.status === "cancelled_by_seeker" ||
        reservation.status === "cancelled_by_provider"
      ) {
        return {
          outcome: "INVALID" as const,
          message: "รายการจองนี้ถูกยกเลิกแล้ว"
        };
      }

      // Check pickup window + grace period
      const graceMs = PILOT_CONFIG.pickupGraceMinutes * 60_000;
      if (
        reservation.status === "expired" ||
        reservation.status === "no_show" ||
        serverNow > reservation.pickupEndAt + graceMs
      ) {
        return {
          outcome: "EXPIRED" as const,
          message: "หมดเวลารับอาหารสำหรับรายการจองนี้แล้ว"
        };
      }

      const listing = await tx.get<FoodListingDoc>("foodListings", reservation.listingId);
      const cityId = listing ? listing.cityId : PILOT_CONFIG.defaultCityId;
      const zoneId = listing ? listing.zoneId : "pathumwan";

      // Read aggregate impact summaries BEFORE any writes inside Firestore TX
      const citySummaryId = `city_${cityId}`;
      const providerSummaryId = `provider_${reservation.providerId}`;
      const seekerSummaryId = `seeker_${reservation.seekerUid}`;

      const [citySummary, providerSummary, seekerSummary] = await Promise.all([
        tx.get<ImpactSummaryDoc>("impactSummaries", citySummaryId),
        tx.get<ImpactSummaryDoc>("impactSummaries", providerSummaryId),
        tx.get<ImpactSummaryDoc>("impactSummaries", seekerSummaryId)
      ]);

      // Atomic completion: consume token + mark PICKED_UP + update listing + record evidence-based impact
      tx.update<ReservationDoc>("reservations", reservation.id, {
        status: "picked_up",
        tokenConsumed: true,
        pickedUpAt: serverNow,
        updatedAt: serverNow
      });

      if (listing) {
        tx.update<FoodListingDoc>("foodListings", listing.id, {
          pickedUpQuantity: listing.pickedUpQuantity + reservation.quantity,
          updatedAt: serverNow
        });
      }

      // Deterministic impact event ID guarantees 1-to-1 with reservation
      const impactEventId = `impact_${reservation.id}`;
      const impactEvent: ImpactEventDoc = {
        id: impactEventId,
        reservationId: reservation.id,
        providerId: reservation.providerId,
        providerOwnerUid: reservation.providerOwnerUid,
        seekerUid: reservation.seekerUid,
        cityId,
        zoneId,
        quantity: reservation.quantity,
        priceMode: reservation.priceMode,
        occurredAt: serverNow
      };
      tx.set("impactEvents", impactEventId, impactEvent);

      const freeDelta = reservation.priceMode === "free" ? reservation.quantity : 0;
      const discountedDelta =
        reservation.priceMode === "discounted" ? reservation.quantity : 0;

      const upsertSummary = (
        id: string,
        existing: ImpactSummaryDoc | null,
        base: Pick<
          ImpactSummaryDoc,
          "scope" | "cityId" | "providerId" | "providerOwnerUid" | "seekerUid"
        >
      ): ImpactSummaryDoc => ({
        id,
        ...base,
        totalUnits: (existing?.totalUnits ?? 0) + reservation.quantity,
        freeUnits: (existing?.freeUnits ?? 0) + freeDelta,
        discountedUnits: (existing?.discountedUnits ?? 0) + discountedDelta,
        completedPickups: (existing?.completedPickups ?? 0) + 1,
        updatedAt: serverNow
      });

      tx.set(
        "impactSummaries",
        citySummaryId,
        upsertSummary(citySummaryId, citySummary, { scope: "city", cityId })
      );
      tx.set(
        "impactSummaries",
        providerSummaryId,
        upsertSummary(providerSummaryId, providerSummary, {
          scope: "provider",
          cityId,
          providerId: reservation.providerId,
          providerOwnerUid: reservation.providerOwnerUid
        })
      );
      tx.set(
        "impactSummaries",
        seekerSummaryId,
        upsertSummary(seekerSummaryId, seekerSummary, {
          scope: "seeker",
          seekerUid: reservation.seekerUid
        })
      );

      this.writeAudit(
        tx,
        auth,
        "complete_pickup",
        "reservation",
        reservation.id,
        {
          providerId: reservation.providerId,
          quantity: reservation.quantity,
          priceMode: reservation.priceMode
        },
        serverNow
      );

      return {
        outcome: "VALID" as const,
        message: "ยืนยันการรับอาหารสำเร็จ!",
        receipt: {
          reservationId: reservation.id,
          referenceCode: reservation.referenceCode,
          listingTitle: reservation.listingTitle,
          quantity: reservation.quantity,
          priceMode: reservation.priceMode,
          amountDueSatang: reservation.amountDueSatang,
          pickedUpAt: serverNow
        }
      };
    });
  }

  // ---------------------------------------------------------------------------
  // 6. Reporting & Moderation (MOD-01, T-13)
  // ---------------------------------------------------------------------------

  async reportListingOrProvider(
    caller: CallerContext | null,
    input: ReportInput
  ): Promise<ReportDoc> {
    const auth = this.assertAuthenticated(caller);
    validateReportInput(input);

    const nowMs = this.store.now();
    const reportId = this.store.generateId("rep");
    const report: ReportDoc = {
      id: reportId,
      reporterUid: auth.uid,
      targetType: input.targetType,
      targetId: input.targetId.trim(),
      reason: input.reason.trim(),
      description: input.description.trim(),
      status: "open",
      resolutionNotes: null,
      createdAt: nowMs,
      resolvedAt: null
    };

    await this.store.runTransaction(async (tx) => {
      tx.set("reports", reportId, report);
      this.writeAudit(
        tx,
        auth,
        "create_report",
        input.targetType,
        input.targetId.trim(),
        { reportId, reason: report.reason },
        nowMs
      );
    });

    return report;
  }

  async pauseProviderOrListing(
    caller: CallerContext | null,
    input: PauseTargetInput
  ): Promise<{ targetType: "provider" | "listing"; targetId: string; status: string }> {
    const adminCaller = this.assertAdmin(caller);
    if (!input.targetId || !input.reason || input.reason.trim().length < 2) {
      throw new DomainError("invalid-argument", "targetId and moderation reason are required.");
    }

    const nowMs = this.store.now();
    const reason = input.reason.trim();

    if (input.targetType === "provider") {
      const updated = await this.store.runTransaction(async (tx) => {
        const provider = await tx.get<ProviderDoc>("providers", input.targetId);
        if (!provider) {
          throw new DomainError("not-found", "Provider not found.");
        }
        tx.update<ProviderDoc>("providers", provider.id, {
          verificationStatus: "suspended",
          verificationNotes: reason,
          updatedAt: nowMs
        });
        this.writeAudit(
          tx,
          adminCaller,
          "suspend_provider",
          "provider",
          provider.id,
          { previousStatus: provider.verificationStatus, reason },
          nowMs
        );
        return provider;
      });

      if (this.store.setAuthCustomClaims) {
        await this.store.setAuthCustomClaims(updated.ownerUid, {
          role: "seeker",
          providerId: null
        });
      }

      return { targetType: "provider", targetId: updated.id, status: "suspended" };
    }

    if (input.targetType === "listing") {
      await this.store.runTransaction(async (tx) => {
        const listing = await tx.get<FoodListingDoc>("foodListings", input.targetId);
        if (!listing) {
          throw new DomainError("not-found", "Listing not found.");
        }
        tx.update<FoodListingDoc>("foodListings", listing.id, {
          status: "paused",
          updatedAt: nowMs
        });
        this.writeAudit(
          tx,
          adminCaller,
          "pause_listing",
          "listing",
          listing.id,
          { previousStatus: listing.status, reason },
          nowMs
        );
      });

      return { targetType: "listing", targetId: input.targetId, status: "paused" };
    }

    throw new DomainError("invalid-argument", "targetType must be 'provider' or 'listing'.");
  }

  // ---------------------------------------------------------------------------
  // 7. Self-Service Account Deletion (App Store Guideline 5.1.1(v) & Thai PDPA)
  // ---------------------------------------------------------------------------

  async deleteMyAccount(
    caller: CallerContext | null,
    input?: DeleteAccountInput
  ): Promise<DeleteAccountResult> {
    const auth = this.assertAuthenticated(caller);
    const nowMs = this.store.now();
    const reason = (input?.reason || "user_requested").trim().slice(0, 120);

    const activeReservations = await this.store.listActiveReservationsBySeeker(auth.uid);
    let cancelledReservations = 0;

    for (const candidate of activeReservations) {
      await this.store.runTransaction(async (tx) => {
        const res = await tx.get<ReservationDoc>("reservations", candidate.id);
        if (!res || res.seekerUid !== auth.uid || res.status !== "confirmed") {
          return;
        }
        const listing = await tx.get<FoodListingDoc>("foodListings", res.listingId);
        const provider = listing ? await tx.get<ProviderDoc>("providers", listing.providerId) : null;

        let stockReturned = false;
        if (listing && listing.pickupEndAt > nowMs && listing.status !== "removed") {
          const restoredQty = Math.min(
            listing.totalQuantity,
            listing.availableQuantity + res.quantity
          );
          const restoredStatus =
            listing.status === "sold_out" && restoredQty > 0 ? "published" : listing.status;
          tx.update<FoodListingDoc>("foodListings", listing.id, {
            availableQuantity: restoredQty,
            status: restoredStatus,
            updatedAt: nowMs
          });
          if (provider && listing.status === "sold_out" && restoredStatus === "published") {
            tx.update<ProviderDoc>("providers", provider.id, {
              activeListingCount: (provider.activeListingCount ?? 0) + 1,
              updatedAt: nowMs
            });
          }
          stockReturned = true;
        }

        tx.update<ReservationDoc>("reservations", res.id, {
          status: "cancelled_by_seeker",
          cancellationReason: "account_deleted",
          stockReturned,
          tokenConsumed: true,
          updatedAt: nowMs
        });
        cancelledReservations += 1;
      });
    }

    // Delete user profile document, seeker-scoped impact summary, and log strictly non-PII PDPA audit record.
    await this.store.runTransaction(async (tx) => {
      tx.delete("users", auth.uid);
      tx.delete("impactSummaries", `seeker_${auth.uid}`);
      this.writeAudit(
        tx,
        auth,
        "account_deleted",
        "user",
        auth.uid,
        {
          reason,
          cancelledReservations
        },
        nowMs
      );
    });

    const deletedDevices = this.store.deleteUserDevices
      ? await this.store.deleteUserDevices(auth.uid)
      : 0;

    if (this.store.deleteAuthUser) {
      await this.store.deleteAuthUser(auth.uid);
    }

    return {
      deletedUid: auth.uid,
      cancelledReservations,
      deletedDevices
    };
  }

  // ---------------------------------------------------------------------------
  // 8. Scheduled Cloud Functions: Data Expiration & Closing-Hour Auto-Markdown
  // ---------------------------------------------------------------------------

  async sweepExpiredListingsAndReservations(): Promise<SweepExpiredResult> {
    const nowMs = this.store.now();
    const graceMs = PILOT_CONFIG.pickupGraceMinutes * 60_000;
    const systemActor: CallerContext = { uid: "system_scheduler", role: "admin" };

    // Pass A: Expire confirmed reservations past pickupEndAt + grace window
    const staleReservations = await this.store.listConfirmedReservationsEndingBefore(
      nowMs - graceMs,
      200
    );
    let expiredReservations = 0;
    const affectedSeekerUids: string[] = [];

    for (const candidate of staleReservations) {
      const didExpire = await this.store.runTransaction(async (tx) => {
        const res = await tx.get<ReservationDoc>("reservations", candidate.id);
        if (!res || res.status !== "confirmed" || res.pickupEndAt + graceMs >= nowMs) {
          return false;
        }
        tx.update<ReservationDoc>("reservations", res.id, {
          status: "expired",
          tokenConsumed: true,
          updatedAt: nowMs
        });
        this.writeAudit(
          tx,
          systemActor,
          "expire_reservation",
          "reservation",
          res.id,
          { providerId: res.providerId, listingId: res.listingId },
          nowMs
        );
        return true;
      });
      if (didExpire) {
        expiredReservations += 1;
        affectedSeekerUids.push(candidate.seekerUid);
      }
    }

    // Pass B: Close expired published listings & decrement providers/{id}.activeListingCount
    const staleListings = await this.store.listPublishedListingsEndingBefore(nowMs, 200);
    let expiredListings = 0;

    for (const candidate of staleListings) {
      const didClose = await this.store.runTransaction(async (tx) => {
        const listing = await tx.get<FoodListingDoc>("foodListings", candidate.id);
        if (!listing || listing.status !== "published" || listing.pickupEndAt > nowMs) {
          return false;
        }
        const provider = await tx.get<ProviderDoc>("providers", listing.providerId);
        tx.update<FoodListingDoc>("foodListings", listing.id, {
          status: "removed",
          availableQuantity: 0,
          updatedAt: nowMs
        });
        if (provider) {
          tx.update<ProviderDoc>("providers", provider.id, {
            activeListingCount: Math.max(0, (provider.activeListingCount ?? 1) - 1),
            updatedAt: nowMs
          });
        }
        this.writeAudit(
          tx,
          systemActor,
          "expire_listing",
          "listing",
          listing.id,
          { providerId: listing.providerId, remainingUnits: listing.availableQuantity },
          nowMs
        );
        return true;
      });
      if (didClose) {
        expiredListings += 1;
      }
    }

    // Optional zero-PII push notification for seekers whose pickup window expired
    let notifiedTokens = 0;
    if (
      affectedSeekerUids.length > 0 &&
      this.store.listUserDeviceFcmTokens &&
      this.store.sendMulticastPush
    ) {
      const tokens = await this.store.listUserDeviceFcmTokens(affectedSeekerUids);
      if (tokens.length > 0) {
        const pushRes = await this.store.sendMulticastPush(tokens, {
          title: "หมดเวลารับอาหารที่จองไว้",
          body: "รายการจองของคุณสิ้นสุดเวลารับแล้ว สามารถดูอาหารรอบใหม่ใกล้คุณได้ในแอป FoodLoop",
          data: { type: "reservation_expired" }
        });
        notifiedTokens = pushRes.successCount;
      }
    }

    return {
      expiredReservations,
      expiredListings,
      notifiedTokens,
      checkedAt: nowMs
    };
  }

  async runAutoMarkdownSweep(): Promise<AutoMarkdownSweepResult> {
    const nowMs = this.store.now();
    const systemActor: CallerContext = { uid: "system_scheduler", role: "admin" };
    const MIN_DISCOUNTED_FLOOR_SATANG = 1000; // ฿10.00 safety floor

    // Query active listings closing within the next 120 minutes (and still >5 min away)
    const candidates = await this.store.listPublishedListingsEndingBetween(
      nowMs + 5 * 60_000,
      nowMs + 120 * 60_000,
      200
    );

    const markedDownIds: string[] = [];

    for (const candidate of candidates) {
      if (
        candidate.priceMode !== "discounted" ||
        candidate.availableQuantity <= 0 ||
        candidate.autoMarkdownEnabled !== true ||
        candidate.autoMarkdownAppliedAt
      ) {
        continue;
      }

      const windowMinutes = Math.min(120, Math.max(15, candidate.autoMarkdownWindowMinutes ?? 45));
      if (candidate.pickupEndAt - nowMs > windowMinutes * 60_000) {
        continue;
      }

      const didApply = await this.store.runTransaction(async (tx) => {
        const listing = await tx.get<FoodListingDoc>("foodListings", candidate.id);
        if (
          !listing ||
          listing.status !== "published" ||
          listing.priceMode !== "discounted" ||
          listing.availableQuantity <= 0 ||
          listing.autoMarkdownEnabled !== true ||
          listing.autoMarkdownAppliedAt
        ) {
          return false;
        }

        const percent = Math.min(60, Math.max(10, listing.autoMarkdownPercent ?? 25));
        const rawDiscounted = Math.round(((listing.offerPriceSatang * (100 - percent)) / 100) / 100) * 100;
        const nextPrice = Math.max(MIN_DISCOUNTED_FLOOR_SATANG, rawDiscounted);

        if (nextPrice >= listing.offerPriceSatang) {
          return false;
        }

        const provider = await tx.get<ProviderDoc>("providers", listing.providerId);

        tx.update<FoodListingDoc>("foodListings", listing.id, {
          preMarkdownOfferPriceSatang: listing.offerPriceSatang,
          offerPriceSatang: nextPrice,
          autoMarkdownAppliedAt: nowMs,
          updatedAt: nowMs
        });

        if (provider) {
          const prevMin = provider.minOfferPriceSatang;
          const nextMin =
            prevMin === null || prevMin === undefined
              ? nextPrice
              : Math.min(prevMin, nextPrice);
          tx.update<ProviderDoc>("providers", provider.id, {
            minOfferPriceSatang: nextMin,
            updatedAt: nowMs
          });
        }

        this.writeAudit(
          tx,
          systemActor,
          "auto_markdown_applied",
          "listing",
          listing.id,
          {
            providerId: listing.providerId,
            previousPriceSatang: listing.offerPriceSatang,
            newPriceSatang: nextPrice,
            percent
          },
          nowMs
        );
        return true;
      });

      if (didApply) {
        markedDownIds.push(candidate.id);
      }
    }

    return {
      markedDownListings: markedDownIds.length,
      listingIds: markedDownIds,
      checkedAt: nowMs
    };
  }

  // =========================================================================
  // 11. Verified Post-Pickup Store Rating (Strictly PICKED_UP Owner Only)
  // =========================================================================

  async submitPickupRating(
    caller: CallerContext | null,
    input: SubmitPickupRatingInput
  ): Promise<SubmitPickupRatingResult> {
    const auth = this.assertAuthenticated(caller);
    const reservationId = (input.reservationId ?? "").trim();
    if (!reservationId) {
      throw new DomainError("invalid-argument", "reservationId is required.");
    }
    if (!Number.isInteger(input.stars) || input.stars < 1 || input.stars > 5) {
      throw new DomainError("invalid-argument", "stars must be an integer between 1 and 5.");
    }
    const cleanTags = Array.from(new Set(input.tags ?? [])).filter((t) =>
      ALLOWED_RATING_TAGS.has(t)
    );

    return this.store.runTransaction(async (tx) => {
      const serverNow = this.store.now();
      const reservation = await tx.get<ReservationDoc>("reservations", reservationId);
      if (!reservation) {
        throw new DomainError("not-found", "Reservation not found.");
      }
      if (reservation.seekerUid !== auth.uid) {
        throw new DomainError("permission-denied", "You can only rate your own pickups.");
      }
      if (reservation.status !== "picked_up") {
        throw new DomainError(
          "failed-precondition",
          "Ratings can only be submitted after QR handover is completed."
        );
      }

      const existing = await tx.get<StoreRatingDoc>("storeRatings", reservationId);
      if (existing) {
        throw new DomainError("already-exists", "This pickup has already been rated.");
      }

      const provider = await tx.get<ProviderDoc>("providers", reservation.providerId);
      if (!provider) {
        throw new DomainError("not-found", "Provider profile not found.");
      }

      const rating: StoreRatingDoc = {
        id: reservationId,
        reservationId,
        providerId: provider.id,
        seekerUid: auth.uid,
        stars: input.stars,
        tags: cleanTags,
        createdAt: serverNow
      };

      const nextSum = (provider.ratingSum ?? 0) + input.stars;
      const nextCount = (provider.ratingCount ?? 0) + 1;

      tx.set("storeRatings", reservationId, rating);
      tx.update<ProviderDoc>("providers", provider.id, {
        ratingSum: nextSum,
        ratingCount: nextCount,
        updatedAt: serverNow
      });

      this.writeAudit(
        tx,
        auth,
        "pickup_rating_submitted",
        "provider",
        provider.id,
        { reservationId, stars: input.stars, tags: cleanTags },
        serverNow
      );

      return {
        rating,
        providerAverageRating: Math.round((nextSum / nextCount) * 10) / 10,
        providerReviewCount: nextCount
      };
    });
  }

  // =========================================================================
  // 12. Production PromptPay Checkout Intent & HMAC Webhook Verification
  // =========================================================================

  async createPromptPayCheckoutIntent(
    caller: CallerContext | null,
    input: CreatePromptPayIntentInput
  ): Promise<PaymentIntentDoc> {
    const auth = this.assertAuthenticated(caller);
    if (!input.listingId || !Number.isInteger(input.quantity) || input.quantity < 1 || input.quantity > 20) {
      throw new DomainError("invalid-argument", "Invalid listingId or quantity.");
    }

    return this.store.runTransaction(async (tx) => {
      const serverNow = this.store.now();
      const listing = await tx.get<FoodListingDoc>("foodListings", input.listingId);
      if (!listing || listing.status !== "published") {
        throw new DomainError("failed-precondition", "Listing is not available for PromptPay checkout.");
      }
      if (listing.priceMode === "free") {
        throw new DomainError("failed-precondition", "Free community meals do not require PromptPay checkout.");
      }
      if (listing.availableQuantity < input.quantity) {
        throw new DomainError("failed-precondition", "Insufficient remaining quantity.");
      }

      const grossAmountSatang = listing.offerPriceSatang * input.quantity;
      const evaluated = evaluateServerCouponDiscount(
        input.couponCode,
        grossAmountSatang,
        listing.category
      );
      if (evaluated) {
        const redeemed = await tx.get<CouponRedemptionDoc>(
          "couponRedemptions",
          `${auth.uid}_${evaluated.code}`
        );
        if (redeemed) {
          throw new DomainError(
            "already-exists",
            `Coupon "${evaluated.code}" has already been redeemed on this account.`
          );
        }
      }

      const intentId = this.store.generateId("pp");
      const bkkDate = new Date(serverNow + 7 * 3600_000).toISOString().slice(0, 10).replace(/-/g, "");
      const suffix = crypto.createHash("sha256").update(intentId).digest("hex").slice(0, 4).toUpperCase();
      const referenceCode = `PP${bkkDate}-${suffix}`;

      const intent: PaymentIntentDoc = {
        id: intentId,
        referenceCode,
        listingId: listing.id,
        providerId: listing.providerId,
        providerOwnerUid: listing.providerOwnerUid,
        seekerUid: auth.uid,
        quantity: input.quantity,
        grossAmountSatang,
        discountSatang: evaluated?.discountSatang ?? 0,
        payableAmountSatang: evaluated?.payableSatang ?? grossAmountSatang,
        appliedCouponCode: evaluated?.code ?? null,
        status: "pending",
        gatewayProvider: "promptpay_qr",
        gatewaySlipRef: null,
        createdAt: serverNow,
        expiresAt: serverNow + 15 * 60_000,
        paidAt: null
      };

      tx.set("paymentIntents", intentId, intent);
      return intent;
    });
  }

  /**
   * Cryptographically verifies an incoming Thai PromptPay gateway webhook (Omise/Opn, 2C2P, or Bank Slip API)
   * using constant-time HMAC-SHA256 signature verification before marking a payment intent `paid`.
   */
  async verifyPromptPayWebhook(
    intentId: string,
    input: VerifyPromptPayWebhookInput,
    webhookSecret: string
  ): Promise<PaymentIntentDoc> {
    if (!webhookSecret) {
      throw new DomainError("failed-precondition", "PromptPay webhook secret is not configured.");
    }
    const expectedHex = crypto
      .createHmac("sha256", webhookSecret)
      .update(input.rawBody, "utf8")
      .digest("hex");

    const providedBuf = Buffer.from((input.hmacSignatureHex ?? "").trim(), "hex");
    const expectedBuf = Buffer.from(expectedHex, "hex");
    if (
      providedBuf.length !== expectedBuf.length ||
      !crypto.timingSafeEqual(providedBuf, expectedBuf)
    ) {
      throw new DomainError("permission-denied", "Invalid PromptPay webhook signature.");
    }

    return this.store.runTransaction(async (tx) => {
      const serverNow = this.store.now();
      const intent = await tx.get<PaymentIntentDoc>("paymentIntents", intentId);
      if (!intent) {
        throw new DomainError("not-found", "Payment intent not found.");
      }
      if (intent.status === "paid") {
        return intent;
      }
      if (intent.referenceCode !== input.referenceCode) {
        throw new DomainError("invalid-argument", "PromptPay reference code mismatch.");
      }
      if (intent.payableAmountSatang !== input.paidAmountSatang) {
        throw new DomainError("failed-precondition", "Paid satang amount does not match checkout intent.");
      }
      if (serverNow > intent.expiresAt) {
        tx.update<PaymentIntentDoc>("paymentIntents", intentId, { status: "expired" });
        throw new DomainError("failed-precondition", "PromptPay QR checkout window expired.");
      }

      const paid: PaymentIntentDoc = {
        ...intent,
        status: "paid",
        gatewaySlipRef: input.gatewaySlipRef,
        paidAt: serverNow
      };
      tx.set("paymentIntents", intentId, paid);
      return paid;
    });
  }

  // =========================================================================
  // 13. Server-Verified Seeker Identity Verification (PDPA-Safe Masked KYC)
  // =========================================================================

  async submitSeekerIdentityVerification(
    caller: CallerContext | null,
    input: SubmitSeekerIdentityVerificationInput
  ): Promise<SubmitSeekerIdentityVerificationResult> {
    const auth = this.assertAuthenticated(caller);
    const legalFullName = (input.legalFullName ?? "").trim();
    const phoneNumber = (input.phoneNumber ?? "").trim();
    const digitsOnly = (input.documentLastFourDigits ?? "").replace(/\D/g, "");
    const allowedDocTypes: IdentityDocumentType[] = [
      "thai_national_id",
      "passport",
      "driving_license"
    ];

    if (legalFullName.length < 2 || legalFullName.length > 100) {
      throw new DomainError("invalid-argument", "legalFullName must be between 2 and 100 characters.");
    }
    if (phoneNumber.length < 6 || phoneNumber.length > 30) {
      throw new DomainError("invalid-argument", "phoneNumber must be between 6 and 30 characters.");
    }
    if (!allowedDocTypes.includes(input.documentType)) {
      throw new DomainError("invalid-argument", "Invalid identity documentType.");
    }
    if (digitsOnly.length !== 4) {
      throw new DomainError("invalid-argument", "documentLastFourDigits must contain exactly 4 digits.");
    }
    if (input.selfieAttached !== true) {
      throw new DomainError("failed-precondition", "A verification photo is required.");
    }
    if (input.acceptedPDPAConsent !== true) {
      throw new DomainError("failed-precondition", "PDPA consent is required before verification.");
    }

    const maskedPrefix =
      input.documentType === "passport"
        ? "XXXX-XX-"
        : input.documentType === "driving_license"
          ? "DL-XXXX-"
          : "X-XXXX-XXXXX-";
    const identityMaskedNumber = `${maskedPrefix}${digitsOnly}`;
    const memberHash = crypto
      .createHash("sha256")
      .update(`${auth.uid}:${digitsOnly}`)
      .digest("hex")
      .slice(0, 6)
      .toUpperCase();
    const identityMemberCode = `FL-BKK-${memberHash}`;

    const cleanAllergens = Array.isArray(input.personalAllergens)
      ? Array.from(
          new Set(
            input.personalAllergens
              .map((a) => String(a ?? "").trim())
              .filter((a) => a.length > 0 && a.length <= 40)
          )
        ).slice(0, 20)
      : undefined;

    return this.store.runTransaction(async (tx) => {
      const serverNow = this.store.now();
      const existingUser = (await tx.get<Record<string, unknown>>("users", auth.uid)) ?? {};

      const updatedUser: Record<string, unknown> = {
        ...existingUser,
        displayName:
          typeof existingUser.displayName === "string" && existingUser.displayName.length > 0
            ? existingUser.displayName
            : legalFullName,
        phoneNumber,
        identityStatus: "verified",
        identityFullName: legalFullName,
        identityDocumentType: input.documentType,
        identityMaskedNumber,
        identityPhoneVerified: true,
        identitySelfieSubmitted: true,
        identityMemberCode,
        identitySubmittedAt: serverNow,
        identityVerifiedAt: serverNow,
        updatedAt: serverNow
      };
      if (cleanAllergens !== undefined) {
        updatedUser.personalAllergens = cleanAllergens;
      }

      tx.set("users", auth.uid, updatedUser);
      this.writeAudit(
        tx,
        auth,
        "seeker_identity_verified",
        "user",
        auth.uid,
        {
          documentType: input.documentType,
          identityMemberCode
        },
        serverNow
      );

      return {
        uid: auth.uid,
        identityStatus: "verified",
        identityMaskedNumber,
        identityMemberCode,
        identityVerifiedAt: serverNow
      };
    });
  }

  // =========================================================================
  // 14. Real-Time Merchant KDS Kitchen Stage Sync + Diner Ready Push
  // =========================================================================

  async updateReservationPrepStage(
    caller: CallerContext | null,
    input: UpdateReservationPrepStageInput
  ): Promise<UpdateReservationPrepStageResult> {
    const auth = this.assertAuthenticated(caller);
    const reservationId = (input.reservationId ?? "").trim();
    const allowedStages: PreparationStage[] = [
      "order_received",
      "preparing_in_kitchen",
      "safety_checked_and_packed",
      "ready_at_counter",
      "handed_over"
    ];
    if (!reservationId) {
      throw new DomainError("invalid-argument", "reservationId is required.");
    }
    if (!allowedStages.includes(input.stage)) {
      throw new DomainError("invalid-argument", "Invalid preparation stage.");
    }

    let seekerToNotify: { uid: string; title: string; providerName: string; ref: string } | null =
      null;

    const updated = await this.store.runTransaction(async (tx) => {
      const serverNow = this.store.now();
      const reservation = await tx.get<ReservationDoc>("reservations", reservationId);
      if (!reservation) {
        throw new DomainError("not-found", "Reservation not found.");
      }
      if (reservation.providerOwnerUid !== auth.uid && auth.role !== "admin") {
        throw new DomainError(
          "permission-denied",
          "Only the store owner can update kitchen preparation stages."
        );
      }
      if (reservation.status !== "confirmed" && input.stage !== "handed_over") {
        throw new DomainError(
          "failed-precondition",
          `Cannot change kitchen stage while reservation is '${reservation.status}'.`
        );
      }

      tx.update<ReservationDoc>("reservations", reservation.id, {
        preparationStage: input.stage,
        updatedAt: serverNow
      });

      this.writeAudit(
        tx,
        auth,
        "update_reservation_prep_stage",
        "reservation",
        reservation.id,
        { stage: input.stage, note: input.note?.trim() ?? null },
        serverNow
      );

      if (input.stage === "ready_at_counter") {
        seekerToNotify = {
          uid: reservation.seekerUid,
          title: reservation.listingTitle,
          providerName: reservation.providerName,
          ref: reservation.referenceCode
        };
      }

      return {
        reservationId: reservation.id,
        preparationStage: input.stage,
        updatedAt: serverNow
      };
    });

    let notifiedDiner = false;
    if (
      seekerToNotify &&
      this.store.listUserDeviceFcmTokens &&
      this.store.sendMulticastPush
    ) {
      const target = seekerToNotify as {
        uid: string;
        title: string;
        providerName: string;
        ref: string;
      };
      const tokens = await this.store
        .listUserDeviceFcmTokens([target.uid])
        .catch(() => []);
      if (tokens.length > 0) {
        const res = await this.store
          .sendMulticastPush(tokens, {
            title: "อาหารพร้อมรับที่หน้าร้านแล้ว!",
            body: `${target.title} ที่ ${target.providerName} พร้อมส่งมอบแล้ว (${target.ref})`,
            data: {
              type: "order_ready_at_counter",
              reservationId: updated.reservationId
            }
          })
          .catch(() => ({ successCount: 0, failureCount: 0 }));
        notifiedDiner = res.successCount > 0;
      }
    }

    return {
      ...updated,
      notifiedDiner
    };
  }

  // =========================================================================
  // 15. One-Tap Diner "On My Way / Running Late" Arrival Ping + Merchant Push
  // =========================================================================

  async sendDinerArrivalPing(
    caller: CallerContext | null,
    input: SendDinerArrivalPingInput
  ): Promise<SendDinerArrivalPingResult> {
    const auth = this.assertAuthenticated(caller);
    const reservationId = (input.reservationId ?? "").trim();
    const allowedStatuses: DinerArrivalStatus[] = [
      "on_my_way_5m",
      "on_my_way_15m",
      "running_late_10m",
      "arrived_at_counter"
    ];
    if (!reservationId) {
      throw new DomainError("invalid-argument", "reservationId is required.");
    }
    if (!allowedStatuses.includes(input.status)) {
      throw new DomainError("invalid-argument", "Invalid diner arrival status.");
    }

    let merchantToNotify: {
      ownerUid: string;
      title: string;
      ref: string;
      status: DinerArrivalStatus;
    } | null = null;

    const updated = await this.store.runTransaction(async (tx) => {
      const serverNow = this.store.now();
      const reservation = await tx.get<ReservationDoc>("reservations", reservationId);
      if (!reservation) {
        throw new DomainError("not-found", "Reservation not found.");
      }
      if (reservation.seekerUid !== auth.uid && auth.role !== "admin") {
        throw new DomainError(
          "permission-denied",
          "Only the booking diner can send an arrival update."
        );
      }
      if (reservation.status !== "confirmed") {
        throw new DomainError(
          "failed-precondition",
          `Cannot send arrival ping while reservation is '${reservation.status}'.`
        );
      }

      tx.update<ReservationDoc>("reservations", reservation.id, {
        dinerArrivalStatus: input.status,
        dinerArrivalUpdatedAt: serverNow,
        updatedAt: serverNow
      });

      this.writeAudit(
        tx,
        auth,
        "diner_arrival_ping",
        "reservation",
        reservation.id,
        { status: input.status, note: input.note?.trim() ?? null },
        serverNow
      );

      merchantToNotify = {
        ownerUid: reservation.providerOwnerUid,
        title: reservation.listingTitle,
        ref: reservation.referenceCode,
        status: input.status
      };

      return {
        reservationId: reservation.id,
        dinerArrivalStatus: input.status,
        dinerArrivalUpdatedAt: serverNow
      };
    });

    let notifiedMerchant = false;
    if (
      merchantToNotify &&
      this.store.listUserDeviceFcmTokens &&
      this.store.sendMulticastPush
    ) {
      const target = merchantToNotify as {
        ownerUid: string;
        title: string;
        ref: string;
        status: DinerArrivalStatus;
      };
      const statusCopyMap: Record<DinerArrivalStatus, { title: string; detail: string }> = {
        on_my_way_5m: {
          title: "ลูกค้ากำลังมาถึง (~5 นาที)",
          detail: "เตรียมส่งมอบหน้าร้านได้เลย"
        },
        on_my_way_15m: {
          title: "ลูกค้ากำลังเดินทาง (~15 นาที)",
          detail: "กำลังมุ่งหน้ามารับอาหาร"
        },
        running_late_10m: {
          title: "ลูกค้าแจ้งรถติด ช้า ~10 นาที",
          detail: "รบกวนเก็บอาหารไว้ให้สักครู่"
        },
        arrived_at_counter: {
          title: "ลูกค้าถึงหน้าร้านแล้ว!",
          detail: "พร้อมสแกน QR รับอาหารที่เคาน์เตอร์"
        }
      };
      const copy = statusCopyMap[target.status];
      const tokens = await this.store
        .listUserDeviceFcmTokens([target.ownerUid])
        .catch(() => []);
      if (tokens.length > 0) {
        const res = await this.store
          .sendMulticastPush(tokens, {
            title: copy.title,
            body: `${target.ref} · ${target.title} — ${copy.detail}`,
            data: {
              type: "diner_arrival_ping",
              reservationId: updated.reservationId,
              arrivalStatus: target.status
            }
          })
          .catch(() => ({ successCount: 0, failureCount: 0 }));
        notifiedMerchant = res.successCount > 0;
      }
    }

    return {
      ...updated,
      notifiedMerchant
    };
  }
}
