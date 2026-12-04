# Google Play Billing setup — Daylight Plus

Daylight Plus is a monthly auto-renewing subscription sold through Google Play
Billing (`in_app_purchase`). Premium is unlocked **only** after the backend
verifies the purchase with the Google Play Developer API and writes
`entitlements/{uid}`; the app never trusts a client-side flag.

> Status: the client flow and the Cloud Functions are implemented and unit
> tested with fakes. **No Play Console access was available while building**:
> the product, service account, RTDN topic and test purchases described below
> have not been created or exercised. Until they are, the app shows
> subscriptions as unavailable and all free features keep working.

## How the purchase flow works

1. The app queries product `daylight_plus` and shows price, billing period and
   any free trial **exactly as returned by Google Play** (nothing is hard-coded).
2. Purchasing requires a Daylight account (the entitlement is bound to it). The
   app launches the Play purchase with `obfuscatedAccountId = sha256(uid)`.
3. On `purchased`/`restored` the app calls the callable function
   `verifyPlayPurchase({purchaseToken, productId})`.
4. The function calls `purchases.subscriptionsv2.get`, checks package, product
   and account id, rejects tokens already bound to another account, acknowledges
   the purchase, and writes `entitlements/{uid}` = `{productId, status,
   expiryDate, purchaseTokenHash, lastVerifiedAt}` (the raw token is never stored).
5. Only after a successful response does the app call `completePurchase`. If
   verification fails (offline, backend not configured) the purchase stays
   un-acknowledged, is re-delivered on next launch and verified again. Google
   refunds purchases that are never acknowledged within 3 days, so a user is
   never charged without receiving access.
6. The app listens to `entitlements/{uid}` and mirrors it to the local
   `subscription_cache` table; offline it uses the cached entitlement only until
   its `expiryDate`.
7. Renewals, grace periods, account holds, pauses, cancellations, expiries,
   revocations and refunds arrive as Real-time Developer Notifications and are
   re-verified by `playRtdn`.

Status mapping (`subscriptionState` → Daylight): ACTIVE → `active`,
IN_GRACE_PERIOD → `inGracePeriod`, ON_HOLD → `onHold`, PAUSED → `paused`,
CANCELED → `canceled` while the paid period lasts, else `expired`, PENDING →
`pending`, EXPIRED / PENDING_PURCHASE_CANCELED → `expired`; RTDN
`SUBSCRIPTION_REVOKED` or a voided purchase → `revoked`. Premium is granted only
for `active`, `inGracePeriod` and `canceled` with `expiryDate` in the future.

## 1. Play Console app

1. Create the app in [Play Console](https://play.google.com/console) with
   package **`app.daylight.daylight`**.
2. Upload a signed release **App Bundle** to the **Internal testing** track at
   least once (Play only returns products for an app that has a build with the
   `com.android.vending.BILLING` permission — already in the manifest — on a
   testing track). Use the upload key described in the README; Play App Signing
   re-signs installs.
3. Complete the payments profile (merchant account) so you can sell in South Africa.

## 2. Create the subscription

Play Console → *Monetize with Play → Products → Subscriptions → Create subscription*:

| Field | Value |
|---|---|
| Product ID | `daylight_plus` (immutable; must match `PLAY_SUBSCRIPTION_ID`) |
| Name | Daylight Plus |
| Benefits | Unlimited habits & custom routines · Advanced insights & history · Exportable reports · Accent colours · Streak guard reminder · Cloud backup & sync |

Add a **base plan**:

| Field | Value |
|---|---|
| Base plan ID | `monthly` (must match `PLAY_BASE_PLAN_ID`) |
| Type | Auto-renewing, billing period **1 month** |
| Price | **ZAR 29.99** for South Africa; let Play convert or set other countries explicitly |
| Grace period / account hold | Recommended: 7-day grace period, account hold enabled |
| Resubscribe | Allowed |

Activate the base plan. A free trial is optional: if you add an offer with a
free-trial phase (e.g. 7 days, eligibility "new customer acquisition"), the app
shows it automatically for eligible users; if you don't, no trial is shown.

## 3. Service account for the Play Developer API

The Cloud Functions authenticate with **Application Default Credentials** —
their runtime service account. No JSON key is created or stored.

1. Google Cloud Console (the Firebase project) → *APIs & Services → Library* →
   enable **Google Play Android Developer API**.
2. Identify the functions' runtime service account: by default
   `PROJECT_NUMBER-compute@developer.gserviceaccount.com` for 2nd-gen functions
   and `PROJECT_ID@appspot.gserviceaccount.com` for the 1st-gen auth triggers
   (only the 2nd-gen ones call the Play API). You may instead create a dedicated
   account and set it via `serviceAccount` in `setGlobalOptions`.
3. Play Console → *Users and permissions* → **Invite new users** → enter the
   service-account e-mail → App permissions → add Daylight with:
   - *View financial data, orders and cancellation survey responses*
   - *Manage orders and subscriptions*
4. Wait up to 24 hours for the permission to propagate (until then the function
   returns `failed-precondition` "Purchase verification is not configured").

## 4. Real-time Developer Notifications

1. Google Cloud Console → *Pub/Sub* → create topic **`play-rtdn`** (the name is
   fixed in `functions/src/index.ts`).
2. Topic → *Permissions* → grant **Pub/Sub Publisher** to
   `google-play-developer-notifications@system.gserviceaccount.com`.
3. Play Console → *Monetize with Play → Monetization setup* → Real-time developer
   notifications: topic `projects/<project-id>/topics/play-rtdn`, notification
   content *Subscriptions, voided purchases and all one-time products*.
4. Deploy functions (`firebase deploy --only functions`) — `playRtdn` subscribes
   to the topic — then press **Send test notification**; the function logs
   "RTDN test notification received".

## 5. Testing

1. Play Console → *Settings → License testing* → add the Google accounts of your
   testers (licence responses: `RESPOND_NORMALLY`). Test subscriptions renew
   quickly (a monthly plan renews every 5 minutes, up to 6 times).
2. Add the same accounts as testers on the **Internal testing** track and install
   the app from the opt-in link (side-loaded debug builds can query products only
   if their signature and version match a build uploaded to Play).
3. Build with Firebase configured (see [FIREBASE_SETUP.md](FIREBASE_SETUP.md)),
   sign in, open *Daylight Plus*, and verify:
   - [ ] Price, period (and trial, if configured) come from Play.
   - [ ] Test card "always approves" → state *verifying* → *success*, premium unlocks,
         `entitlements/{uid}` shows `active`.
   - [ ] "Slow test card, approves after a few minutes" → *pending*, premium stays
         locked until approval.
   - [ ] "Declines" → error message, nothing unlocked.
   - [ ] Cancel the flow → *cancelled*.
   - [ ] *Restore purchases* on a second device with the same accounts.
   - [ ] Cancel the subscription in Play → status `canceled`, premium until expiry, then `expired`.
   - [ ] Refund / revoke from Play Console *Order management* → `revoked`, premium removed.
   - [ ] Another Daylight account on the same Google account cannot claim the token
         (`already-exists`).
4. Manage subscription: the app links to
   `https://play.google.com/store/account/subscriptions?sku=daylight_plus&package=app.daylight.daylight`.

## Remaining external configuration

- Play Console app, merchant profile, `daylight_plus` subscription with base plan `monthly` (ZAR 29.99).
- Release signing key + Play App Signing; SHA fingerprints added to Firebase.
- Firebase project on Blaze with Auth, Firestore, deployed rules and functions.
- Google Play Android Developer API enabled; functions' service account invited in Play Console.
- Pub/Sub topic `play-rtdn` with the Play publisher permission; RTDN enabled in Play Console.
- License testers and an internal testing release.
