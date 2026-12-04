/**
 * Pure Google Play subscription logic (no I/O): maps a
 * `purchases.subscriptionsv2` resource to Daylight's entitlement model.
 */
import { createHash } from "node:crypto";

/** Statuses stored in `entitlements/{uid}.status` (mirrors the app's EntitlementStatus). */
export type EntitlementStatus =
  | "active"
  | "inGracePeriod"
  | "onHold"
  | "paused"
  | "canceled"
  | "expired"
  | "revoked"
  | "pending";

/** Statuses that grant Daylight Plus while `expiryDate` is in the future. */
export const GRANTING_STATUSES: ReadonlySet<EntitlementStatus> = new Set(["active", "inGracePeriod", "canceled"]);

/** Subset of the Play `SubscriptionPurchaseV2` resource we rely on. */
export interface PlaySubscription {
  subscriptionState?: string | null;
  acknowledgementState?: string | null;
  linkedPurchaseToken?: string | null;
  lineItems?: Array<{ productId?: string | null; expiryTime?: string | null }> | null;
  externalAccountIdentifiers?: { obfuscatedExternalAccountId?: string | null } | null;
  testPurchase?: object | null;
}

export interface EvaluatedSubscription {
  status: EntitlementStatus;
  expiryDate: Date | null;
  entitled: boolean;
  needsAcknowledgement: boolean;
  linkedPurchaseToken: string | null;
  obfuscatedAccountId: string | null;
  isTestPurchase: boolean;
}

export function sha256Hex(value: string): string {
  return createHash("sha256").update(value, "utf8").digest("hex");
}

/** Latest expiry among the line items for [productId]. */
export function expiryFor(sub: PlaySubscription, productId: string): Date | null {
  let best: Date | null = null;
  for (const item of sub.lineItems ?? []) {
    if (item.productId !== productId || !item.expiryTime) continue;
    const d = new Date(item.expiryTime);
    if (Number.isNaN(d.getTime())) continue;
    if (best === null || d > best) best = d;
  }
  return best;
}

/** Maps Play's `subscriptionState` to a Daylight status. */
export function mapSubscriptionState(state: string | null | undefined, expiry: Date | null, now: Date): EntitlementStatus {
  switch (state) {
    case "SUBSCRIPTION_STATE_ACTIVE":
      return "active";
    case "SUBSCRIPTION_STATE_IN_GRACE_PERIOD":
      return "inGracePeriod";
    case "SUBSCRIPTION_STATE_ON_HOLD":
      return "onHold";
    case "SUBSCRIPTION_STATE_PAUSED":
      return "paused";
    case "SUBSCRIPTION_STATE_CANCELED":
      // Auto-renew off: access continues until the paid period ends.
      return expiry !== null && expiry > now ? "canceled" : "expired";
    case "SUBSCRIPTION_STATE_PENDING":
      return "pending";
    case "SUBSCRIPTION_STATE_EXPIRED":
    case "SUBSCRIPTION_STATE_PENDING_PURCHASE_CANCELED":
    default:
      return "expired";
  }
}

export function isEntitled(status: EntitlementStatus, expiry: Date | null, now: Date): boolean {
  return GRANTING_STATUSES.has(status) && expiry !== null && expiry > now;
}

export function evaluateSubscription(sub: PlaySubscription, productId: string, now: Date): EvaluatedSubscription {
  const expiryDate = expiryFor(sub, productId);
  const status = mapSubscriptionState(sub.subscriptionState, expiryDate, now);
  return {
    status,
    expiryDate,
    entitled: isEntitled(status, expiryDate, now),
    needsAcknowledgement:
      sub.acknowledgementState === "ACKNOWLEDGEMENT_STATE_PENDING" && (status === "active" || status === "inGracePeriod"),
    linkedPurchaseToken: sub.linkedPurchaseToken ?? null,
    obfuscatedAccountId: sub.externalAccountIdentifiers?.obfuscatedExternalAccountId ?? null,
    isTestPurchase: sub.testPurchase != null,
  };
}

/** Stored shape of `entitlements/{uid}` (dates as JS Dates → Firestore Timestamps). */
export interface EntitlementDoc {
  productId: string;
  status: EntitlementStatus;
  expiryDate: Date | null;
  purchaseTokenHash: string;
  lastVerifiedAt: Date;
  testPurchase?: boolean;
}

/**
 * Whether [incoming] should replace [existing]. A verification of an old /
 * different token must never downgrade an entitlement that is still valid
 * from another (newer) purchase. The same token always replaces (status
 * changes such as revocation must apply).
 */
export function shouldReplace(existing: EntitlementDoc | null, incoming: EntitlementDoc, now: Date): boolean {
  if (existing === null) return true;
  if (existing.purchaseTokenHash === incoming.purchaseTokenHash) return true;
  const incomingEntitled = isEntitled(incoming.status, incoming.expiryDate, now);
  const existingEntitled = isEntitled(existing.status, existing.expiryDate, now);
  if (incomingEntitled && !existingEntitled) return true;
  if (!incomingEntitled && existingEntitled) return false;
  const a = existing.expiryDate?.getTime() ?? 0;
  const b = incoming.expiryDate?.getTime() ?? 0;
  return b >= a;
}

/** Play RTDN `subscriptionNotification.notificationType` values we treat specially. */
export const RTDN = {
  SUBSCRIPTION_REVOKED: 12,
} as const;

export interface RtdnMessage {
  version?: string;
  packageName?: string;
  eventTimeMillis?: string;
  subscriptionNotification?: { version?: string; notificationType?: number; purchaseToken?: string; subscriptionId?: string };
  voidedPurchaseNotification?: { purchaseToken?: string; orderId?: string; productType?: number; refundType?: number };
  testNotification?: { version?: string };
}

/** Decodes a Pub/Sub RTDN payload (base64 JSON). Returns null when malformed. */
export function parseRtdn(base64Data: string | undefined | null): RtdnMessage | null {
  if (!base64Data) return null;
  try {
    const json = JSON.parse(Buffer.from(base64Data, "base64").toString("utf8")) as unknown;
    return typeof json === "object" && json !== null ? (json as RtdnMessage) : null;
  } catch {
    return null;
  }
}

const TOKEN_PATTERN = /^[A-Za-z0-9._\-:]{10,4096}$/;
const PRODUCT_PATTERN = /^[a-z0-9][a-z0-9._]{0,39}$/;

export function isValidPurchaseToken(token: unknown): token is string {
  return typeof token === "string" && TOKEN_PATTERN.test(token);
}

export function isValidProductId(id: unknown): id is string {
  return typeof id === "string" && PRODUCT_PATTERN.test(id);
}
