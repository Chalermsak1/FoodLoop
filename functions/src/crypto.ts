import * as crypto from "crypto";

const DEFAULT_DEV_PEPPER = "foodloop-dev-emulator-pepper-do-not-use-in-prod";

function getTokenPepper(): string {
  return process.env.FOODLOOP_TOKEN_PEPPER || DEFAULT_DEV_PEPPER;
}

/**
 * Generates an opaque, unguessable 256-bit pickup token deterministically tied
 * to (uid, requestId) using server-only HMAC-SHA256.
 *
 * - Contains ZERO PII (no name, phone, email, or address).
 * - Never stored in plaintext in Firestore (only SHA-256 hash is persisted).
 * - Deterministic across Firestore transaction retries and idempotent client retries (T-05, T-14).
 */
export function deriveOpaquePickupToken(uid: string, requestId: string): string {
  return crypto
    .createHmac("sha256", getTokenPepper())
    .update(`foodloop:pickup:v1:${uid}:${requestId}`)
    .digest("base64url");
}

/**
 * Computes SHA-256 hex digest of an opaque pickup token for backend lookup.
 */
export function hashPickupToken(rawToken: string): string {
  return crypto.createHash("sha256").update(rawToken.trim()).digest("hex");
}

/**
 * Generates a human-readable pickup reference code (e.g. #FL20261123-A7F2).
 */
export function generateReferenceCode(nowMs: number, seed: string): string {
  const bangkokOffsetMs = 7 * 60 * 60 * 1000;
  const local = new Date(nowMs + bangkokOffsetMs);
  const yyyy = local.getUTCFullYear();
  const mm = String(local.getUTCMonth() + 1).padStart(2, "0");
  const dd = String(local.getUTCDate()).padStart(2, "0");
  const suffix = crypto
    .createHash("sha256")
    .update(`${nowMs}:${seed}`)
    .digest("hex")
    .slice(0, 4)
    .toUpperCase();
  return `#FL${yyyy}${mm}${dd}-${suffix}`;
}

export function normalizeReferenceCode(input: string): string {
  const trimmed = input.trim().toUpperCase();
  if (!trimmed) return "";
  return trimmed.startsWith("#") ? trimmed : `#${trimmed}`;
}
