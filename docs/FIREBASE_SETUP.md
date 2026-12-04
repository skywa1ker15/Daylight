# Firebase setup

Daylight runs fully **without** Firebase: with no configuration it starts in
local-only (guest) mode, accounts are reported as unavailable, cloud sync is
off and subscriptions cannot be verified (so they are never unlocked). This
guide turns on accounts, cloud backup/sync and server-verified purchases.

> Status of this repository: the client integration, security rules and Cloud
> Functions are implemented and unit tested, but **no Firebase project was
> available while building**. Nothing below has been run against a live
> project; follow the verification checklist at the end before release.

## What Firebase is used for

| Feature | Product | Notes |
|---|---|---|
| Email/password and Google sign-in | Firebase Authentication | Guest mode works without it |
| Cloud backup & sync (Daylight Plus) | Cloud Firestore `users/{uid}/{table}/{id}` | Local-first; last-writer-wins on `updatedAt` |
| Subscription entitlement | Firestore `entitlements/{uid}` | Written only by Cloud Functions |
| Purchase verification, RTDN, data deletion | Cloud Functions (Node 22) | Calls the Google Play Developer API |
| Analytics / crash reports | Google Analytics for Firebase, Crashlytics | Off until the user opts in (Settings → Data & privacy) |

No `google-services.json` is used and the `com.google.gms.google-services`
Gradle plugin is **not** applied. The app initialises Firebase from
`--dart-define` values (`lib/app/configuration/app_config.dart`).

## 1. Create the project

1. Go to <https://console.firebase.google.com> → **Add project** (e.g. `daylight-prod`).
   Enable Google Analytics only if you intend to use it (it stays off in the
   app until the user consents).
2. Upgrade the project to the **Blaze** plan (Cloud Functions and outbound calls
   to the Play Developer API require it).
3. **Build → Firestore Database → Create database** in production mode. Choose a
   region close to your users (e.g. `europe-west1` or `africa-south1` for South
   Africa). The region cannot be changed later.
4. **Build → Authentication → Get started**, then under *Sign-in method* enable:
   - **Email/Password**
   - **Google** (set the public-facing name and support e-mail)

## 2. Register the Android app

1. Project settings → *Your apps* → **Add app → Android**.
2. Android package name: **`app.daylight.daylight`** (must match `applicationId`).
3. Add the **SHA-1 and SHA-256** fingerprints of every key that signs the app.
   Google sign-in fails with `DEVELOPER_ERROR`/`clientConfigurationError` without them:
   - Debug key: `keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android -keypass android`
   - Upload key: `keytool -list -v -keystore /path/to/upload-keystore.jks -alias <alias>`
   - **Play App Signing key** (production installs from Play are re-signed by
     Google): Play Console → *Test and release → App integrity → App signing* →
     copy SHA-1 and SHA-256.
4. You may download `google-services.json` for reference, but **do not add it to
   the app** — copy the values from it (or from Project settings → General):

| dart-define | Where to find it |
|---|---|
| `FIREBASE_API_KEY` | `client[0].api_key[0].current_key` (Web API key) |
| `FIREBASE_APP_ID` | `client[0].client_info.mobilesdk_app_id` (`1:…:android:…`) |
| `FIREBASE_MESSAGING_SENDER_ID` | `project_info.project_number` |
| `FIREBASE_PROJECT_ID` | `project_info.project_id` |
| `FIREBASE_STORAGE_BUCKET` | `project_info.storage_bucket` (optional) |
| `GOOGLE_SERVER_CLIENT_ID` | The **Web client** OAuth id: `oauth_client` entry with `client_type: 3`, or Google Cloud Console → APIs & Services → Credentials → *Web client (auto created by Google Service)* |
| `FUNCTIONS_REGION` | Optional, default `us-central1` (must match `functions/src/index.ts`) |
| `PRIVACY_URL`, `TERMS_URL` | Your hosted legal pages (optional) |

These identifiers are not secrets (they ship in every Firebase Android app);
access is protected by Authentication and the security rules. Never put a
service-account key in the app or the repository.

## 3. Build / run with the configuration

Create `config/daylight.prod.json` (keep it out of version control if you prefer):

```json
{
  "FIREBASE_API_KEY": "AIza...",
  "FIREBASE_APP_ID": "1:1234567890:android:abcdef",
  "FIREBASE_MESSAGING_SENDER_ID": "1234567890",
  "FIREBASE_PROJECT_ID": "daylight-prod",
  "FIREBASE_STORAGE_BUCKET": "daylight-prod.firebasestorage.app",
  "GOOGLE_SERVER_CLIENT_ID": "1234567890-xxxx.apps.googleusercontent.com",
  "PLAY_SUBSCRIPTION_ID": "daylight_plus",
  "PLAY_BASE_PLAN_ID": "monthly"
}
```

```bash
flutter run --dart-define-from-file=config/daylight.prod.json
flutter build appbundle --release --dart-define-from-file=config/daylight.prod.json
```

If any of the four required Firebase values is missing, the app logs which
keys are missing (debug builds only) and runs local-only.

## 4. Deploy security rules and Cloud Functions

Requires the Firebase CLI (`npm i -g firebase-tools`) and `firebase login`.

```bash
cp .firebaserc.example .firebaserc      # set your project id
firebase deploy --only firestore:rules,firestore:indexes

cd functions && npm ci && npm test && cd ..
firebase deploy --only functions
```

On first deploy the CLI asks for the parameter values (stored in
`functions/.env.<project>`; they are not secrets):

| Param | Default | Meaning |
|---|---|---|
| `PLAY_PACKAGE_NAME` | `app.daylight.daylight` | Application id in Play Console |
| `PLAY_SUBSCRIPTION_IDS` | `daylight_plus` | Comma-separated subscription product ids |

Deployed functions:

| Function | Trigger | Purpose |
|---|---|---|
| `verifyPlayPurchase` | Callable (auth required) | Verifies a purchase token with `purchases.subscriptionsv2.get`, acknowledges it, writes `entitlements/{uid}` and `purchaseTokens/{sha256(token)}` |
| `playRtdn` | Pub/Sub topic `play-rtdn` | Real-time Developer Notifications → re-verification (renewals, cancellations, holds, revocations, refunds) |
| `deleteMyData` | Callable (auth required) | Deletes the caller's `users/{uid}` subtree |
| `onUserCreated` | Auth user created (1st gen) | Records `obfuscatedAccounts/{sha256(uid)}` so RTDN can attribute purchases |
| `onUserDeleted` | Auth user deleted (1st gen) | Deletes `users/{uid}`, `entitlements/{uid}` and token records |

Play Developer API access for the functions is configured in
[PLAY_BILLING_SETUP.md](PLAY_BILLING_SETUP.md) (service account + Play Console permissions).

## 5. Data model and rules summary

- `users/{uid}/{table}/{id}` — one document per synced row (`user_profiles`,
  `habits`, `habit_schedule_versions`, `habit_completions`, `routines`,
  `routine_steps`, `routine_completions`, `day_tasks`, `daily_resets`). Each
  document carries `ownerUid` and a server timestamp; the rules require
  `ownerUid == request.auth.uid`, `id == documentId`, an integer `updatedAt`,
  `userId == uid` on user-owned tables, at most 40 fields and text limits.
- `entitlements/{uid}` — read by the owner only; **no client writes**.
- `purchaseTokens/*`, `obfuscatedAccounts/*` — no client access.
- Everything else is denied by default.
- Cloud sync is enabled in the app only when the user is signed in **and** has
  a server-verified Daylight Plus entitlement **and** Firebase is configured.

## 6. Optional hardening (recommended before launch)

- **App Check** with the Play Integrity provider, then enforce it for Firestore
  and Functions (requires adding the `firebase_app_check` package — not
  included yet).
- Budget alerts on the Google Cloud project.
- Restrict the Android API key (Google Cloud Console → Credentials) to the
  package name and signing SHA-1s.

## 7. Verification checklist (not yet performed)

- [ ] App starts with configuration; Settings shows accounts available.
- [ ] Email registration, sign-in, password reset e-mail, sign-out.
- [ ] Google sign-in on a device with the debug **and** Play-signed builds.
- [ ] Guest data appears under the account after sign-in (account linking).
- [ ] With Daylight Plus: data written on device A appears on device B.
- [ ] Offline edits sync after reconnecting; newer edits are not overwritten.
- [ ] Rules: another account cannot read `users/<uid>` (test with the emulator
      or the Rules Playground).
- [ ] Account deletion removes `users/{uid}` and `entitlements/{uid}`.
- [ ] Analytics/Crashlytics stay silent until consent is granted.
