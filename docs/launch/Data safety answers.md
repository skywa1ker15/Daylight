# Daylight: Play Console Data safety answers

Worked out from what the code does (10 December 2026). Re-check if you add features or SDKs.

## Overview questions

| Question | Answer |
| --- | --- |
| Does your app collect or share any of the required user data types? | **Yes** |
| Is all user data encrypted in transit? | **Yes** (Firebase uses HTTPS/TLS) |
| Do you provide a way for users to request that their data is deleted? | **Yes**: in-app (Profile → Account → Delete account; Profile → Data & privacy → Delete all data on this device) and the hosted account deletion page |

## Data collected

"Collected" means sent off the device. Data that never leaves the phone (guest mode, no Plus) doesn't count.

| Data type | Collected | Shared | Optional? | Purpose | When |
| --- | --- | --- | --- | --- | --- |
| Personal info → Email address | Yes | No | Optional | Account management | Only if the user creates an account or signs in with Google |
| Personal info → Name | Yes | No | Optional | Account management, App functionality | Google sign-in name and optional display name, synced with Plus |
| Personal info → User IDs | Yes | No | Optional | Account management, App functionality | Firebase account ID |
| Financial info → Purchase history | Yes | No | Optional | App functionality (verify Daylight Plus) | Subscription product, status and expiry; the purchase token is stored only as a hash |
| App activity → Other user-generated content | Yes | No | Optional | App functionality (backup and sync) | Habits, routines, tasks and reflections, only for signed-in Plus users |
| App activity → App interactions | Yes | No | Optional | Analytics | Only if the user turns analytics on (off by default) |
| App info and performance → Crash logs | Yes | No | Optional | App functionality (stability) | Only if crash reports are turned on (off by default) |
| App info and performance → Diagnostics | Yes | No | Optional | Analytics, App functionality | Same switch as above |
| Device or other IDs | Yes | No | Optional | Analytics | Firebase Analytics app-instance ID, only with analytics on |

**Shared: No** for all. Google (Firebase, Play Billing) acts as a service provider processing data for you, which Play doesn't count as sharing.

## Data not collected

Location, contacts, photos and videos, audio, files, calendar, messages, health and fitness data, web history, installed apps, payment card details (Google Play handles payment; the app never sees the card).

## Security practices

- Data encrypted in transit: Yes
- Users can request deletion: Yes
- Committed to Play Families Policy: No (target audience 18+)
- Independent security review: No (don't claim one)
