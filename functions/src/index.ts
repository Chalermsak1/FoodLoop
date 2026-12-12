import * as admin from "firebase-admin";
import { CallableRequest, HttpsError, onCall, onRequest } from "firebase-functions/v2/https";
import { onSchedule } from "firebase-functions/v2/scheduler";
import { FirestoreDataStore } from "./services/dataStore";
import { CallerContext, FoodLoopService } from "./services/foodLoopService";
import {
  ApproveProviderInput,
  CancelReservationInput,
  CompletePickupInput,
  CreatePromptPayIntentInput,
  CreateReservationInput,
  DeleteAccountInput,
  PauseTargetInput,
  PublishListingInput,
  ReportInput,
  SendDinerArrivalPingInput,
  SubmitPickupRatingInput,
  SubmitProviderApplicationInput,
  SubmitSeekerIdentityVerificationInput,
  UpdateListingInput,
  UpdateReservationPrepStageInput,
  UserRole
} from "./types";
import { DomainError } from "./validators";

admin.initializeApp();

const dataStore = new FirestoreDataStore(admin.firestore());
const service = new FoodLoopService(dataStore);

const REGION = "asia-southeast1";

function extractCaller(request: CallableRequest<unknown>): CallerContext | null {
  if (!request.auth) return null;
  const token = request.auth.token as Record<string, unknown>;
  const rawRole = token.role;
  const role: UserRole =
    rawRole === "admin" || rawRole === "provider" ? rawRole : "seeker";
  const providerId = typeof token.providerId === "string" ? token.providerId : undefined;
  return { uid: request.auth.uid, role, providerId };
}

function handleError(err: unknown): never {
  if (err instanceof DomainError) {
    throw new HttpsError(err.code, err.message);
  }
  if (err instanceof HttpsError) {
    throw err;
  }
  console.error("[FoodLoop] Unexpected error:", err);
  throw new HttpsError("internal", "An unexpected server error occurred.");
}

export const submitProviderApplication = onCall(
  { region: REGION },
  async (request: CallableRequest<SubmitProviderApplicationInput>) => {
    try {
      return await service.submitProviderApplication(extractCaller(request), request.data);
    } catch (err) {
      handleError(err);
    }
  }
);

export const approveProvider = onCall(
  { region: REGION },
  async (request: CallableRequest<ApproveProviderInput>) => {
    try {
      return await service.approveProvider(extractCaller(request), request.data);
    } catch (err) {
      handleError(err);
    }
  }
);

export const publishListing = onCall(
  { region: REGION },
  async (request: CallableRequest<PublishListingInput>) => {
    try {
      return await service.publishListing(extractCaller(request), request.data);
    } catch (err) {
      handleError(err);
    }
  }
);

export const updateListing = onCall(
  { region: REGION },
  async (request: CallableRequest<UpdateListingInput>) => {
    try {
      return await service.updateListing(extractCaller(request), request.data);
    } catch (err) {
      handleError(err);
    }
  }
);

export const createReservation = onCall(
  { region: REGION },
  async (request: CallableRequest<CreateReservationInput>) => {
    try {
      return await service.createReservation(extractCaller(request), request.data);
    } catch (err) {
      handleError(err);
    }
  }
);

export const cancelReservation = onCall(
  { region: REGION },
  async (request: CallableRequest<CancelReservationInput>) => {
    try {
      return await service.cancelReservation(extractCaller(request), request.data);
    } catch (err) {
      handleError(err);
    }
  }
);

export const completePickup = onCall(
  { region: REGION },
  async (request: CallableRequest<CompletePickupInput>) => {
    try {
      return await service.completePickup(extractCaller(request), request.data);
    } catch (err) {
      handleError(err);
    }
  }
);

export const reportListingOrProvider = onCall(
  { region: REGION },
  async (request: CallableRequest<ReportInput>) => {
    try {
      return await service.reportListingOrProvider(extractCaller(request), request.data);
    } catch (err) {
      handleError(err);
    }
  }
);

export const pauseProviderOrListing = onCall(
  { region: REGION },
  async (request: CallableRequest<PauseTargetInput>) => {
    try {
      return await service.pauseProviderOrListing(extractCaller(request), request.data);
    } catch (err) {
      handleError(err);
    }
  }
);

export const deleteMyAccount = onCall(
  { region: REGION },
  async (request: CallableRequest<DeleteAccountInput>) => {
    try {
      return await service.deleteMyAccount(extractCaller(request), request.data);
    } catch (err) {
      handleError(err);
    }
  }
);

export const submitPickupRating = onCall(
  { region: REGION },
  async (request: CallableRequest<SubmitPickupRatingInput>) => {
    try {
      return await service.submitPickupRating(extractCaller(request), request.data);
    } catch (err) {
      handleError(err);
    }
  }
);

export const createPromptPayCheckoutIntent = onCall(
  { region: REGION },
  async (request: CallableRequest<CreatePromptPayIntentInput>) => {
    try {
      return await service.createPromptPayCheckoutIntent(extractCaller(request), request.data);
    } catch (err) {
      handleError(err);
    }
  }
);

export const submitSeekerIdentityVerification = onCall(
  { region: REGION },
  async (request: CallableRequest<SubmitSeekerIdentityVerificationInput>) => {
    try {
      return await service.submitSeekerIdentityVerification(extractCaller(request), request.data);
    } catch (err) {
      handleError(err);
    }
  }
);

export const updateReservationPrepStage = onCall(
  { region: REGION },
  async (request: CallableRequest<UpdateReservationPrepStageInput>) => {
    try {
      return await service.updateReservationPrepStage(extractCaller(request), request.data);
    } catch (err) {
      handleError(err);
    }
  }
);

export const sendDinerArrivalPing = onCall(
  { region: REGION },
  async (request: CallableRequest<SendDinerArrivalPingInput>) => {
    try {
      return await service.sendDinerArrivalPing(extractCaller(request), request.data);
    } catch (err) {
      handleError(err);
    }
  }
);

/**
 * Production HTTPS PromptPay payment gateway webhook (Omise/Opn, 2C2P, or Thai Bank Slip API).
 * Validates `x-foodloop-signature` HMAC-SHA256 in constant time against `PROMPTPAY_WEBHOOK_SECRET`.
 */
export const verifyPromptPayWebhook = onRequest(
  { region: REGION },
  async (req, res) => {
    if (req.method !== "POST") {
      res.status(405).json({ error: "method-not-allowed" });
      return;
    }
    const webhookSecret = process.env.PROMPTPAY_WEBHOOK_SECRET ?? "";
    const sigHeader = req.header("x-foodloop-signature") ?? "";
    const rawBody = req.rawBody ? req.rawBody.toString("utf8") : JSON.stringify(req.body ?? {});
    const body = (req.body ?? {}) as Record<string, unknown>;
    const intentId = typeof body.intentId === "string" ? body.intentId.trim() : "";
    const referenceCode = typeof body.referenceCode === "string" ? body.referenceCode.trim() : "";
    const paidAmountSatang = typeof body.paidAmountSatang === "number" ? body.paidAmountSatang : -1;
    const gatewaySlipRef = typeof body.gatewaySlipRef === "string" ? body.gatewaySlipRef.trim() : "";

    if (!intentId || !referenceCode || !gatewaySlipRef || !Number.isInteger(paidAmountSatang)) {
      res.status(400).json({ error: "invalid-argument", message: "Missing required webhook fields." });
      return;
    }

    try {
      const verified = await service.verifyPromptPayWebhook(
        intentId,
        {
          referenceCode,
          paidAmountSatang,
          gatewaySlipRef,
          rawBody,
          hmacSignatureHex: sigHeader
        },
        webhookSecret
      );
      res.status(200).json({ ok: true, paymentIntent: verified });
    } catch (err) {
      if (err instanceof DomainError) {
        const statusMap: Record<string, number> = {
          "invalid-argument": 400,
          "unauthenticated": 401,
          "permission-denied": 403,
          "not-found": 404,
          "failed-precondition": 409,
          "already-exists": 409
        };
        res.status(statusMap[err.code] ?? 400).json({ error: err.code, message: err.message });
        return;
      }
      console.error("[FoodLoop] PromptPay webhook unexpected error:", err);
      res.status(500).json({ error: "internal", message: "Webhook verification failed." });
    }
  }
);

export const sweepExpiredListingsAndReservations = onSchedule(
  {
    schedule: "every 5 minutes",
    region: REGION,
    timeZone: "Asia/Bangkok"
  },
  async () => {
    const result = await service.sweepExpiredListingsAndReservations();
    console.log("[FoodLoop] Expiration sweep completed:", result);
  }
);

export const runAutoMarkdownSweep = onSchedule(
  {
    schedule: "every 10 minutes",
    region: REGION,
    timeZone: "Asia/Bangkok"
  },
  async () => {
    const result = await service.runAutoMarkdownSweep();
    console.log("[FoodLoop] Auto-markdown sweep completed:", result);
  }
);
