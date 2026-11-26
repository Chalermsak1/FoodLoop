import * as admin from "firebase-admin";
import {
  AuditEventDoc,
  FoodListingDoc,
  IdempotencyDoc,
  ImpactEventDoc,
  ImpactSummaryDoc,
  ProviderDoc,
  ReportDoc,
  ReservationDoc
} from "../types";

export type CollectionName =
  | "providers"
  | "foodListings"
  | "listingDrafts"
  | "reservations"
  | "idempotency"
  | "reports"
  | "auditEvents"
  | "impactEvents"
  | "impactSummaries";

export interface TxContext {
  get<T>(collection: CollectionName, id: string): Promise<T | null>;
  set<T extends object>(collection: CollectionName, id: string, data: T): void;
  update<T extends object>(collection: CollectionName, id: string, partial: Partial<T>): void;
  delete(collection: CollectionName, id: string): void;
}

export interface DataStore {
  now(): number;
  generateId(prefix?: string): string;
  runTransaction<R>(fn: (tx: TxContext) => Promise<R>): Promise<R>;
  findReservationByTokenHash(tokenHash: string): Promise<ReservationDoc | null>;
  findReservationByReferenceCode(referenceCode: string): Promise<ReservationDoc | null>;
  findProviderByOwnerUid(ownerUid: string): Promise<ProviderDoc | null>;
  setAuthCustomClaims?(uid: string, claims: Record<string, unknown>): Promise<void>;
}

/**
 * Production Firestore Admin DataStore implementation.
 * Converts epoch-ms timestamps at the Firestore boundary so Firestore queries
 * and Security Rules operate on native Firestore Timestamp / GeoPoint values.
 */
export class FirestoreDataStore implements DataStore {
  constructor(private readonly db: admin.firestore.Firestore) {}

  now(): number {
    return Date.now();
  }

  generateId(prefix = ""): string {
    const autoId = this.db.collection("_ids").doc().id;
    return prefix ? `${prefix}_${autoId}` : autoId;
  }

  private toFirestoreDoc(data: Record<string, unknown>): Record<string, unknown> {
    const out: Record<string, unknown> = {};
    const timestampFields = new Set([
      "createdAt",
      "updatedAt",
      "approvedAt",
      "preparedAt",
      "pickupStartAt",
      "pickupEndAt",
      "pickedUpAt",
      "resolvedAt",
      "occurredAt"
    ]);
    for (const [k, v] of Object.entries(data)) {
      if (v === undefined) continue;
      if (k === "geoPoint" && v && typeof v === "object") {
        const gp = v as { latitude: number; longitude: number };
        out[k] = new admin.firestore.GeoPoint(gp.latitude, gp.longitude);
      } else if (timestampFields.has(k) && typeof v === "number") {
        out[k] = admin.firestore.Timestamp.fromMillis(v);
      } else {
        out[k] = v;
      }
    }
    return out;
  }

  private fromFirestoreDoc<T>(id: string, data: admin.firestore.DocumentData): T {
    const out: Record<string, unknown> = { id };
    for (const [k, v] of Object.entries(data)) {
      if (v instanceof admin.firestore.Timestamp) {
        out[k] = v.toMillis();
      } else if (v instanceof admin.firestore.GeoPoint) {
        out[k] = { latitude: v.latitude, longitude: v.longitude };
      } else {
        out[k] = v;
      }
    }
    return out as T;
  }

  async runTransaction<R>(fn: (tx: TxContext) => Promise<R>): Promise<R> {
    return this.db.runTransaction(async (fsTx) => {
      const ctx: TxContext = {
        get: async <T>(collection: CollectionName, id: string): Promise<T | null> => {
          const snap = await fsTx.get(this.db.collection(collection).doc(id));
          if (!snap.exists) return null;
          return this.fromFirestoreDoc<T>(snap.id, snap.data()!);
        },
        set: <T extends object>(collection: CollectionName, id: string, data: T): void => {
          fsTx.set(
            this.db.collection(collection).doc(id),
            this.toFirestoreDoc(data as Record<string, unknown>)
          );
        },
        update: <T extends object>(
          collection: CollectionName,
          id: string,
          partial: Partial<T>
        ): void => {
          fsTx.update(
            this.db.collection(collection).doc(id),
            this.toFirestoreDoc(partial as Record<string, unknown>)
          );
        },
        delete: (collection: CollectionName, id: string): void => {
          fsTx.delete(this.db.collection(collection).doc(id));
        }
      };
      return fn(ctx);
    });
  }

  async findReservationByTokenHash(tokenHash: string): Promise<ReservationDoc | null> {
    const snap = await this.db
      .collection("reservations")
      .where("pickupTokenHash", "==", tokenHash)
      .limit(1)
      .get();
    if (snap.empty) return null;
    const doc = snap.docs[0];
    return this.fromFirestoreDoc<ReservationDoc>(doc.id, doc.data());
  }

  async findReservationByReferenceCode(
    referenceCode: string
  ): Promise<ReservationDoc | null> {
    const snap = await this.db
      .collection("reservations")
      .where("referenceCode", "==", referenceCode)
      .limit(1)
      .get();
    if (snap.empty) return null;
    const doc = snap.docs[0];
    return this.fromFirestoreDoc<ReservationDoc>(doc.id, doc.data());
  }

  async findProviderByOwnerUid(ownerUid: string): Promise<ProviderDoc | null> {
    const snap = await this.db
      .collection("providers")
      .where("ownerUid", "==", ownerUid)
      .limit(1)
      .get();
    if (snap.empty) return null;
    const doc = snap.docs[0];
    return this.fromFirestoreDoc<ProviderDoc>(doc.id, doc.data());
  }

  async setAuthCustomClaims(
    uid: string,
    claims: Record<string, unknown>
  ): Promise<void> {
    const user = await admin.auth().getUser(uid);
    const merged = { ...(user.customClaims || {}), ...claims };
    await admin.auth().setCustomUserClaims(uid, merged);
  }
}

/**
 * Deterministic ACID in-memory store for unit, integration, and concurrent
 * race-condition testing (T-01 through T-14).
 *
 * Uses optimistic concurrency control with version checking + automatic retry
 * exactly like Cloud Firestore transactions so concurrent Promise.all calls
 * truly race and serialize cleanly.
 */
export class InMemoryTransactionalStore implements DataStore {
  public collections: Record<CollectionName, Map<string, { version: number; data: unknown }>> = {
    providers: new Map(),
    foodListings: new Map(),
    listingDrafts: new Map(),
    reservations: new Map(),
    idempotency: new Map(),
    reports: new Map(),
    auditEvents: new Map(),
    impactEvents: new Map(),
    impactSummaries: new Map()
  };

  public customClaims = new Map<string, Record<string, unknown>>();
  private idCounter = 0;
  private currentTimeMs: number;

  constructor(initialNowMs = Date.UTC(2026, 10, 23, 8, 0, 0)) {
    this.currentTimeMs = initialNowMs;
  }

  now(): number {
    return this.currentTimeMs;
  }

  setNow(ms: number): void {
    this.currentTimeMs = ms;
  }

  advanceMinutes(minutes: number): void {
    this.currentTimeMs += minutes * 60_000;
  }

  generateId(prefix = "doc"): string {
    this.idCounter += 1;
    return `${prefix}_${this.idCounter}`;
  }

  getDoc<T>(collection: CollectionName, id: string): T | null {
    const entry = this.collections[collection].get(id);
    return entry ? (structuredClone(entry.data) as T) : null;
  }

  listDocs<T>(collection: CollectionName): T[] {
    return Array.from(this.collections[collection].values()).map(
      (e) => structuredClone(e.data) as T
    );
  }

  seedDoc<T extends { id: string }>(collection: CollectionName, doc: T): void {
    this.collections[collection].set(doc.id, {
      version: 1,
      data: structuredClone(doc)
    });
  }

  async runTransaction<R>(fn: (tx: TxContext) => Promise<R>): Promise<R> {
    const maxAttempts = 10;
    for (let attempt = 0; attempt < maxAttempts; attempt++) {
      const readVersions = new Map<string, number>();
      const stagedWrites: Array<
        | { op: "set"; collection: CollectionName; id: string; data: unknown }
        | { op: "update"; collection: CollectionName; id: string; partial: Record<string, unknown> }
        | { op: "delete"; collection: CollectionName; id: string }
      > = [];

      const ctx: TxContext = {
        get: async <T>(collection: CollectionName, id: string): Promise<T | null> => {
          // Simulate async yield so concurrent Promise.all callers interleave
          await Promise.resolve();
          const key = `${collection}/${id}`;
          const entry = this.collections[collection].get(id);
          if (!readVersions.has(key)) {
            readVersions.set(key, entry ? entry.version : 0);
          }
          return entry ? (structuredClone(entry.data) as T) : null;
        },
        set: <T extends object>(collection: CollectionName, id: string, data: T): void => {
          stagedWrites.push({ op: "set", collection, id, data: structuredClone(data) });
        },
        update: <T extends object>(
          collection: CollectionName,
          id: string,
          partial: Partial<T>
        ): void => {
          stagedWrites.push({
            op: "update",
            collection,
            id,
            partial: structuredClone(partial) as Record<string, unknown>
          });
        },
        delete: (collection: CollectionName, id: string): void => {
          stagedWrites.push({ op: "delete", collection, id });
        }
      };

      const result = await fn(ctx);

      // Optimistic conflict check (atomic synchronous section in JS event loop)
      let conflicted = false;
      for (const [key, expectedVersion] of readVersions.entries()) {
        const [col, id] = key.split("/") as [CollectionName, string];
        const currentEntry = this.collections[col].get(id);
        const actualVersion = currentEntry ? currentEntry.version : 0;
        if (actualVersion !== expectedVersion) {
          conflicted = true;
          break;
        }
      }

      if (conflicted) {
        continue; // Retry transaction just like Firestore
      }

      // Commit staged writes atomically
      for (const write of stagedWrites) {
        const map = this.collections[write.collection];
        const existing = map.get(write.id);
        const nextVersion = (existing ? existing.version : 0) + 1;

        if (write.op === "set") {
          map.set(write.id, { version: nextVersion, data: write.data });
        } else if (write.op === "update") {
          if (!existing) {
            throw new Error(`Cannot update missing doc ${write.collection}/${write.id}`);
          }
          map.set(write.id, {
            version: nextVersion,
            data: { ...(existing.data as Record<string, unknown>), ...write.partial }
          });
        } else if (write.op === "delete") {
          map.delete(write.id);
        }
      }

      return result;
    }

    throw new Error("Transaction aborted after max retries due to contention.");
  }

  async findReservationByTokenHash(tokenHash: string): Promise<ReservationDoc | null> {
    for (const entry of this.collections.reservations.values()) {
      const doc = entry.data as ReservationDoc;
      if (doc.pickupTokenHash === tokenHash) return structuredClone(doc);
    }
    return null;
  }

  async findReservationByReferenceCode(
    referenceCode: string
  ): Promise<ReservationDoc | null> {
    for (const entry of this.collections.reservations.values()) {
      const doc = entry.data as ReservationDoc;
      if (doc.referenceCode === referenceCode) return structuredClone(doc);
    }
    return null;
  }

  async findProviderByOwnerUid(ownerUid: string): Promise<ProviderDoc | null> {
    for (const entry of this.collections.providers.values()) {
      const doc = entry.data as ProviderDoc;
      if (doc.ownerUid === ownerUid) return structuredClone(doc);
    }
    return null;
  }

  async setAuthCustomClaims(
    uid: string,
    claims: Record<string, unknown>
  ): Promise<void> {
    const existing = this.customClaims.get(uid) || {};
    this.customClaims.set(uid, { ...existing, ...claims });
  }
}

export type AnyStoredDoc =
  | ProviderDoc
  | FoodListingDoc
  | ReservationDoc
  | IdempotencyDoc
  | ReportDoc
  | AuditEventDoc
  | ImpactEventDoc
  | ImpactSummaryDoc;
