import assert from "node:assert/strict";
import { describe, it } from "node:test";

import {
  EntitlementDoc,
  evaluateSubscription,
  isValidProductId,
  isValidPurchaseToken,
  mapSubscriptionState,
  parseRtdn,
  sha256Hex,
  shouldReplace,
} from "../src/play";

const now = new Date("2026-06-15T12:00:00Z");
const future = new Date("2026-07-15T12:00:00Z");
const past = new Date("2026-06-01T12:00:00Z");

describe("mapSubscriptionState", () => {
  it("maps every Play state", () => {
    assert.equal(mapSubscriptionState("SUBSCRIPTION_STATE_ACTIVE", future, now), "active");
    assert.equal(mapSubscriptionState("SUBSCRIPTION_STATE_IN_GRACE_PERIOD", future, now), "inGracePeriod");
    assert.equal(mapSubscriptionState("SUBSCRIPTION_STATE_ON_HOLD", past, now), "onHold");
    assert.equal(mapSubscriptionState("SUBSCRIPTION_STATE_PAUSED", past, now), "paused");
    assert.equal(mapSubscriptionState("SUBSCRIPTION_STATE_CANCELED", future, now), "canceled");
    assert.equal(mapSubscriptionState("SUBSCRIPTION_STATE_CANCELED", past, now), "expired");
    assert.equal(mapSubscriptionState("SUBSCRIPTION_STATE_EXPIRED", past, now), "expired");
    assert.equal(mapSubscriptionState("SUBSCRIPTION_STATE_PENDING", null, now), "pending");
    assert.equal(mapSubscriptionState("SUBSCRIPTION_STATE_PENDING_PURCHASE_CANCELED", null, now), "expired");
    assert.equal(mapSubscriptionState(undefined, future, now), "expired");
  });
});

describe("evaluateSubscription", () => {
  it("uses the product's latest line item and flags acknowledgement", () => {
    const e = evaluateSubscription(
      {
        subscriptionState: "SUBSCRIPTION_STATE_ACTIVE",
        acknowledgementState: "ACKNOWLEDGEMENT_STATE_PENDING",
        lineItems: [
          { productId: "daylight_plus", expiryTime: "2026-07-01T00:00:00Z" },
          { productId: "daylight_plus", expiryTime: future.toISOString() },
          { productId: "other", expiryTime: "2030-01-01T00:00:00Z" },
        ],
        externalAccountIdentifiers: { obfuscatedExternalAccountId: "abc" },
      },
      "daylight_plus",
      now,
    );
    assert.equal(e.status, "active");
    assert.equal(e.entitled, true);
    assert.equal(e.needsAcknowledgement, true);
    assert.deepEqual(e.expiryDate, future);
    assert.equal(e.obfuscatedAccountId, "abc");
  });

  it("pending, on hold, paused and expired are never entitled", () => {
    for (const state of [
      "SUBSCRIPTION_STATE_PENDING",
      "SUBSCRIPTION_STATE_ON_HOLD",
      "SUBSCRIPTION_STATE_PAUSED",
      "SUBSCRIPTION_STATE_EXPIRED",
    ]) {
      const e = evaluateSubscription(
        { subscriptionState: state, lineItems: [{ productId: "daylight_plus", expiryTime: future.toISOString() }] },
        "daylight_plus",
        now,
      );
      assert.equal(e.entitled, false, state);
      assert.equal(e.needsAcknowledgement, false, state);
    }
  });

  it("active with a past expiry is not entitled (clock based)", () => {
    const e = evaluateSubscription(
      { subscriptionState: "SUBSCRIPTION_STATE_ACTIVE", lineItems: [{ productId: "daylight_plus", expiryTime: past.toISOString() }] },
      "daylight_plus",
      now,
    );
    assert.equal(e.entitled, false);
  });
});

describe("shouldReplace", () => {
  const doc = (hash: string, status: EntitlementDoc["status"], expiry: Date | null): EntitlementDoc => ({
    productId: "daylight_plus",
    status,
    expiryDate: expiry,
    purchaseTokenHash: hash,
    lastVerifiedAt: now,
  });

  it("same token always replaces (revocation applies)", () => {
    assert.equal(shouldReplace(doc("a", "active", future), doc("a", "revoked", future), now), true);
  });
  it("an old expired token never downgrades a valid entitlement", () => {
    assert.equal(shouldReplace(doc("new", "active", future), doc("old", "expired", past), now), false);
  });
  it("a valid token replaces an invalid one", () => {
    assert.equal(shouldReplace(doc("old", "expired", past), doc("new", "active", future), now), true);
    assert.equal(shouldReplace(null, doc("new", "expired", past), now), true);
  });
});

describe("input validation & helpers", () => {
  it("validates tokens and product ids", () => {
    assert.equal(isValidPurchaseToken("opaque-token.AO-J1Oz_abc123"), true);
    assert.equal(isValidPurchaseToken("short"), false);
    assert.equal(isValidPurchaseToken("has spaces in it!!"), false);
    assert.equal(isValidPurchaseToken(42), false);
    assert.equal(isValidProductId("daylight_plus"), true);
    assert.equal(isValidProductId("Daylight Plus"), false);
  });
  it("sha256Hex matches the app's implementation", () => {
    assert.equal(sha256Hex("abc"), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
  });
  it("parses RTDN payloads", () => {
    const payload = Buffer.from(
      JSON.stringify({ packageName: "app.daylight.daylight", subscriptionNotification: { notificationType: 4, purchaseToken: "t" } }),
    ).toString("base64");
    assert.equal(parseRtdn(payload)?.subscriptionNotification?.notificationType, 4);
    assert.equal(parseRtdn("not base64 json"), null);
    assert.equal(parseRtdn(undefined), null);
  });
});
