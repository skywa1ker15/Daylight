# Daylight: launch guide (for you, the seller)

This guide takes Daylight from the GitHub repo to a live Google Play listing that earns from the **Daylight Plus** subscription. Facts about Google Play were checked on 10 December 2026.

## How Daylight makes money

Daylight is already built as a freemium Android app:

- **Free download** with 5 active habits, 2 custom routines, all 4 routine templates, 7-day insights, Daily Reset and local reminders.
- **Daylight Plus** (`daylight_plus`, base plan `monthly`) unlocks unlimited habits and routines, 30/90/365-day insights, CSV progress reports, all accent colours, the streak guard reminder and cloud backup and sync.
- Purchases are verified on your Firebase backend (Cloud Functions) before Plus unlocks. The app never trusts a client-side flag.

So the product is the app on Google Play, not the source code. Once it's live, every subscriber renews monthly without more work from you.

## What it costs to launch

| Item | Cost | Notes |
| --- | --- | --- |
| Google Play developer account | US$25 once | Personal account: Google checks a government ID and a credit card in your legal name. Prepaid cards aren't accepted. |
| Firebase Blaze plan | Pay as you go | Needed for Cloud Functions. A small app usually stays inside the free quota. Set a budget alert (for example US$5) on day one. |
| Google's service fee | 15% of each subscription | South Africa is an "other market": 15% on auto-renewing subscriptions. |

At R29.99 a month (VAT included), you keep roughly **R22 per subscriber per month** after VAT and Google's fee.

## Time line

| Step | Time |
| --- | --- |
| Accounts, Firebase, signing, first build | 1 evening |
| Store listing, policies, Data safety, content rating | 1 evening |
| **Closed test: at least 12 testers opted in for 14 days in a row** | 14 days minimum |
| Apply for production access, Google review | a few days |

The closed test is required for personal developer accounts created after 13 November 2023. Testers who leave before 14 days don't count. Start recruiting testers (friends, family, a WhatsApp group) before you upload.

## Before you start

- [ ] Decide the publisher name shown on Play (your name or a trading name). It goes in the privacy policy and terms.
- [ ] Decide whether to make the GitHub repo private. It's public now, so anyone can copy the app. That's your call; nothing in this kit changes it.
- [ ] Use a separate Google account or a clean test profile for screenshots, so no personal habits or notifications appear.
- [ ] Never put Meridian content, devices or accounts anywhere near this project.

## Step 1: Firebase project

Full detail is in `docs/FIREBASE_SETUP.md` in the repo. In short:

1. Create a new Firebase project (for example `daylight-prod`) on your personal Google account.
2. Upgrade it to **Blaze** and set a budget alert.
3. Create **Firestore** in `africa-south1` (Johannesburg) or `europe-west1`. The region can't be changed later.
4. Enable **Authentication**: Email/Password and Google.
5. Register the Android app with package **`app.daylight.daylight`**. Add the SHA-1 and SHA-256 of your upload key (Step 2) and, later, of the Play App Signing key from Play Console.
6. Note the values for the build: `FIREBASE_API_KEY`, `FIREBASE_APP_ID`, `FIREBASE_MESSAGING_SENDER_ID`, `FIREBASE_PROJECT_ID`, `FIREBASE_STORAGE_BUCKET`, `GOOGLE_SERVER_CLIENT_ID` (the OAuth **Web** client ID).
7. If you choose `africa-south1` for functions too, change `region` in `functions/src/index.ts` (it is `us-central1` now) and pass `FUNCTIONS_REGION` in the build so both match.
8. Deploy rules and functions: `firebase deploy --only firestore:rules,firestore:indexes,functions`.

## Step 2: Release signing key

On your PC (keep the file and passwords somewhere safe and backed up, never in the repo):

```
keytool -genkey -v -keystore %USERPROFILE%\daylight-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Create `android/key.properties` (already ignored by git):

```
storePassword=YOUR_STORE_PASSWORD
keyPassword=YOUR_KEY_PASSWORD
keyAlias=upload
storeFile=C:\\Users\\YOU\\daylight-upload.jks
```

Without this file the release build falls back to the debug key, which Play rejects.

## Step 3: Host the privacy policy, terms and account deletion page

Google Play needs a public **privacy policy URL** and, because Daylight lets people create accounts, a public **account deletion URL**.

1. Fill every `[To be completed by the publisher]` in `Privacy policy.md`, `Terms of use.md` and `Account deletion page.md` (publisher name, contact email, effective date, server region, minimum age, governing law). One contact email is still needed even without a support inbox: Google Play requires a privacy contact in the policy, a way to ask for account deletion without the app, and an email on the store listing. Use the same address for all three. The publisher name (Rushil Byroo) is already filled in on the kit pages. When you put the same details into `legal_content.dart`, also update the test in `test/features/settings/settings_screens_test.dart` that checks the placeholder is still there, or `flutter test` will fail.
2. Make the same edits in `lib/features/settings/legal_content.dart`, so the in-app text matches the hosted text. While you're there, change "Settings →" to "Profile →" in that file: those menus live on the Profile tab.
3. Host the three pages, for example as extra pages on your Cloudflare Pages portfolio site (`/daylight/privacy`, `/daylight/terms`, `/daylight/delete-account`).
4. Pass `PRIVACY_URL` and `TERMS_URL` into the build so the app links to them.

## Step 4: Build the release App Bundle

Create `config/daylight.json` (keep it out of git) with the Step 1 values plus the two URLs, then:

```
flutter pub get
flutter test
flutter build appbundle --release --dart-define-from-file=config/daylight.json
```

The bundle is at `build/app/outputs/bundle/release/app-release.aab`. A fresh install has **no data at all**: every user starts empty, and the onboarding offers templates. The build carries nothing of yours.

Check on a real phone before uploading: onboarding, add a habit, run a routine, Daily Reset, reminders, sign up, sign in with Google, delete account.

## Step 5: Play Console app

1. Create the developer account (US$25, identity check, verify an Android device with the Play Console app).
2. Set up the **payments profile** so you can sell in South Africa.
3. Create the app: name **Daylight: Habits & Routines**, type App, Free.
4. Turn on **Play App Signing**, then upload the `.aab` to **Internal testing**. Add the App Signing SHA-1/SHA-256 to Firebase (Step 1.5), or Google sign-in will fail on Play installs.
5. Complete **App content**:
   - Privacy policy URL (Step 3).
   - Ads: **No ads**.
   - App access: all features are available without login, but note that Plus needs an account. Give reviewers a test account email and password.
   - Content rating questionnaire: a productivity app with no violence, user-to-user interaction or gambling. Expect "Everyone" / 3+.
   - Target audience: **18 and over** is the simplest choice (no teen-specific obligations). Use the same minimum age in the privacy policy.
   - Data safety: copy the answers from `Data safety answers.md`.
   - Account deletion: the URL from Step 3.
   - Financial features, health, government, news: none apply.
6. **Store listing**: copy from `Store listing.md`, then upload the graphics from `Screenshots.md`.

## Step 6: Daylight Plus subscription

Follow `docs/PLAY_BILLING_SETUP.md` in the repo. The essentials:

1. *Monetise with Play → Subscriptions → Create*: Product ID `daylight_plus`, name Daylight Plus.
2. Base plan `monthly`, auto-renewing, 1 month, **R29.99** for South Africa. Set **US$2.99** for the US and let Play convert the rest, or adjust per country.
3. Add an offer with a **7-day free trial** for new customers. The app shows it automatically.
4. Grace period 7 days, account hold on.
5. Enable the **Google Play Android Developer API**, invite the functions' service account in Play Console with the order and subscription permissions, create Pub/Sub topic `play-rtdn`, and turn on Real-time developer notifications.
6. Add license testers and test every case in the billing doc's checklist (approve, slow approve, decline, cancel, restore, refund).

## Step 7: Closed test (14 days)

1. Create a **Closed testing** track, upload the same bundle, add at least **12 testers** (more is safer, in case some leave).
2. Share the opt-in link. Each tester joins and keeps the app installed for 14 days.
3. Use the two weeks to fix anything testers report, and to build up real history on your screenshot phone for the Insights and streak shots.
4. After 14 days, apply for production access from the Dashboard and answer Google's questions about the test.

## Step 8: Production

Only after you're happy with the closed test:

1. Promote the bundle to **Production**, start with a staged rollout (for example 20%).
2. Watch Crashlytics (if you enable it) and the Play Console vitals for the first days.
3. Reply to the first reviews.

## Release checklist

- [ ] Every publisher placeholder filled in, in the app and on the hosted pages
- [ ] Privacy, terms and account deletion URLs live and linked
- [ ] Release key backed up; App Signing fingerprints in Firebase
- [ ] Firestore rules and functions deployed; budget alert set
- [ ] Subscription active with trial; all billing tests passed
- [ ] Data safety, content rating, target audience, app access done
- [ ] Listing text, icon, feature graphic and 8 screenshots uploaded
- [ ] 12+ testers for 14 days, production access approved

## Later upgrades worth considering

- **Yearly plan** (for example R249.99). Most competitors sell yearly; the app currently reads one base plan, so this needs a small code change.
- **iOS version**. The app is Flutter, but billing and sign-in are Android-only today.
