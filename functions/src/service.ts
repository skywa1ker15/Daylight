/**
 * Subscription verification service. All I/O goes through the [PlayApi]
 * and [EntitlementRepo] interfaces so the logic is unit tested with fakes.
 */
import {
  EntitlementDoc,
  EntitlementStatus,
  PlaySubscription,
  evaluateSubscription,
  isEntitled,
  sha256Hex,
  shouldReplace,
} from "./play";

export interface PlayApi {
  /** purchases.subscriptionsv2.get */
  getSubscription(packageName: string, purchaseToken: string): Promise<PlaySubscription>;
  /** purchases.subscriptions.acknowledge */
  acknowledge(packageName: string, productId: string, purchaseToken: string): Promise<void>;
}

export type ClaimResult = "claimed" | "alreadyOwned" | "ownedByOther";

export interface EntitlementRepo {
  /**
   * Atomically binds `purchaseTokens/{tokenHash}` to [uid]. Fails with
   * `ownedByOther` when the token already belongs to another account.
   */
  claimToken(tokenHash: string, uid: string, productId: string, linkedTokenHash: string | null): Promise<ClaimResult>;
  tokenOwner(tokenHash: string): Promise<string | null>;
  /** uid whose `sha256(uid)` equals [accountIdHash] (from `obfuscatedAccounts`). */
  uidForObfuscatedAccount(accountIdHash: string): Promise<string | null>;
  recordObfuscatedAccount(uid: string, accountIdHash: string): Promise<void>;
  getEntitlement(uid: string): Promise<EntitlementDoc | null>;
  /** Writes when [shouldReplace] allows (implementations run it in a transaction). */
  putEntitlement(uid: string, doc: EntitlementDoc, now: Date): Promise<boolean>;
}

/** Error with a callable-function error code. */
export class VerificationError extends Error {
  constructor(
    readonly code: "invalid-argument" | "permission-denied" | "already-exists" | "not-found" | "unavailable" | "failed-precondition",
    message: string,
  ) {
    super(message);
  }
}

export interface VerifyResult {
  entitled: boolean;
  status: EntitlementStatus;
  /** Epoch ms, or null. */
  expiryDate: number | null;
}

export interface ServiceDeps {
  play: PlayApi;
  repo: EntitlementRepo;
  packageName: string;
  allowedProductIds: ReadonlySet<string>;
  now: () => Date;
  log?: (message: string, data?: Record<string, unknown>) => void;
}

/** Google API errors carry an HTTP status in `code` / `status` / `response.status`. */
function httpStatus(e: unknown): number | undefined {
  const err = e as { code?: unknown; status?: unknown; response?: { status?: unknown } };
  for (const v of [err?.response?.status, err?.status, err?.code]) {
    if (typeof v === "number") return v;
  }
  return undefined;
}

export class SubscriptionService {
  constructor(private readonly deps: ServiceDeps) {}

  private log(message: string, data?: Record<string, unknown>) {
    this.deps.log?.(message, data);
  }

  private async fetch(purchaseToken: string): Promise<PlaySubscription> {
    try {
      return await this.deps.play.getSubscription(this.deps.packageName, purchaseToken);
    } catch (e) {
      const status = httpStatus(e);
      if (status === 400 || status === 404 || status === 410) {
        throw new VerificationError("not-found", "Google Play does not recognise this purchase.");
      }
      if (status === 401 || status === 403) {
        // Service account lacks Play Console access: a configuration problem.
        this.log("Play Developer API permission error", { status });
        throw new VerificationError("failed-precondition", "Purchase verification is not configured.");
      }
      this.log("Play Developer API unavailable", { status });
      throw new VerificationError("unavailable", "Google Play could not be reached. Try again later.");
    }
  }

  /**
   * Verifies [purchaseToken] for the signed-in [uid] and records the
   * entitlement. Called by the `verifyPlayPurchase` callable.
   */
  async verifyForUser(uid: string, purchaseToken: string, productId: string): Promise<VerifyResult> {
    const { repo, allowedProductIds, now: clock } = this.deps;
    if (!allowedProductIds.has(productId)) {
      throw new VerificationError("invalid-argument", "Unknown product.");
    }
    const sub = await this.fetch(purchaseToken);
    const now = clock();
    const evaluated = evaluateSubscription(sub, productId, now);

    if (evaluated.expiryDate === null) {
      // The token is valid but not for this product of this app.
      throw new VerificationError("permission-denied", "This purchase is not a Daylight Plus subscription.");
    }

    // The app sends sha256(uid) as obfuscatedAccountId; a mismatch means the
    // token was bought by another Daylight account.
    const expectedAccountId = sha256Hex(uid);
    if (evaluated.obfuscatedAccountId !== null && evaluated.obfuscatedAccountId !== expectedAccountId) {
      throw new VerificationError("already-exists", "This purchase belongs to another account.");
    }

    const tokenHash = sha256Hex(purchaseToken);
    const linkedHash = evaluated.linkedPurchaseToken ? sha256Hex(evaluated.linkedPurchaseToken) : null;
    if (linkedHash) {
      // Upgrades / re-subscriptions link to the previous token: it must not
      // belong to someone else either.
      const previousOwner = await repo.tokenOwner(linkedHash);
      if (previousOwner !== null && previousOwner !== uid) {
        throw new VerificationError("already-exists", "This purchase belongs to another account.");
      }
    }
    const claim = await repo.claimToken(tokenHash, uid, productId, linkedHash);
    if (claim === "ownedByOther") {
      throw new VerificationError("already-exists", "This purchase belongs to another account.");
    }
    await repo.recordObfuscatedAccount(uid, expectedAccountId);

    if (evaluated.needsAcknowledgement) {
      try {
        await this.deps.play.acknowledge(this.deps.packageName, productId, purchaseToken);
      } catch (e) {
        // The client also acknowledges via completePurchase after this call
        // returns; RTDN re-verification retries too.
        this.log("Acknowledge failed", { status: httpStatus(e) });
      }
    }

    const doc: EntitlementDoc = {
      productId,
      status: evaluated.status,
      expiryDate: evaluated.expiryDate,
      purchaseTokenHash: tokenHash,
      lastVerifiedAt: now,
      ...(evaluated.isTestPurchase ? { testPurchase: true } : {}),
    };
    await repo.putEntitlement(uid, doc, now);
    const effective = (await repo.getEntitlement(uid)) ?? doc;
    return {
      entitled: isEntitled(effective.status, effective.expiryDate, now),
      status: effective.status,
      expiryDate: effective.expiryDate?.getTime() ?? null,
    };
  }

  /**
   * Re-verifies a token after a Real-time Developer Notification and updates
   * the owner's entitlement. Unknown tokens are bound through the
   * obfuscated account id when possible; otherwise they are ignored until
   * the app verifies them.
   */
  async handleNotification(
    purchaseToken: string,
    productId: string,
    options: { revoked?: boolean } = {},
  ): Promise<"updated" | "ignored" | "unknownOwner"> {
    const { repo, allowedProductIds, now: clock } = this.deps;
    if (!allowedProductIds.has(productId)) return "ignored";
    const tokenHash = sha256Hex(purchaseToken);
    let uid = await repo.tokenOwner(tokenHash);

    let sub: PlaySubscription;
    try {
      sub = await this.fetch(purchaseToken);
    } catch (e) {
      if (e instanceof VerificationError && e.code === "not-found" && uid !== null && options.revoked) {
        sub = {};
      } else {
        throw e;
      }
    }
    const now = clock();
    const evaluated = evaluateSubscription(sub, productId, now);

    if (uid === null && evaluated.obfuscatedAccountId) {
      uid = await repo.uidForObfuscatedAccount(evaluated.obfuscatedAccountId);
      if (uid !== null) {
        const linkedHash = evaluated.linkedPurchaseToken ? sha256Hex(evaluated.linkedPurchaseToken) : null;
        const claim = await repo.claimToken(tokenHash, uid, productId, linkedHash);
        if (claim === "ownedByOther") return "ignored";
      }
    }
    if (uid === null) {
      this.log("RTDN for a token without a known owner");
      return "unknownOwner";
    }

    if (evaluated.needsAcknowledgement && !options.revoked) {
      try {
        await this.deps.play.acknowledge(this.deps.packageName, productId, purchaseToken);
      } catch (e) {
        this.log("Acknowledge after RTDN failed", { status: httpStatus(e) });
      }
    }

    const doc: EntitlementDoc = {
      productId,
      status: options.revoked ? "revoked" : evaluated.status,
      expiryDate: evaluated.expiryDate,
      purchaseTokenHash: tokenHash,
      lastVerifiedAt: now,
      ...(evaluated.isTestPurchase ? { testPurchase: true } : {}),
    };
    await repo.putEntitlement(uid, doc, now);
    return "updated";
  }
}

export { shouldReplace };
