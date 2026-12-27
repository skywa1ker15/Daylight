# Daylight

A habits and routines app for Android that starts fresh every morning. Make today count.

## What it does

- Habits and routines with a daily reset
- Streaks, perfect days and an insights screen with charts
- Reminders, sent by the phone itself
- Works offline: everything is stored on the device first
- Optional account and sync between devices, through Firebase
- Optional subscription, through Google Play Billing

## Run it

You need Flutter 3.50 or newer and an Android device or emulator.

```bash
flutter pub get
flutter run
```

Run the tests with `flutter test`.

Sync, sign-in and billing stay off until you add your own keys. Follow [docs/FIREBASE_SETUP.md](docs/FIREBASE_SETUP.md) and [docs/PLAY_BILLING_SETUP.md](docs/PLAY_BILLING_SETUP.md).

After changing a database table, rebuild the generated code:

```bash
dart run build_runner build --delete-conflicting-outputs
```

## How it is built

| Folder | Contents |
|---|---|
| `lib/core` | Database, date and streak rules, sync, notifications, billing |
| `lib/features` | One folder per screen or flow |
| `lib/app` | Navigation and theme |
| `functions` | Firebase functions that check purchases |
| `test` | Tests |

Flutter, Riverpod, go_router and Drift (SQLite). [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) has the details.

## Security

Release signing reads `android/key.properties`, which must never be committed. Firestore rules limit people to their own data, and only the server can write subscriptions.
