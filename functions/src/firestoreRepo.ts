import type { Firestore, Timestamp } from "firebase-admin/firestore";
import { FieldValue } from "firebase-admin/firestore";

import { EntitlementDoc, EntitlementStatus, shouldReplace } from "./play";
import { ClaimResult, EntitlementRepo } from "./service";

const ENTITLEMENTS = "entitlements";
const PURCHASE_TOKENS = "purchaseTokens";
const OBFUSCATED_ACCOUNTS = "obfuscatedAccounts";

function toDate(v: unknown): Date | null {
  if (v === null || v === undefined) return null;
  if (v instanceof Date) return v;
  const ts = v as Timestamp;
  return typeof ts.toDate === "function" ? ts.toDate() : null;
}

function fromSnapshot(data: FirebaseFirestore.DocumentData | undefined): EntitlementDoc | null {
  if (!data) return null;
  return {
    productId: String(data.productId ?? ""),
    status: data.status as EntitlementStatus,
    expiryDate: toDate(data.expiryDate),
    purchaseTokenHash: String(data.purchaseTokenHash ?? ""),
    lastVerifiedAt: toDate(data.lastVerifiedAt) ?? new Date(0),
    ...(data.testPurchase === true ? { testPurchase: true } : {}),
  };
}

/** Firestore implementation of [EntitlementRepo] (Admin SDK; bypasses rules). */
export class FirestoreEntitlementRepo implements EntitlementRepo {
  constructor(private readonly db: Firestore) {}

  async claimToken(tokenHash: string, uid: string, productId: string, linkedTokenHash: string | null): Promise<ClaimResult> {
    const ref = this.db.collection(PURCHASE_TOKENS).doc(tokenHash);
    return this.db.runTransaction(async (tx) => {
      const snap = await tx.get(ref);
      if (snap.exists) {
        const owner = snap.get("uid");
        if (owner !== uid) return "ownedByOther";
        tx.update(ref, { lastSeenAt: FieldValue.serverTimestamp() });
        return "alreadyOwned";
      }
      tx.create(ref, {
        uid,
        productId,
        linkedTokenHash,
        createdAt: FieldValue.serverTimestamp(),
        lastSeenAt: FieldValue.serverTimestamp(),
      });
      return "claimed";
    });
  }

  async tokenOwner(tokenHash: string): Promise<string | null> {
    const snap = await this.db.collection(PURCHASE_TOKENS).doc(tokenHash).get();
    const uid = snap.exists ? snap.get("uid") : null;
    return typeof uid === "string" ? uid : null;
  }

  async uidForObfuscatedAccount(accountIdHash: string): Promise<string | null> {
    const snap = await this.db.collection(OBFUSCATED_ACCOUNTS).doc(accountIdHash).get();
    const uid = snap.exists ? snap.get("uid") : null;
    return typeof uid === "string" ? uid : null;
  }

  async recordObfuscatedAccount(uid: string, accountIdHash: string): Promise<void> {
    await this.db.collection(OBFUSCATED_ACCOUNTS).doc(accountIdHash).set({ uid }, { merge: true });
  }

  async getEntitlement(uid: string): Promise<EntitlementDoc | null> {
    const snap = await this.db.collection(ENTITLEMENTS).doc(uid).get();
    return fromSnapshot(snap.data());
  }

  async putEntitlement(uid: string, doc: EntitlementDoc, now: Date): Promise<boolean> {
    const ref = this.db.collection(ENTITLEMENTS).doc(uid);
    return this.db.runTransaction(async (tx) => {
      const existing = fromSnapshot((await tx.get(ref)).data());
      if (!shouldReplace(existing, doc, now)) return false;
      tx.set(ref, {
        productId: doc.productId,
        status: doc.status,
        expiryDate: doc.expiryDate,
        purchaseTokenHash: doc.purchaseTokenHash,
        lastVerifiedAt: doc.lastVerifiedAt,
        testPurchase: doc.testPurchase === true,
      });
      return true;
    });
  }

  /** Deletes everything stored for [uid] (account deletion). */
  async deleteAccount(uid: string): Promise<void> {
    await this.db.recursiveDelete(this.db.collection("users").doc(uid));
    await this.db.collection(ENTITLEMENTS).doc(uid).delete();
    const tokens = await this.db.collection(PURCHASE_TOKENS).where("uid", "==", uid).get();
    const accounts = await this.db.collection(OBFUSCATED_ACCOUNTS).where("uid", "==", uid).get();
    const writer = this.db.bulkWriter();
    for (const d of [...tokens.docs, ...accounts.docs]) {
      void writer.delete(d.ref);
    }
    await writer.close();
  }

  /** Deletes the user's synced data only (subscription records are kept). */
  async deleteUserData(uid: string): Promise<void> {
    await this.db.recursiveDelete(this.db.collection("users").doc(uid));
  }
}
