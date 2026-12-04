import assert from "node:assert/strict";
import { beforeEach, describe, it } from "node:test";

import { EntitlementDoc, PlaySubscription, sha256Hex, shouldReplace } from "../src/play";
import { ClaimResult, EntitlementRepo, PlayApi, SubscriptionService, VerificationError } from "../src/service";

const PACKAGE = "app.daylight.daylight";
const PRODUCT = "daylight_plus";
const now = new Date("2026-06-15T12:00:00Z");
const future = new Date("2026-07-15T12:00:00Z").toISOString();
const TOKEN = "token-AAAAAAAAAAAAAAAA";

class FakePlay implements PlayApi {
  subs = new Map<string, PlaySubscription>();
  acknowledged: string[] = [];
  error: { status: number } | null = null;
  async getSubscription(packageName: string, token: string): Promise<PlaySubscription> {
    assert.equal(packageName, PACKAGE);
    if (this.error) throw { response: { status: this.error.status } };
    const s = this.subs.get(token);
    if (!s) throw { response: { status: 404 } };
    return s;
  }
  async acknowledge(packageName: string, productId: string, token: string): Promise<void> {
    assert.equal(productId, PRODUCT);
    this.acknowledged.push(token);
  }
}

class FakeRepo implements EntitlementRepo {
  tokens = new Map<string, string>();
  accounts = new Map<string, string>();
  entitlements = new Map<string, EntitlementDoc>();
  async claimToken(tokenHash: string, uid: string): Promise<ClaimResult> {
    const owner = this.tokens.get(tokenHash);
    if (owner && owner !== uid) return "ownedByOther";
    if (owner) return "alreadyOwned";
    this.tokens.set(tokenHash, uid);
    return "claimed";
  }
  async tokenOwner(tokenHash: string) {
    return this.tokens.get(tokenHash) ?? null;
  }
  async uidForObfuscatedAccount(hash: string) {
    return this.accounts.get(hash) ?? null;
  }
  async recordObfuscatedAccount(uid: string, hash: string) {
    this.accounts.set(hash, uid);
  }
  async getEntitlement(uid: string) {
    return this.entitlements.get(uid) ?? null;
  }
  async putEntitlement(uid: string, doc: EntitlementDoc, at: Date) {
    if (!shouldReplace(this.entitlements.get(uid) ?? null, doc, at)) return false;
    this.entitlements.set(uid, doc);
    return true;
  }
}

function sub(state: string, extra: Partial<PlaySubscription> = {}): PlaySubscription {
  return {
    subscriptionState: state,
    acknowledgementState: "ACKNOWLEDGEMENT_STATE_PENDING",
    lineItems: [{ productId: PRODUCT, expiryTime: future }],
    ...extra,
  };
}

describe("SubscriptionService.verifyForUser", () => {
  let play: FakePlay;
  let repo: FakeRepo;
  let service: SubscriptionService;

  beforeEach(() => {
    play = new FakePlay();
    repo = new FakeRepo();
    service = new SubscriptionService({
      play,
      repo,
      packageName: PACKAGE,
      allowedProductIds: new Set([PRODUCT]),
      now: () => now,
    });
  });

  it("active purchase → entitlement stored, token claimed, acknowledged", async () => {
    play.subs.set(TOKEN, sub("SUBSCRIPTION_STATE_ACTIVE", { externalAccountIdentifiers: { obfuscatedExternalAccountId: sha256Hex("u1") } }));
    const result = await service.verifyForUser("u1", TOKEN, PRODUCT);
    assert.equal(result.entitled, true);
    assert.equal(result.status, "active");
    assert.equal(result.expiryDate, Date.parse(future));
    const doc = repo.entitlements.get("u1")!;
    assert.equal(doc.purchaseTokenHash, sha256Hex(TOKEN));
    assert.notEqual(doc.purchaseTokenHash, TOKEN, "raw token must never be stored");
    assert.equal(repo.tokens.get(sha256Hex(TOKEN)), "u1");
    assert.deepEqual(play.acknowledged, [TOKEN]);
  });

  it("pending payment is recorded but not entitled and not acknowledged", async () => {
    play.subs.set(TOKEN, sub("SUBSCRIPTION_STATE_PENDING"));
    const result = await service.verifyForUser("u1", TOKEN, PRODUCT);
    assert.equal(result.entitled, false);
    assert.equal(result.status, "pending");
    assert.deepEqual(play.acknowledged, []);
  });

  it("token reuse by another account is rejected", async () => {
    play.subs.set(TOKEN, sub("SUBSCRIPTION_STATE_ACTIVE"));
    await service.verifyForUser("u1", TOKEN, PRODUCT);
    await assert.rejects(service.verifyForUser("u2", TOKEN, PRODUCT), (e: unknown) => {
      assert.ok(e instanceof VerificationError);
      assert.equal(e.code, "already-exists");
      return true;
    });
    assert.equal(repo.entitlements.has("u2"), false);
  });

  it("obfuscated account id of another user is rejected", async () => {
    play.subs.set(TOKEN, sub("SUBSCRIPTION_STATE_ACTIVE", { externalAccountIdentifiers: { obfuscatedExternalAccountId: sha256Hex("u9") } }));
    await assert.rejects(service.verifyForUser("u1", TOKEN, PRODUCT), /another account/);
  });

  it("linked (previous) token owned by someone else is rejected", async () => {
    repo.tokens.set(sha256Hex("old-token-BBBBBBBB"), "u2");
    play.subs.set(TOKEN, sub("SUBSCRIPTION_STATE_ACTIVE", { linkedPurchaseToken: "old-token-BBBBBBBB" }));
    await assert.rejects(service.verifyForUser("u1", TOKEN, PRODUCT), /another account/);
  });

  it("unknown product, wrong product line items and unknown tokens are rejected", async () => {
    await assert.rejects(service.verifyForUser("u1", TOKEN, "other_product"), /Unknown product/);
    play.subs.set(TOKEN, sub("SUBSCRIPTION_STATE_ACTIVE", { lineItems: [{ productId: "other", expiryTime: future }] }));
    await assert.rejects(service.verifyForUser("u1", TOKEN, PRODUCT), /not a Daylight Plus/);
    await assert.rejects(service.verifyForUser("u1", "missing-token-XXXX", PRODUCT), (e: unknown) => {
      assert.ok(e instanceof VerificationError);
      assert.equal(e.code, "not-found");
      return true;
    });
  });

  it("Play API permission problems surface as a configuration error", async () => {
    play.error = { status: 403 };
    await assert.rejects(service.verifyForUser("u1", TOKEN, PRODUCT), (e: unknown) => {
      assert.ok(e instanceof VerificationError);
      assert.equal(e.code, "failed-precondition");
      return true;
    });
  });

  it("verifying an old expired token keeps the newer valid entitlement", async () => {
    play.subs.set(TOKEN, sub("SUBSCRIPTION_STATE_ACTIVE"));
    await service.verifyForUser("u1", TOKEN, PRODUCT);
    play.subs.set("old-token-CCCCCCCC", sub("SUBSCRIPTION_STATE_EXPIRED", {
      lineItems: [{ productId: PRODUCT, expiryTime: "2026-01-01T00:00:00Z" }],
    }));
    const result = await service.verifyForUser("u1", "old-token-CCCCCCCC", PRODUCT);
    assert.equal(result.entitled, true);
    assert.equal(repo.entitlements.get("u1")!.purchaseTokenHash, sha256Hex(TOKEN));
  });
});

describe("SubscriptionService.handleNotification (RTDN)", () => {
  let play: FakePlay;
  let repo: FakeRepo;
  let service: SubscriptionService;

  beforeEach(() => {
    play = new FakePlay();
    repo = new FakeRepo();
    service = new SubscriptionService({ play, repo, packageName: PACKAGE, allowedProductIds: new Set([PRODUCT]), now: () => now });
  });

  it("renewal / state change updates the owner's entitlement", async () => {
    play.subs.set(TOKEN, sub("SUBSCRIPTION_STATE_ACTIVE"));
    await service.verifyForUser("u1", TOKEN, PRODUCT);
    play.subs.set(TOKEN, sub("SUBSCRIPTION_STATE_ON_HOLD", { acknowledgementState: "ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED" }));
    assert.equal(await service.handleNotification(TOKEN, PRODUCT), "updated");
    assert.equal(repo.entitlements.get("u1")!.status, "onHold");
  });

  it("revocation marks the entitlement revoked", async () => {
    play.subs.set(TOKEN, sub("SUBSCRIPTION_STATE_ACTIVE"));
    await service.verifyForUser("u1", TOKEN, PRODUCT);
    play.subs.set(TOKEN, sub("SUBSCRIPTION_STATE_EXPIRED"));
    await service.handleNotification(TOKEN, PRODUCT, { revoked: true });
    assert.equal(repo.entitlements.get("u1")!.status, "revoked");
  });

  it("unverified token is bound through the obfuscated account id", async () => {
    repo.accounts.set(sha256Hex("u7"), "u7");
    play.subs.set(TOKEN, sub("SUBSCRIPTION_STATE_ACTIVE", { externalAccountIdentifiers: { obfuscatedExternalAccountId: sha256Hex("u7") } }));
    assert.equal(await service.handleNotification(TOKEN, PRODUCT), "updated");
    assert.equal(repo.entitlements.get("u7")!.status, "active");
    assert.equal(repo.tokens.get(sha256Hex(TOKEN)), "u7");
  });

  it("token without a known owner is ignored", async () => {
    play.subs.set(TOKEN, sub("SUBSCRIPTION_STATE_ACTIVE"));
    assert.equal(await service.handleNotification(TOKEN, PRODUCT), "unknownOwner");
    assert.equal(repo.entitlements.size, 0);
  });
});
