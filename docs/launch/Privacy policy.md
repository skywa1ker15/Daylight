# Daylight: privacy policy

> Hostable copy of the in-app text in `lib/features/settings/legal_content.dart`. Fill every [To be completed by the publisher] here and in that file with the same details before launch, so both match.

Daylight is designed to work entirely on your device. You don't need an account, we don't show ads, and we don't sell your data. Cloud features, analytics and crash reports are optional and only active when you choose them.

## Who we are

Daylight is a habit, routine and daily-planning app for Android. This policy explains what information the app handles, where it is stored and the choices you have.

Effective date: [To be completed by the publisher]

Questions or requests about your data: [To be completed by the publisher] — publisher name, postal address and a contact email address.

## Data stored on your device

Everything you create is stored in a local database (SQLite) inside the app's private storage on your phone. This works without an account and without an internet connection. It includes:

- Your profile: an optional display name, onboarding answers (goals and interests), preferred morning and evening times, theme, accent colour and time zone.
- Habits, their schedules and completion history.
- Routines, their steps and routine runs.
- Daily tasks and Daily Reset reflections, including any text you write.
- App settings such as reminder and privacy choices.
- If you subscribe, a cached copy of your subscription status. Purchase tokens are kept only as a one-way SHA-256 reference, never in raw form.

## Accounts (optional)

You can use Daylight as a guest. If you create an account or sign in, authentication is handled by Firebase Authentication (Google). Depending on how you sign in, Firebase processes your email address and password, or your Google account identifier, email address and name. Passwords are handled by Firebase and are never stored by Daylight.

## Cloud backup and sync (Daylight Plus)

When you are signed in and have an active Daylight Plus subscription, the data listed under "Data stored on your device" is copied to Cloud Firestore (Google Firebase) so it can be backed up and synced between your devices. Each user's data is stored under their own account and access rules restrict it to that signed-in account. Data is sent over encrypted connections.

If you are not signed in, or do not have Daylight Plus, nothing you create is uploaded.

## Purchases

Daylight Plus is sold through Google Play Billing. Payment details are handled by Google; Daylight never sees your card or payment information. To activate your subscription, the purchase token from Google Play is sent to our server functions, which verify it with Google Play and record your subscription status (product, status and expiry date) against your account.

## Analytics and crash reports (off by default)

Daylight can send usage analytics (Firebase Analytics) and crash reports (Firebase Crashlytics) to help improve the app. Both are off until you switch them on in Settings → Data & privacy, and you can switch them off again at any time. They are only available in builds where Firebase is set up.

When enabled, these services may collect device information (such as model and OS version), app version, app interaction events and, for crashes, technical diagnostic data. Reports are designed to exclude your habit names, reflections and other content you write.

## Notifications

Reminders are scheduled locally on your device using Android notifications. They are not sent from a server, and you can turn them off in the app or in Android settings.

## What we don't do

- We don't show advertising and don't use advertising identifiers.
- We don't sell your personal data or share it with data brokers.
- We don't access your contacts, location, camera, microphone or photos.

## Third-party service providers

Optional cloud features rely on Google services: Firebase Authentication, Cloud Firestore, Cloud Functions, Firebase Analytics, Firebase Crashlytics and Google Play Billing. Their processing is governed by Google's own terms and privacy policies. Data stored with these services may be processed in countries other than your own. Server region: [To be completed by the publisher]

## Your choices and rights

- Export: Settings → Data & privacy → "Export all my data" creates a JSON file with everything Daylight stores about you on this device.
- Delete device data: "Delete all data on this device" permanently removes everything stored locally.
- Delete your account: Settings → Account → "Delete account" deletes your account and the cloud data stored for it.
- Withdraw consent: analytics and crash reporting can be turned off at any time.
- Depending on where you live, you may have additional rights to access, correct or delete your data. Contact us using the details above.

## Retention

Local data stays on your device until you delete it or uninstall the app. Cloud data is kept while your account exists and is deleted when you delete your account. Subscription records may be kept for as long as needed to meet legal and accounting obligations: [To be completed by the publisher]

## Children

Daylight is not directed at children. Minimum age: [To be completed by the publisher]

## Changes to this policy

If this policy changes, the updated version will be published in the app with a new effective date.
