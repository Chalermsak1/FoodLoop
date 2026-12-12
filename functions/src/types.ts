export type PriceMode = "free" | "discounted";

export type ListingStatus =
  | "draft"
  | "published"
  | "paused"
  | "sold_out"
  | "removed";

export type ReservationStatus =
  | "confirmed"
  | "picked_up"
  | "cancelled_by_seeker"
  | "cancelled_by_provider"
  | "expired"
  | "no_show";

export type PreparationStage =
  | "order_received"
  | "preparing_in_kitchen"
  | "safety_checked_and_packed"
  | "ready_at_counter"
  | "handed_over";

export type VerificationStatus =
  | "pending"
  | "approved"
  | "rejected"
  | "suspended";

export type UserRole = "seeker" | "provider" | "admin";

export type PickupVerificationOutcome =
  | "VALID"
  | "ALREADY_USED"
  | "EXPIRED"
  | "INVALID";

export type ReportTargetType = "listing" | "provider" | "reservation";
export type ReportStatus = "open" | "investigating" | "resolved" | "dismissed";

export const PILOT_CONFIG = {
  currency: "THB",
  defaultCityId: "bangkok",
  maxUnitsPerListing: 50,
  maxUnitsPerReservation: 3,
  minPickupWindowMinutes: 15,
  maxPickupWindowMinutes: 360, // configurable pilot upper bound (6h)
  maxPickupHorizonHours: 24, // max food-safety cutoff horizon from preparedAt
  pickupGraceMinutes: 15,
  supportedCities: {
    bangkok: {
      id: "bangkok",
      nameTh: "กรุงเทพมหานคร",
      nameEn: "Bangkok",
      timezone: "Asia/Bangkok",
      zones: [
        { id: "pathumwan", nameTh: "เขตปทุมวัน / สยาม", nameEn: "Pathum Wan / Siam" },
        { id: "phayathai", nameTh: "อารีย์ / พญาไท", nameEn: "Ari / Phaya Thai" },
        { id: "silom", nameTh: "สีลม / สาทร", nameEn: "Silom / Sathorn" }
      ]
    }
  },
  supportedCategories: [
    "cooked_meal",
    "bakery",
    "beverage",
    "fresh_produce",
    "mixed_box"
  ] as const,
  supportedStorageMethods: [
    "chilled_below_5c",
    "hot_above_63c",
    "ambient_sealed",
    "frozen"
  ] as const
} as const;

export type FoodCategory = (typeof PILOT_CONFIG.supportedCategories)[number];
export type StorageMethod = (typeof PILOT_CONFIG.supportedStorageMethods)[number];

export interface GeoPointData {
  latitude: number;
  longitude: number;
}

export interface ProviderDoc {
  id: string;
  ownerUid: string;
  name: string;
  phone: string;
  contactName: string;
  cityId: string;
  zoneId: string;
  pickupAddress: string;
  pickupInstructions: string;
  openingHours: string;
  geoPoint: GeoPointData;
  geohash?: string;
  activeListingCount?: number;
  minOfferPriceSatang?: number | null;
  coverImagePath?: string | null;
  ratingSum?: number;
  ratingCount?: number;
  verificationStatus: VerificationStatus;
  verificationNotes?: string | null;
  approvedAt?: number | null; // Epoch ms
  createdAt: number;
  updatedAt: number;
}

export interface FoodListingDoc {
  id: string;
  providerId: string;
  providerOwnerUid: string;
  providerName: string;
  cityId: string;
  zoneId: string;
  pickupAddress: string;
  pickupInstructions: string;
  geoPoint: GeoPointData;
  geohash?: string;
  title: string;
  description: string;
  category: FoodCategory;
  imagePaths: string[];
  priceMode: PriceMode;
  originalPriceSatang: number | null;
  offerPriceSatang: number;
  currency: "THB";
  totalQuantity: number;
  availableQuantity: number;
  pickedUpQuantity: number;
  preparedAt: number; // Epoch ms
  pickupStartAt: number; // Epoch ms
  pickupEndAt: number; // Epoch ms
  storageMethod: StorageMethod;
  storageAttestation: boolean;
  allergenDisclosure: string[];
  allergenUnknown: boolean;
  autoMarkdownEnabled?: boolean;
  autoMarkdownWindowMinutes?: number;
  autoMarkdownPercent?: number;
  autoMarkdownAppliedAt?: number | null;
  preMarkdownOfferPriceSatang?: number | null;
  status: ListingStatus;
  createdAt: number;
  updatedAt: number;
}

export type DinerArrivalStatus =
  | "on_my_way_5m"
  | "on_my_way_15m"
  | "running_late_10m"
  | "arrived_at_counter";

export interface ReservationDoc {
  id: string;
  referenceCode: string; // e.g. #FL20261123-4821
  listingId: string;
  listingTitle: string;
  providerId: string;
  providerOwnerUid: string;
  providerName: string;
  pickupAddress: string;
  pickupInstructions: string;
  seekerUid: string;
  quantity: number;
  status: ReservationStatus;
  priceMode: PriceMode;
  amountDueSatang: number;
  paymentMode: "none" | "pay_at_pickup";
  pickupTokenHash: string;
  tokenConsumed: boolean;
  pickupStartAt: number;
  pickupEndAt: number;
  requestId: string;
  cancellationReason?: string | null;
  stockReturned?: boolean;
  appliedCouponCode?: string | null;
  discountSatang?: number;
  paymentIntentId?: string | null;
  preparationStage?: PreparationStage;
  dinerArrivalStatus?: DinerArrivalStatus | null;
  dinerArrivalUpdatedAt?: number | null;
  createdAt: number;
  updatedAt: number;
  pickedUpAt?: number | null;
}

export interface IdempotencyDoc {
  key: string;
  uid: string;
  action: "create_reservation" | "cancel_reservation";
  targetId: string;
  createdAt: number;
}

export interface ReportDoc {
  id: string;
  reporterUid: string;
  targetType: ReportTargetType;
  targetId: string;
  reason: string;
  description: string;
  status: ReportStatus;
  resolutionNotes?: string | null;
  createdAt: number;
  resolvedAt?: number | null;
}

export interface AuditEventDoc {
  id: string;
  actorUid: string;
  actorRole: UserRole;
  action: string;
  targetType: string;
  targetId: string;
  metadata: Record<string, unknown>;
  createdAt: number;
}

export interface ImpactEventDoc {
  id: string;
  reservationId: string;
  providerId: string;
  providerOwnerUid: string;
  seekerUid: string;
  cityId: string;
  zoneId: string;
  quantity: number;
  priceMode: PriceMode;
  occurredAt: number;
}

export interface ImpactSummaryDoc {
  id: string;
  scope: "city" | "provider" | "seeker";
  cityId?: string;
  providerId?: string;
  providerOwnerUid?: string;
  seekerUid?: string;
  totalUnits: number;
  freeUnits: number;
  discountedUnits: number;
  completedPickups: number;
  updatedAt: number;
}

// --- Input / Output Contracts ---

export interface SubmitProviderApplicationInput {
  name: string;
  phone: string;
  contactName: string;
  cityId: string;
  zoneId: string;
  pickupAddress: string;
  pickupInstructions?: string;
  openingHours?: string;
  geoPoint: GeoPointData;
}

export interface ApproveProviderInput {
  providerId: string;
  decision: "approved" | "rejected" | "suspended";
  reason: string;
}

export interface PublishListingInput {
  draftId?: string;
  providerId: string;
  title: string;
  description: string;
  category: FoodCategory;
  imagePaths: string[];
  priceMode: PriceMode;
  originalPriceSatang?: number | null;
  offerPriceSatang: number;
  totalQuantity: number;
  preparedAt: number; // Epoch ms
  pickupStartAt: number; // Epoch ms
  pickupEndAt: number; // Epoch ms
  storageMethod: StorageMethod;
  storageAttestation: boolean;
  allergenDisclosure: string[];
  allergenUnknown: boolean;
  autoMarkdownEnabled?: boolean;
  autoMarkdownWindowMinutes?: number;
  autoMarkdownPercent?: number;
}

export interface UpdateListingInput {
  listingId: string;
  totalQuantity?: number;
  status?: "published" | "paused" | "removed";
  offerPriceSatang?: number;
  pickupEndAt?: number;
  reason?: string;
}

export interface CreateReservationInput {
  listingId: string;
  quantity: number;
  requestId: string;
  couponCode?: string | null;
  paymentIntentId?: string | null;
}

export type IdentityDocumentType = "thai_national_id" | "passport" | "driving_license";

export interface SubmitSeekerIdentityVerificationInput {
  legalFullName: string;
  phoneNumber: string;
  documentType: IdentityDocumentType;
  documentLastFourDigits: string;
  selfieAttached: boolean;
  acceptedPDPAConsent: boolean;
  personalAllergens?: string[];
}

export interface SubmitSeekerIdentityVerificationResult {
  uid: string;
  identityStatus: "verified";
  identityMaskedNumber: string;
  identityMemberCode: string;
  identityVerifiedAt: number;
}

export interface UpdateReservationPrepStageInput {
  reservationId: string;
  stage: PreparationStage;
  note?: string | null;
}

export interface UpdateReservationPrepStageResult {
  reservationId: string;
  preparationStage: PreparationStage;
  notifiedDiner: boolean;
  updatedAt: number;
}

export interface CouponRedemptionDoc {
  id: string;
  seekerUid: string;
  couponCode: string;
  reservationId: string;
  discountSatang: number;
  createdAt: number;
}

export type StoreRatingTag = "fresh" | "generous" | "friendly" | "well_packed";

export interface StoreRatingDoc {
  id: string; // reservationId (strictly 1 rating per completed pickup)
  reservationId: string;
  providerId: string;
  seekerUid: string;
  stars: number;
  tags: StoreRatingTag[];
  createdAt: number;
}

export interface SubmitPickupRatingInput {
  reservationId: string;
  stars: number;
  tags: StoreRatingTag[];
}

export interface SubmitPickupRatingResult {
  rating: StoreRatingDoc;
  providerAverageRating: number;
  providerReviewCount: number;
}

export interface PaymentIntentDoc {
  id: string;
  referenceCode: string;
  listingId: string;
  providerId: string;
  providerOwnerUid: string;
  seekerUid: string;
  quantity: number;
  grossAmountSatang: number;
  discountSatang: number;
  payableAmountSatang: number;
  appliedCouponCode?: string | null;
  status: "pending" | "paid" | "expired" | "refunded";
  gatewayProvider: "promptpay_qr";
  gatewaySlipRef?: string | null;
  createdAt: number;
  expiresAt: number;
  paidAt?: number | null;
}

export interface CreatePromptPayIntentInput {
  listingId: string;
  quantity: number;
  couponCode?: string | null;
}

export interface VerifyPromptPayWebhookInput {
  referenceCode: string;
  paidAmountSatang: number;
  gatewaySlipRef: string;
  rawBody: string;
  hmacSignatureHex: string;
}

export interface PickupPassResult {
  reservation: Omit<ReservationDoc, "pickupTokenHash">;
  rawPickupToken: string;
  idempotentReplay: boolean;
}

export interface CancelReservationInput {
  reservationId: string;
  reason: string;
  requestId: string;
}

export interface CompletePickupInput {
  rawToken?: string;
  referenceCode?: string;
}

export interface CompletePickupResult {
  outcome: PickupVerificationOutcome;
  message: string;
  receipt?: {
    reservationId: string;
    referenceCode: string;
    listingTitle: string;
    quantity: number;
    priceMode: PriceMode;
    amountDueSatang: number;
    pickedUpAt: number;
  };
}

export interface ReportInput {
  targetType: ReportTargetType;
  targetId: string;
  reason: string;
  description: string;
}

export interface PauseTargetInput {
  targetType: "provider" | "listing";
  targetId: string;
  reason: string;
}

export interface DeleteAccountInput {
  reason?: string;
}

export interface DeleteAccountResult {
  deletedUid: string;
  cancelledReservations: number;
  deletedDevices: number;
}

export interface SweepExpiredResult {
  expiredReservations: number;
  expiredListings: number;
  notifiedTokens: number;
  checkedAt: number;
}

export interface AutoMarkdownSweepResult {
  markedDownListings: number;
  listingIds: string[];
  checkedAt: number;
}

export interface PushNotificationPayload {
  title: string;
  body: string;
  data?: Record<string, string>;
}

export interface SendDinerArrivalPingInput {
  reservationId: string;
  status: DinerArrivalStatus;
  note?: string;
}

export interface SendDinerArrivalPingResult {
  reservationId: string;
  dinerArrivalStatus: DinerArrivalStatus;
  dinerArrivalUpdatedAt: number;
  notifiedMerchant: boolean;
}
