# Daylight — Architecture Contract

This document is the binding contract between all modules. Names, paths, signatures and
schemas here are authoritative. If you need something that is not here, add it **inside the
directory you own** and do not change another module's public API.

## 0. Toolchain facts (important)

- Flutter 3.50.1 / Dart 3.14. **Material is imported from `package:material_ui/material_ui.dart`**
  (`package:flutter/material.dart` is deprecated in this SDK and triggers deprecation lints).
  Cupertino: `package:flutter/cupertino.dart`. Widgets: `package:flutter/widgets.dart`.
- Riverpod 3 (`flutter_riverpod`), **no code generation** for providers. Use `Provider`,
  `StreamProvider`, `FutureProvider`, `NotifierProvider`, `AsyncNotifierProvider`,
  and `.family` variants. Mutating actions live in controller/notifier classes or are
  called on repositories obtained via `ref.read(...)`.
- go_router 18. Drift 2.35 + `drift_flutter` (code generation via
  `dart run build_runner build --delete-conflicting-outputs`). Generated files are committed.
- Flutter binary: `/opt/flutter/bin/flutter`; Android SDK `/opt/android-sdk`.
  Export `PATH=/opt/flutter/bin:$PATH ANDROID_HOME=/opt/android-sdk`.
- Icons: **only** built-in Material `Icons.*_rounded` variants (one consistent family).
  Never mix Cupertino icons, outlined/sharp variants or emoji as icons.
- Fonts: bundled `Inter` (400/500/600/700) and `InterDisplay` (600/700). No runtime font fetching.
- No `print`. Use `AppLogger` (`lib/core/services/app_logger.dart`) which never logs PII.

## 1. Directory layout

```
lib/
  main.dart                          bootstrap (owner: platform)
  app/
    app.dart                         DaylightApp (MaterialApp.router) (owner: design)
    router.dart                      GoRouter + routes (owner: design)
    theme/                           tokens, ThemeData, DaylightTheme extension (owner: design)
    configuration/                   AppConfig (dart-define driven) (owner: platform)
  core/
    database/                        Drift database, tables, DAOs (owner: data)
    domain/                          pure Dart engines: dates, schedules, streaks, progress, stats (owner: data)
    errors/                          AppException hierarchy, Result (owner: data)
    services/                        notifications, auth, billing, entitlement, sync gateway,
                                     analytics, crash, secure storage, export (owner: platform)
    sync/                            SyncEngine (local-first queue) (owner: data)
    utilities/                       formatting, haptics, ids (owner: data; haptics owner: design)
    widgets/                         design-system components (owner: design)
  features/<feature>/
    presentation/                    screens + feature widgets
    application/                     controllers / providers for the feature
  shared/
    models/                          immutable domain models (owner: data)
    repositories/                    repository implementations over Drift (owner: data)
    providers.dart                   global providers (owner: data; platform adds service providers
                                     in lib/core/services/service_providers.dart)
functions/                           Firebase Cloud Functions (TypeScript) (owner: platform)
firestore.rules, firestore.indexes.json, firebase.json (owner: platform)
test/                                unit/widget tests mirror lib/ paths
```

Features: `onboarding, authentication, dashboard, habits, routines, daily_reset, insights,
profile, notifications, subscriptions, settings`.

## 2. Dates & time (core/domain/dates.dart)

- A *local date* is the user's calendar day, represented by `LocalDate` (immutable value type,
  `year, month, day`, `==`/`hashCode`, `compareTo`, `addDays(int)`, `weekday` (1=Mon..7=Sun),
  `toIsoString()` → `yyyy-MM-dd`, `LocalDate.parse(String)`, `LocalDate.fromDateTime(DateTime local)`,
  `startOfWeek()` (Monday), `daysUntil(LocalDate other)`).
- Persisted as TEXT `yyyy-MM-dd`. Instants are persisted as INTEGER UTC milliseconds.
- `Clock` abstraction: `abstract class Clock { DateTime now(); }` with `SystemClock` and
  `FixedClock(DateTime)` for tests. `LocalDate today(Clock)` uses `clock.now().toLocal()`.
  Provider: `clockProvider` (in shared/providers.dart), overridable in tests.
- A completion stores the local date **at the moment the user completed it**; we never
  re-derive it from the UTC instant (travel across time zones keeps history stable).

## 3. Schedules (core/domain/schedule.dart)

```dart
enum ScheduleType { daily, weekdays, weekly }   // persisted as name
class HabitSchedule {
  final ScheduleType type;
  final Set<int> weekdays;     // 1..7, used when type == weekdays (also allowed for routines)
  final int weeklyTarget;      // 1..7, used when type == weekly ("N times per week, any day")
  bool isScheduledOn(LocalDate d);   // daily: true; weekdays: d.weekday in weekdays; weekly: true (flexible)
  int get weekdayMask;               // bit (weekday-1)
  static HabitSchedule fromMask(...)
}
```
Schedule changes are versioned in `habit_schedule_versions` (effectiveFrom local date). The
streak engine evaluates each day against the version in effect on that day.

## 4. Database schema (core/database) — Drift

File `core/database/app_database.dart` defines `AppDatabase` (`@DriftDatabase`), schemaVersion 1,
with a `MigrationStrategy` (onCreate + indexes; `beforeOpen` enables `PRAGMA foreign_keys = ON`).
Constructors: `AppDatabase()` (uses `driftDatabase(name: 'daylight')`) and
`AppDatabase.forTesting(QueryExecutor e)`. Tests use `NativeDatabase.memory()`.

Every *synced* table has: `id TEXT PK (uuid v4)`, `updatedAt INT (utc ms)`,
`deletedAt INT NULL` (tombstone), `dirty BOOL default true` (pending upload).
Deletes from the UI are soft deletes (set deletedAt, dirty) so they sync; queries exclude tombstones.

Tables (Dart class → SQL name):
- `UserProfiles` (`user_profiles`): id ('local' singleton row), remoteUid NULL, displayName NULL,
  email NULL, createdAt, preferredTheme TEXT ('system'|'light'|'dark'), timezone TEXT,
  onboardingCompleted BOOL, goals TEXT (json list), interests TEXT (json list),
  morningMinutes INT (minutes after midnight, default 420), eveningMinutes INT (default 1260),
  accentKey TEXT default 'amber', updatedAt, dirty.
- `Habits` (`habits`): id, userId, name, description NULL, icon TEXT (key, see §7),
  color INT (ARGB), scheduleType TEXT, weekdayMask INT, weeklyTarget INT,
  reminderMinutes INT NULL, sortOrder INT, createdAt, archivedAt NULL, updatedAt, deletedAt NULL, dirty.
- `HabitScheduleVersions` (`habit_schedule_versions`): id, habitId FK, effectiveFrom TEXT,
  scheduleType, weekdayMask, weeklyTarget, updatedAt, deletedAt, dirty. Index (habitId, effectiveFrom).
- `HabitCompletions` (`habit_completions`): id, habitId FK, userId, localDate TEXT,
  completedAt INT, updatedAt, deletedAt NULL, dirty. **UNIQUE(habitId, localDate)**
  (undo sets deletedAt; re-completing the same day revives the row). Index (localDate).
- `Routines` (`routines`): id, userId, name, description NULL, icon TEXT, color INT,
  templateKey TEXT NULL ('morning'|'evening'|'study'|'workout' when created from a template),
  timeOfDay TEXT ('morning'|'afternoon'|'evening'|'anytime'), scheduleType TEXT, weekdayMask INT,
  reminderMinutes INT NULL, sortOrder INT, createdAt, archivedAt NULL, updatedAt, deletedAt, dirty.
- `RoutineSteps` (`routine_steps`): id, routineId FK, title, description NULL, position INT,
  durationMinutes INT NULL, updatedAt, deletedAt, dirty. Index (routineId, position).
- `RoutineCompletions` (`routine_completions`): id, routineId FK, userId, localDate TEXT,
  startedAt INT, completedAt INT NULL, completedStepIds TEXT (json list of step ids),
  totalSteps INT, status TEXT ('inProgress'|'completed'|'exited'), updatedAt, deletedAt, dirty.
  Index (routineId, localDate).
- `DayTasks` (`day_tasks`): id, userId, title, localDate TEXT, completedAt INT NULL,
  sortOrder INT, createdAt, updatedAt, deletedAt, dirty. Index (localDate).
- `DailyResets` (`daily_resets`): id, userId, localDate TEXT UNIQUE, reflectionAnswers TEXT (json map
  {wentWell, improve, priorityTomorrow} — missing keys = skipped), habitsCompleted INT,
  habitsScheduled INT, routinesCompleted INT, routinesScheduled INT, tasksCompleted INT,
  tasksTotal INT, completionPercent INT (0..100 snapshot), completedAt INT, updatedAt, deletedAt, dirty.
- `SubscriptionCache` (`subscription_cache`): userId PK, productId, purchaseTokenReference
  (SHA-256 hex of the token — never the raw token), status TEXT, expiryDate INT NULL,
  lastVerifiedAt INT. Written **only** from server-verified entitlement snapshots.
- `Preferences` (`preferences`): key TEXT PK, value TEXT. Keys in §9.
- `SyncQueue` (`sync_queue`): id INT autoincrement, entityTable TEXT, entityId TEXT,
  createdAt INT, attempts INT default 0, lastError TEXT NULL. UNIQUE(entityTable, entityId).

`userId` is `'local'` while in guest mode; on account link all rows are re-keyed to the Firebase uid
by `AccountLinkService` (data owner exposes `AppDatabase.reassignUser(String from, String to)`).

## 5. Models & repositories (shared/)

Immutable models with `copyWith`: `UserProfile, Habit, HabitCompletion, Routine, RoutineStep,
RoutineRun (RoutineCompletion), DayTask, DailyReset, ReflectionAnswers, Entitlement`.
Each repository takes `AppDatabase` (+ `Clock`, + `SyncEngine` to enqueue changes) and exposes
**streams** for UI and **async methods** for mutations:

- `ProfileRepository`: `Stream<UserProfile> watch()`, `Future<UserProfile> get()`,
  `update(UserProfile)`, `completeOnboarding(...)`.
- `HabitRepository`: `watchActive()`, `watchArchived()`, `watchHabit(id)`, `create(HabitDraft)`,
  `update(Habit)`, `updateSchedule(habitId, HabitSchedule, {LocalDate effectiveFrom})`,
  `archive(id)`, `unarchive(id)`, `delete(id)`, `reorder(List<String> ids)`, `countActive()`,
  `watchCompletions({String? habitId, LocalDate? from, LocalDate? to})`,
  `complete(habitId, LocalDate)`, `uncomplete(habitId, LocalDate)`,
  `scheduleVersions(habitId)`.
- `RoutineRepository`: `watchAll()`, `watchRoutine(id)`, `watchSteps(routineId)`,
  `create(RoutineDraft)`, `createFromTemplate(RoutineTemplate)`, `update(Routine)`, `delete(id)`,
  `addStep`, `updateStep`, `removeStep`, `reorderSteps(routineId, List<String> stepIds)`,
  `countCustom()`, `startRun(routineId, LocalDate)` (resumes an inProgress run for the same day),
  `toggleStep(runId, stepId, bool done)`, `completeRun(runId)`, `exitRun(runId)`,
  `watchRuns({String? routineId, LocalDate? from, LocalDate? to})`.
- `TaskRepository`: `watchForDate(LocalDate)`, `add(title, LocalDate)`, `toggle(id)`, `rename`,
  `delete(id)`, `moveToDate(id, LocalDate)`.
- `DailyResetRepository`: `watchForDate`, `watchHistory()`, `save(DailyReset)`.
- `PreferencesRepository`: typed getters/setters + `watch(key)`.
- Templates: `core/domain/routine_templates.dart` → `List<RoutineTemplate> kRoutineTemplates`
  (morning, evening, study, workout — exact steps from the product spec).

## 6. Domain engines (core/domain) — pure Dart, 100% unit tested

- `StreakCalculator`: `HabitStreak compute({required List<ScheduleVersion> versions,
  required LocalDate createdOn, required Set<LocalDate> completions, required LocalDate today})`
  → `current, longest, unit (days|weeks)`. Rules: non-scheduled days are rest days (skip);
  a missed scheduled day before today breaks the streak; today pending does not break;
  days before creation are ignored; weekly-target habits count consecutive **weeks** meeting the
  target (current week counts only once met, never breaks while in progress);
  completions on non-scheduled days do not extend a daily/weekdays streak (no misleading streaks).
- `CompletionRates`: `weekly`/`monthly` rate = completed scheduled occurrences / scheduled
  occurrences in the window (today counted only if completed); `null` when no occurrences.
- `DailyProgress`: `compute(habitsDueToday, completedHabitIdsToday, tasks, routinesDueToday,
  completedRoutineIdsToday)` → `total, completed, fraction, remaining`. Weekly-target habits are
  due today while the week's target is unmet or if completed today.
- `PerfectDayStreak`: consecutive days on which every scheduled habit was completed
  (days with nothing scheduled are skipped; today pending doesn't break).
- `InsightsCalculator`: weekly activity (7 bars), monthly completion (30/90/365 points),
  per-habit consistency, best habits, weekday consistency, routine completion rates.
  Returns empty/insufficient states instead of fabricating numbers.

## 7. Design system (app/theme, core/widgets) — owner: design

- `DaylightTheme` `ThemeExtension`: background, glassFill, glassBorder, glassHighlight, shadow,
  textPrimary, textSecondary, textTertiary, accent, accentSoft, accentGradient (2 stops, subtle),
  success, danger, warning, divider, blurSigma. `context.dl` extension getter returns it.
- `AppTheme.light(accent)` / `AppTheme.dark(accent)`; `AccentPalette` with keys
  `amber` (default, free), `sunset`, `rose`, `ocean`, `sage`, `violet` (premium).
- Spacing scale `Space.xs=4, sm=8, md=12, lg=16, xl=20, xxl=24, xxxl=32`; radii `Radii.sm=12,
  md=16, lg=22, xl=28`. Text styles via `AppText` (display, title, headline, body, caption, label, numeric).
- Components (all in `lib/core/widgets/`, exported by `lib/core/widgets/widgets.dart`):
  `AmbientBackground`, `GlassCard` (blur: bool), `GlassSheet` + `showGlassSheet`,
  `GlassNavBar`, `DaylightButton` (primary/secondary/ghost/destructive, loading state),
  `DaylightIconButton`, `PressableScale`, `ProgressRing` (animated), `AnimatedCheck`,
  `StreakBadge` (animated flame/count), `SectionHeader`, `EmptyState`, `DaylightTextField`,
  `SegmentedPills<T>`, `DaylightSwitchTile`, `DaylightListTile`, `ConfirmDialog` + `confirm()`,
  `AppSnack.show(context, msg)`, `PremiumBadge`, `ColorDot`, `IconChoice`.
- `HabitIcons`: `Map<String, IconData> kHabitIcons` (string key → `Icons.*_rounded`), and
  `kHabitColors` (8 ARGB presets). Persist the **key**, never code points.
- `Haptics.light()/medium()/success()` wrapper respecting reduced motion.
- `Motion`: durations/curves; `Motion.of(context)` returns zero durations when
  `MediaQuery.disableAnimationsOf(context)` is true.

## 8. Routes (app/router.dart) — owner: design; screens owned by features

| Path | Screen class (file) |
|---|---|
| `/onboarding` | `OnboardingScreen` (features/onboarding/presentation/onboarding_screen.dart) |
| `/today` | `TodayScreen` (features/dashboard/presentation/today_screen.dart) |
| `/habits` | `HabitsScreen` (features/habits/presentation/habits_screen.dart) |
| `/habits/new` , `/habits/:id/edit` | `HabitEditorScreen({String? habitId})` (habit_editor_screen.dart) |
| `/habits/:id` | `HabitDetailScreen({required String habitId})` (habit_detail_screen.dart) |
| `/routines` | `RoutinesScreen` (features/routines/presentation/routines_screen.dart) |
| `/routines/new`, `/routines/:id/edit` | `RoutineEditorScreen({String? routineId})` |
| `/routines/:id` | `RoutineDetailScreen({required String routineId})` |
| `/routines/:id/run` | `RoutineRunScreen({required String routineId})` (full-screen) |
| `/insights` | `InsightsScreen` (features/insights/presentation/insights_screen.dart) |
| `/profile` | `ProfileScreen` (features/profile/presentation/profile_screen.dart) |
| `/daily-reset` | `DailyResetScreen` (features/daily_reset/presentation/daily_reset_screen.dart) |
| `/daily-reset/history` | `ReflectionHistoryScreen` |
| `/daily-reset/:date` | `ReflectionDetailScreen({required String date})` |
| `/premium` | `PremiumScreen` (features/subscriptions/presentation/premium_screen.dart) |
| `/auth` | `AuthScreen` (features/authentication/presentation/auth_screen.dart) |
| `/settings/appearance` | `AppearanceSettingsScreen` (features/settings/presentation/) |
| `/settings/notifications` | `NotificationSettingsScreen` (features/notifications/presentation/) |
| `/settings/account` | `AccountScreen` (features/settings/presentation/account_screen.dart) |
| `/settings/data` | `DataPrivacyScreen` (export + delete data) |
| `/legal/privacy`, `/legal/terms` | `LegalScreen({required LegalDoc doc})` |
| `/about` | `AboutScreen` |

Shell: `StatefulShellRoute.indexedStack` with 5 branches (today, habits, routines, insights,
profile) rendered under `AppShell` with the floating `GlassNavBar`. Detail routes push above the
shell using the root navigator. Redirect: until `onboardingCompleted`, everything → `/onboarding`.
Route path constants live in `class Routes` in router.dart.

## 9. Preferences keys (PreferencesRepository)

`theme_mode` (system|light|dark), `accent_key`, `notifications_enabled` (bool),
`morning_reminder_enabled`, `evening_reminder_enabled`, `habit_reminders_enabled`,
`routine_reminders_enabled`, `streak_guard_enabled` (premium), `analytics_consent` (bool, default false),
`crash_reports_consent` (bool, default false), `last_sync_at`, `onboarding_step`.

## 10. Services (core/services) — owner: platform

All have abstract interfaces + real implementation + test fake, and providers in
`core/services/service_providers.dart`:

- `AppConfig` (app/configuration/app_config.dart): reads `--dart-define`s
  `FIREBASE_API_KEY, FIREBASE_APP_ID, FIREBASE_MESSAGING_SENDER_ID, FIREBASE_PROJECT_ID,
  FIREBASE_STORAGE_BUCKET, GOOGLE_SERVER_CLIENT_ID, PLAY_SUBSCRIPTION_ID (default 'daylight_plus'),
  PLAY_BASE_PLAN_ID (default 'monthly'), PRIVACY_URL, TERMS_URL`. `isFirebaseConfigured`.
- `FirebaseBootstrap.initialize()` → `CloudStatus { configured, unavailable(reason) }`. The app
  must run fully without Firebase.
- `AuthService`: `Stream<AuthUser?> authState`, `signInWithEmail`, `registerWithEmail`,
  `sendPasswordReset`, `signInWithGoogle`, `signOut`, `deleteAccount` (re-auth aware),
  `isAvailable`. Errors mapped to `AuthException(code, userMessage)`.
- `RemoteSyncGateway` (Firestore): `push(table, id, Map<String,Object?> json)`,
  `pullSince(table, int updatedAfterMs) → List<Map>`, `deleteAllUserData()`. Paths
  `users/{uid}/{table}/{id}`.
- `BillingService` (in_app_purchase): `isAvailable()`, `loadProducts() → SubscriptionOffer?`
  (price string/currency/period/trial only if Play reports one), `buy(offer)`, `restore()`,
  `Stream<PurchaseFlowState>` (idle, pending, verifying, success, cancelled, error(msg)),
  completes/acknowledges purchases **only after** server verification responds.
- `EntitlementService`: `Stream<Entitlement>`; source of truth is Firestore
  `entitlements/{uid}` (written only by Cloud Functions), mirrored to `subscription_cache`
  for offline use. `Entitlement.isPremium` true only for status active/inGracePeriod/canceled with
  expiry in the future. Guest users are always free. Exposes `premiumProvider` (`Provider<bool>`).
- `NotificationService` (flutter_local_notifications + timezone + flutter_timezone):
  `initialize()`, `requestPermission()`, `permissionStatus()`, `rescheduleAll()` (reads prefs,
  habits, routines; cancels everything it owns then schedules; deterministic ids),
  `cancelAll()`. Inexact `zonedSchedule` with `matchDateTimeComponents`.
- `AnalyticsService` / `CrashReporter`: no-ops unless Firebase configured **and** consent granted.
- `SecureStore` (flutter_secure_storage) for tokens/opaque refs.
- `ExportService`: `exportAllDataJson()` (free, privacy), `exportProgressReportCsv()` (premium),
  shares via share_plus.
- `AccountLinkService`: on first sign-in from guest, `reassignUser('local', uid)`, mark all rows
  dirty, then sync (premium only — cloud backup/sync is a Daylight Plus feature).

## 11. Sync (core/sync) — owner: data

`SyncEngine(db, gateway, clock)`: `enqueue(table, id)` (called by repositories on every
mutation), `syncNow()` = push queue (per item JSON, retries with backoff, keeps failures
queued) then pull since `last_sync_at` and merge with **last-writer-wins on updatedAt**:
remote row applied only if `remote.updatedAt > local.updatedAt`; a local dirty row newer than
remote is never overwritten. Tombstones propagate. Engine is inert when gateway is null
(guest / not configured / not premium). Status stream: `SyncStatus { idle, syncing, offline,
error(msg), disabled(reason) }`.

## 12. Free vs Daylight Plus

| Capability | Free | Plus |
|---|---|---|
| Active habits | 5 | Unlimited |
| Custom routines (templateKey == null) | 2 | Unlimited |
| Template routines | ✓ | ✓ |
| Insights | Last 7 days basics | 30/90/365-day history, comparisons, trends |
| Progress report export (CSV) | – | ✓ |
| Full personal data export (JSON) | ✓ | ✓ |
| Accent colours | amber | all |
| Streak guard reminder | – | ✓ |
| Cloud backup & sync | – | ✓ (requires account) |

Limits are enforced in repositories/controllers via `LimitPolicy` (core/domain/limit_policy.dart),
never only in UI. Expiry never deletes data: over-limit items stay visible and editable, but new
creation is blocked until under the limit or premium.
