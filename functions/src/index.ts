/**
 * Daylight Cloud Functions.
 *
 * - verifyPlayPurchase (callable): verifies a Google Play subscription token
 *   with the Play Developer API and records `entitlements/{uid}`.
 * - playRtdn (Pub/Sub): Real-time Developer Notifications → re-verify.
 * - deleteMyData (callable): deletes the caller's synced cloud data.
 * - onUserCreated / onUserDeleted (Auth): account bookkeeping and cleanup.
 *
 * Credentials: the Play Developer API is called with Application Default
 * Credentials (the functions' runtime service account, granted access in
 * Play Console). No key file is ever stored in the repository or the app.
 */
import { androidpublisher, auth as googleAuth } from "@googleapis/androidpublisher";
import { initializeApp } from "firebase-admin/app";
import { getFirestore } from "firebase-admin/firestore";
import { setGlobalOptions } from "firebase-functions/v2";
import { defineString } from "firebase-functions/params";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { onMessagePublished } from "firebase-functions/v2/pubsub";
import * as logger from "firebase-functions/logger";
import * as functionsV1 from "firebase-functions/v1";

import { FirestoreEntitlementRepo } from "./firestoreRepo";
import { isValidProductId, isValidPurchaseToken, parseRtdn, RTDN, sha256Hex } from "./play";
import { PlayApi, SubscriptionService, VerificationError } from "./service";

initializeApp();
setGlobalOptions({ region: "us-central1", maxInstances: 10 });

/** Android application id registered in Play Console. */
const PLAY_PACKAGE_NAME = defineString("PLAY_PACKAGE_NAME", { default: "app.daylight.daylight" });
/** Subscription product id(s), comma separated. */
const PLAY_SUBSCRIPTION_IDS = defineString("PLAY_SUBSCRIPTION_IDS", { default: "daylight_plus" });
/** Pub/Sub topic configured for RTDN in Play Console (Monetization setup). */
const RTDN_TOPIC = "play-rtdn";

let cachedPlay: PlayApi | null = null;
function playApi(): PlayApi {
  if (cachedPlay) return cachedPlay;
  const client = androidpublisher({
    version: "v3",
    auth: new googleAuth.GoogleAuth({ scopes: ["https://www.googleapis.com/auth/androidpublisher"] }),
  });
  cachedPlay = {
    async getSubscription(packageName, token) {
      const res = await client.purchases.subscriptionsv2.get({ packageName, token });
      return res.data;
    },
    async acknowledge(packageName, subscriptionId, token) {
      await client.purchases.subscriptions.acknowledge({ packageName, subscriptionId, token, requestBody: {} });
    },
  };
  return cachedPlay;
}

function repo(): FirestoreEntitlementRepo {
  return new FirestoreEntitlementRepo(getFirestore());
}

function service(): SubscriptionService {
  return new SubscriptionService({
    play: playApi(),
    repo: repo(),
    packageName: PLAY_PACKAGE_NAME.value(),
    allowedProductIds: new Set(
      PLAY_SUBSCRIPTION_IDS.value()
        .split(",")
        .map((s) => s.trim())
        .filter(Boolean),
    ),
    now: () => new Date(),
    // Never log tokens or uids in clear text.
    log: (message, data) => logger.warn(message, data ?? {}),
  });
}

export const verifyPlayPurchase = onCall({ timeoutSeconds: 30 }, async (request) => {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError("unauthenticated", "Sign in to activate Daylight Plus.");
  const data = (request.data ?? {}) as { purchaseToken?: unknown; productId?: unknown };
  if (!isValidPurchaseToken(data.purchaseToken) || !isValidProductId(data.productId)) {
    throw new HttpsError("invalid-argument", "A valid purchaseToken and productId are required.");
  }
  try {
    const result = await service().verifyForUser(uid, data.purchaseToken, data.productId);
    logger.info("Purchase verified", { user: sha256Hex(uid).slice(0, 12), status: result.status, entitled: result.entitled });
    return result;
  } catch (e) {
    if (e instanceof VerificationError) throw new HttpsError(e.code, e.message);
    logger.error("verifyPlayPurchase failed", { error: e instanceof Error ? e.message : String(e) });
    throw new HttpsError("internal", "Verification failed. Please try again.");
  }
});

export const playRtdn = onMessagePublished({ topic: RTDN_TOPIC, retry: true }, async (event) => {
  const message = parseRtdn(event.data.message.data);
  if (!message) {
    logger.warn("Ignoring malformed RTDN message");
    return;
  }
  if (message.testNotification) {
    logger.info("RTDN test notification received");
    return;
  }
  if (message.packageName && message.packageName !== PLAY_PACKAGE_NAME.value()) {
    logger.warn("RTDN for another package ignored");
    return;
  }
  const sub = message.subscriptionNotification;
  const voided = message.voidedPurchaseNotification;
  const token = sub?.purchaseToken ?? voided?.purchaseToken;
  if (!token || !isValidPurchaseToken(token)) return;
  const productId = sub?.subscriptionId ?? PLAY_SUBSCRIPTION_IDS.value().split(",")[0].trim();
  const revoked = voided !== undefined || sub?.notificationType === RTDN.SUBSCRIPTION_REVOKED;
  try {
    const outcome = await service().handleNotification(token, productId, { revoked });
    logger.info("RTDN processed", { type: sub?.notificationType ?? "voided", outcome });
  } catch (e) {
    if (e instanceof VerificationError && (e.code === "not-found" || e.code === "invalid-argument")) {
      logger.warn("RTDN token not verifiable; not retrying", { code: e.code });
      return;
    }
    // Transient: throw so Pub/Sub retries the delivery.
    throw e;
  }
});

export const deleteMyData = onCall({ timeoutSeconds: 120 }, async (request) => {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError("unauthenticated", "Sign in to delete your cloud data.");
  await repo().deleteUserData(uid);
  return { deleted: true };
});

/** Lets RTDN bind purchases made before the app verified them. */
export const onUserCreated = functionsV1.auth.user().onCreate(async (user) => {
  await repo().recordObfuscatedAccount(user.uid, sha256Hex(user.uid));
});

/** Account deletion → remove all of the user's cloud data and records. */
export const onUserDeleted = functionsV1.auth.user().onDelete(async (user) => {
  await repo().deleteAccount(user.uid);
  logger.info("Deleted data for removed account", { user: sha256Hex(user.uid).slice(0, 12) });
});
