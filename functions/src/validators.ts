import {
  CreateReservationInput,
  PILOT_CONFIG,
  PublishListingInput,
  ReportInput,
  SubmitProviderApplicationInput
} from "./types";

export class DomainError extends Error {
  constructor(
    public readonly code:
      | "unauthenticated"
      | "permission-denied"
      | "invalid-argument"
      | "failed-precondition"
      | "not-found"
      | "already-exists",
    message: string
  ) {
    super(message);
    this.name = "DomainError";
  }
}

export function isValidCityAndZone(cityId: string, zoneId: string): boolean {
  const cities = PILOT_CONFIG.supportedCities as Record<
    string,
    { zones: readonly { id: string }[] }
  >;
  const city = cities[cityId];
  if (!city) return false;
  return city.zones.some((z) => z.id === zoneId);
}

export function validateProviderApplication(
  input: SubmitProviderApplicationInput
): void {
  if (!input.name || input.name.trim().length < 2 || input.name.trim().length > 120) {
    throw new DomainError("invalid-argument", "Store name must be 2–120 characters.");
  }
  if (!input.contactName || input.contactName.trim().length < 2 || input.contactName.trim().length > 100) {
    throw new DomainError("invalid-argument", "Contact person name is required.");
  }
  if (!input.phone || input.phone.trim().length < 6 || input.phone.trim().length > 30) {
    throw new DomainError("invalid-argument", "Valid store contact phone is required.");
  }
  if (!isValidCityAndZone(input.cityId, input.zoneId)) {
    throw new DomainError("invalid-argument", "Unsupported pilot city or zone.");
  }
  if (!input.pickupAddress || input.pickupAddress.trim().length < 5 || input.pickupAddress.trim().length > 300) {
    throw new DomainError("invalid-argument", "Pickup address must be 5–300 characters.");
  }
  if (
    !input.geoPoint ||
    typeof input.geoPoint.latitude !== "number" ||
    typeof input.geoPoint.longitude !== "number" ||
    input.geoPoint.latitude < -90 ||
    input.geoPoint.latitude > 90 ||
    input.geoPoint.longitude < -180 ||
    input.geoPoint.longitude > 180
  ) {
    throw new DomainError("invalid-argument", "Valid store coordinates are required.");
  }
}

export function validateListingPayload(
  input: PublishListingInput,
  serverNowMs: number
): void {
  if (!input.title || input.title.trim().length < 2 || input.title.trim().length > 120) {
    throw new DomainError("invalid-argument", "Listing title must be 2–120 characters.");
  }
  if (!input.description || input.description.trim().length < 2 || input.description.trim().length > 600) {
    throw new DomainError("invalid-argument", "Listing description must be 2–600 characters.");
  }
  if (!PILOT_CONFIG.supportedCategories.includes(input.category)) {
    throw new DomainError("invalid-argument", "Unsupported food category.");
  }
  if (!Array.isArray(input.imagePaths) || input.imagePaths.length < 1 || input.imagePaths.length > 5) {
    throw new DomainError("invalid-argument", "At least 1 listing image (max 5) is required.");
  }
  for (const path of input.imagePaths) {
    if (typeof path !== "string" || path.trim().length === 0 || path.length > 500) {
      throw new DomainError("invalid-argument", "Invalid image path.");
    }
  }

  // Quantity validation
  if (
    !Number.isInteger(input.totalQuantity) ||
    input.totalQuantity < 1 ||
    input.totalQuantity > PILOT_CONFIG.maxUnitsPerListing
  ) {
    throw new DomainError(
      "invalid-argument",
      `totalQuantity must be an integer between 1 and ${PILOT_CONFIG.maxUnitsPerListing}.`
    );
  }

  // Pricing rules (Section 5.1 — strict Int satang, never floating point)
  if (!Number.isInteger(input.offerPriceSatang)) {
    throw new DomainError("invalid-argument", "offerPriceSatang must be an integer in THB satang.");
  }
  if (input.originalPriceSatang !== undefined && input.originalPriceSatang !== null) {
    if (!Number.isInteger(input.originalPriceSatang)) {
      throw new DomainError("invalid-argument", "originalPriceSatang must be an integer in THB satang.");
    }
  }

  if (input.priceMode === "free") {
    if (input.offerPriceSatang !== 0) {
      throw new DomainError("invalid-argument", "FREE listings must have offerPriceSatang == 0.");
    }
    if (input.originalPriceSatang !== undefined && input.originalPriceSatang !== null) {
      throw new DomainError("invalid-argument", "FREE listings must have originalPriceSatang == null.");
    }
  } else if (input.priceMode === "discounted") {
    if (input.offerPriceSatang <= 0) {
      throw new DomainError("invalid-argument", "DISCOUNTED listings must have offerPriceSatang > 0.");
    }
    if (input.originalPriceSatang !== undefined && input.originalPriceSatang !== null) {
      if (input.originalPriceSatang <= input.offerPriceSatang) {
        throw new DomainError(
          "invalid-argument",
          "For DISCOUNTED listings, originalPriceSatang must be strictly greater than offerPriceSatang."
        );
      }
    }
  } else {
    throw new DomainError("invalid-argument", "priceMode must be 'free' or 'discounted'.");
  }

  // Timestamps & pickup window rules (Section 5.2)
  if (!Number.isFinite(input.preparedAt) || input.preparedAt > serverNowMs + 60_000) {
    throw new DomainError("invalid-argument", "preparedAt cannot be in the future.");
  }
  if (!Number.isFinite(input.pickupStartAt) || !Number.isFinite(input.pickupEndAt)) {
    throw new DomainError("invalid-argument", "Valid pickupStartAt and pickupEndAt are required.");
  }
  if (input.pickupStartAt >= input.pickupEndAt) {
    throw new DomainError("invalid-argument", "pickupStartAt must be earlier than pickupEndAt.");
  }
  if (input.pickupEndAt <= serverNowMs) {
    throw new DomainError("invalid-argument", "pickupEndAt must be in the future when publishing.");
  }
  const windowMinutes = (input.pickupEndAt - input.pickupStartAt) / 60_000;
  if (
    windowMinutes < PILOT_CONFIG.minPickupWindowMinutes ||
    windowMinutes > PILOT_CONFIG.maxPickupWindowMinutes
  ) {
    throw new DomainError(
      "invalid-argument",
      `Pickup window must be between ${PILOT_CONFIG.minPickupWindowMinutes} and ${PILOT_CONFIG.maxPickupWindowMinutes} minutes.`
    );
  }

  // Food safety & allergen rules (Section 5.2 & 12.1)
  if (!PILOT_CONFIG.supportedStorageMethods.includes(input.storageMethod)) {
    throw new DomainError("invalid-argument", "Unsupported storageMethod.");
  }
  if (input.storageAttestation !== true) {
    throw new DomainError(
      "invalid-argument",
      "Provider must confirm storage and food handling attestation before publishing."
    );
  }
  if (typeof input.allergenUnknown !== "boolean") {
    throw new DomainError("invalid-argument", "allergenUnknown flag must be explicitly specified.");
  }
  if (!Array.isArray(input.allergenDisclosure) || input.allergenDisclosure.length > 30) {
    throw new DomainError("invalid-argument", "allergenDisclosure must be an array of at most 30 items.");
  }
  // Never allow silently empty disclosure without explicitly acknowledging either allergens or unknown state
  if (!input.allergenUnknown && input.allergenDisclosure.length === 0) {
    throw new DomainError(
      "invalid-argument",
      "Specify known allergens or explicitly mark allergenUnknown = true; FoodLoop never defaults to allergen-free."
    );
  }
}

export function validateCreateReservationInput(input: CreateReservationInput): void {
  if (!input.listingId || input.listingId.trim().length === 0) {
    throw new DomainError("invalid-argument", "listingId is required.");
  }
  if (
    !Number.isInteger(input.quantity) ||
    input.quantity < 1 ||
    input.quantity > PILOT_CONFIG.maxUnitsPerReservation
  ) {
    throw new DomainError(
      "invalid-argument",
      `quantity must be an integer between 1 and ${PILOT_CONFIG.maxUnitsPerReservation}.`
    );
  }
  if (!input.requestId || input.requestId.trim().length < 8 || input.requestId.trim().length > 128) {
    throw new DomainError("invalid-argument", "A unique requestId (8–128 chars) is required for idempotency.");
  }
}

export function validateReportInput(input: ReportInput): void {
  if (!["listing", "provider", "reservation"].includes(input.targetType)) {
    throw new DomainError("invalid-argument", "Invalid report targetType.");
  }
  if (!input.targetId || input.targetId.trim().length === 0) {
    throw new DomainError("invalid-argument", "targetId is required.");
  }
  if (!input.reason || input.reason.trim().length < 2 || input.reason.trim().length > 120) {
    throw new DomainError("invalid-argument", "Report reason is required.");
  }
  if (!input.description || input.description.trim().length < 5 || input.description.trim().length > 1000) {
    throw new DomainError("invalid-argument", "Report description must be 5–1000 characters.");
  }
}
