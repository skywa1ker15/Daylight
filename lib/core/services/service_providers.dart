/// Providers for the platform services (ARCHITECTURE §10).
///
/// `main.dart` overrides [appConfigProvider] and [cloudStatusProvider] with
/// the values resolved at startup, and overrides `remoteSyncGatewayProvider`
/// (shared/providers.dart) with [cloudSyncGatewayProvider].
library;

import 'dart:async';

import 'package:drift/drift.dart' show OrderingTerm;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/configuration/app_config.dart';
import '../../shared/providers.dart';
import '../sync/remote_sync_gateway.dart';
import 'account_link_service.dart';
import 'app_logger.dart';
import 'analytics_service.dart';
import 'auth_service.dart';
import 'billing_service.dart';
import 'crash_reporter.dart';
import 'entitlement_providers.dart';
import 'export_service.dart';
import 'firebase_bootstrap.dart';
import 'firestore_sync_gateway.dart';
import 'notification_service.dart';
import 'secure_store.dart';

export '../../app/configuration/app_config.dart';
export 'account_link_service.dart';
export 'analytics_service.dart';
export 'app_logger.dart';
export 'auth_service.dart';
export 'billing_service.dart';
export 'crash_reporter.dart';
export 'entitlement_providers.dart';
export 'export_service.dart';
export 'firebase_bootstrap.dart';
export 'notification_service.dart';
export 'secure_store.dart';

// ------------------------------------------------------------ configuration

final appConfigProvider = Provider<AppConfig>((ref) => AppConfig.fromEnvironment());

/// Result of [FirebaseBootstrap.initialize]; overridden in `main.dart`.
/// Defaults to unavailable so tests and previews never touch Firebase.
final cloudStatusProvider =
    Provider<CloudStatus>((ref) => const CloudStatus.unavailable(DefaultFirebaseBootstrap.notConfiguredReason));

// ------------------------------------------------------------------- auth

final authServiceProvider = Provider<AuthService>((ref) {
  final status = ref.watch(cloudStatusProvider);
  if (!status.isConfigured) return UnavailableAuthService();
  return FirebaseAuthService(googleServerClientId: ref.watch(appConfigProvider).googleServerClientId);
});

/// Signed-in account, or null for guests.
final authStateProvider = StreamProvider<AuthUser?>((ref) => ref.watch(authServiceProvider).authState);

/// Synchronous view of [authStateProvider].
final currentUserProvider = Provider<AuthUser?>((ref) => ref.watch(authStateProvider).value);

// ------------------------------------------------------------------- sync

/// Firestore gateway when signed in **and** Daylight Plus **and** Firebase
/// configured; otherwise null (sync engine stays inert).
final cloudSyncGatewayProvider = Provider<RemoteSyncGateway?>((ref) {
  if (!ref.watch(cloudStatusProvider).isConfigured) return null;
  final uid = ref.watch(currentUserProvider.select((u) => u?.uid));
  if (uid == null) return null;
  if (!ref.watch(premiumProvider)) return null;
  return FirestoreSyncGateway(uid: uid);
});

/// Why cloud sync is off, for settings screens (null when it is on).
final cloudSyncUnavailableReasonProvider = Provider<String?>((ref) {
  final status = ref.watch(cloudStatusProvider);
  if (!status.isConfigured) return status.reason;
  if (ref.watch(currentUserProvider) == null) return 'Sign in to back up and sync your data.';
  if (!ref.watch(premiumProvider)) return 'Cloud backup and sync are part of Daylight Plus.';
  return null;
});

// ---------------------------------------------------------------- billing

final storeClientProvider = Provider<StoreClient>((ref) => InAppPurchaseStoreClient());

final purchaseVerifierProvider = Provider<PurchaseVerifier>((ref) {
  if (!ref.watch(cloudStatusProvider).isConfigured) return const UnavailablePurchaseVerifier();
  return CloudFunctionsPurchaseVerifier(region: ref.watch(appConfigProvider).functionsRegion);
});

/// Created at startup (main.dart) so purchase updates delivered on launch
/// (e.g. completed while the app was closed) are verified.
final billingServiceProvider = Provider<BillingService>((ref) {
  final config = ref.watch(appConfigProvider);
  final service = PlayBillingService(
    store: ref.watch(storeClientProvider),
    verifier: ref.watch(purchaseVerifierProvider),
    currentUid: () => ref.read(authServiceProvider).currentUser?.uid,
    productId: config.playSubscriptionId,
    basePlanId: config.playBasePlanId,
  );
  ref.onDispose(service.dispose);
  return service;
});

final billingAvailabilityProvider =
    FutureProvider<BillingAvailability>((ref) => ref.watch(billingServiceProvider).availability());

/// The Daylight Plus offer from Google Play (null when unavailable).
final subscriptionOfferProvider = FutureProvider<SubscriptionOffer?>((ref) async {
  final billing = ref.watch(billingServiceProvider);
  if (!(await billing.availability()).isAvailable) return null;
  return billing.loadProducts();
});

final purchaseFlowStateProvider =
    StreamProvider<PurchaseFlowState>((ref) => ref.watch(billingServiceProvider).purchaseStates);

// ---------------------------------------------------------- notifications

final localNotificationsClientProvider =
    Provider<LocalNotificationsClient>((ref) => FlutterLocalNotificationsClient());

/// Builds the reminder plan from preferences, profile, habits and routines.
Future<ReminderPlan> buildReminderPlan(Ref ref) async {
  final prefs = ref.read(preferencesRepositoryProvider);
  final clock = ref.read(clockProvider);
  final now = clock.now().toLocal();
  final today = LocalDate.today(clock);
  if (!await prefs.notificationsEnabled()) return ReminderPlan.disabled();
  final profile = await ref.read(profileRepositoryProvider).get();
  final habits = await ref.read(habitRepositoryProvider).watchActive().first;
  final routines = await ref.read(routineRepositoryProvider).watchAll().first;
  final premium = ref.read(premiumProvider);
  final streakGuard = premium && await prefs.streakGuardEnabled();
  var open = 0;
  if (streakGuard) {
    final statuses = await ref.read(habitRepositoryProvider).loadDayStatuses(today);
    open = statuses.where((s) => s.isDue && !s.isDone).length;
  }
  return ReminderPlanBuilder.build(ReminderInputs(
    notificationsEnabled: true,
    morningEnabled: await prefs.morningReminderEnabled(),
    eveningEnabled: await prefs.eveningReminderEnabled(),
    habitRemindersEnabled: await prefs.habitRemindersEnabled(),
    routineRemindersEnabled: await prefs.routineRemindersEnabled(),
    streakGuardEnabled: streakGuard,
    isPremium: premium,
    morningMinutes: profile.morningMinutes,
    eveningMinutes: profile.eveningMinutes,
    habits: habits,
    routines: routines,
    today: today,
    nowMinutes: now.hour * 60 + now.minute,
    openHabitsToday: open,
  ));
}

final notificationServiceProvider = Provider<NotificationService>((ref) {
  final service = LocalNotificationService(client: ref.watch(localNotificationsClientProvider));
  service.planSource = () => buildReminderPlan(ref);
  ref.onDispose(service.dispose);
  return service;
});

/// Routes from tapped notifications (the router listens and navigates).
final notificationTapsProvider = StreamProvider<String>((ref) => ref.watch(notificationServiceProvider).taps);

final notificationPermissionProvider =
    FutureProvider<NotificationPermission>((ref) => ref.watch(notificationServiceProvider).permissionStatus());

/// Signature of everything reminders depend on (changes → reschedule).
final _reminderInputsSignatureProvider = StreamProvider<String>((ref) {
  final db = ref.watch(databaseProvider);
  const keys = {
    PreferenceKeys.notificationsEnabled,
    PreferenceKeys.morningReminderEnabled,
    PreferenceKeys.eveningReminderEnabled,
    PreferenceKeys.habitRemindersEnabled,
    PreferenceKeys.routineRemindersEnabled,
    PreferenceKeys.streakGuardEnabled,
  };
  return (db.select(db.preferences)..orderBy([(p) => OrderingTerm.asc(p.key)]))
      .watch()
      .map((rows) => rows.where((r) => keys.contains(r.key)).map((r) => '${r.key}=${r.value}').join(';'))
      .distinct();
});

/// Keeps scheduled reminders in sync with data and settings. Read once at
/// startup (main.dart); it reschedules (debounced) whenever habits,
/// routines, the profile's reminder times, reminder preferences, today's
/// completion state, the date or the premium status change.
final reminderSchedulerProvider = Provider<void>((ref) {
  final service = ref.watch(notificationServiceProvider);
  Timer? debounce;
  void schedule() {
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 600), service.rescheduleAll);
  }

  ref.listen(activeHabitsProvider, (_, _) => schedule());
  ref.listen(routinesProvider, (_, _) => schedule());
  ref.listen(profileProvider.select((p) => (p.value?.morningMinutes, p.value?.eveningMinutes)), (_, _) => schedule());
  ref.listen(_reminderInputsSignatureProvider, (_, _) => schedule());
  ref.listen(todayHabitStatusProvider.select((s) => s.value?.where((h) => h.isDue && !h.isDone).length),
      (_, _) => schedule());
  ref.listen(todayProvider, (_, _) => schedule());
  ref.listen(premiumProvider, (_, _) => schedule());
  ref.onDispose(() => debounce?.cancel());
  schedule();
});

// -------------------------------------------------- analytics & crashes

final analyticsConsentProvider = StreamProvider<bool>(
    (ref) => ref.watch(preferencesRepositoryProvider).watchBool(PreferenceKeys.analyticsConsent));

final crashConsentProvider = StreamProvider<bool>(
    (ref) => ref.watch(preferencesRepositoryProvider).watchBool(PreferenceKeys.crashReportsConsent));

final analyticsServiceProvider = Provider<AnalyticsService>((ref) {
  if (!ref.watch(cloudStatusProvider).isConfigured) return const NoopAnalyticsService();
  final service = FirebaseAnalyticsService();
  ref.listen<AsyncValue<bool>>(analyticsConsentProvider, (_, next) => service.setConsent(next.value ?? false),
      fireImmediately: true);
  return service;
});

final crashReporterProvider = Provider<CrashReporter>((ref) {
  if (!ref.watch(cloudStatusProvider).isConfigured) return const NoopCrashReporter();
  final reporter = FirebaseCrashReporter();
  ref.listen<AsyncValue<bool>>(crashConsentProvider, (_, next) => reporter.setConsent(next.value ?? false),
      fireImmediately: true);
  return reporter;
});

// ------------------------------------------------------------ misc

final secureStoreProvider = Provider<SecureStore>((ref) => FlutterSecureStore());

final exportServiceProvider = Provider<ExportService>((ref) => DefaultExportService(
      db: ref.watch(databaseProvider),
      clock: ref.watch(clockProvider),
      isPremium: () => ref.read(premiumProvider),
    ));

final accountLinkServiceProvider = Provider<AccountLinkService>((ref) => DefaultAccountLinkService(
      db: ref.watch(databaseProvider),
      syncEngine: ref.watch(syncEngineProvider),
    ));

/// Links guest data to the account whenever a (different) user signs in.
/// State is the last outcome; [AccountLinkOutcome.belongsToAnotherAccount]
/// means the UI must ask the user what to do with this device's data.
final accountLinkCoordinatorProvider =
    NotifierProvider<AccountLinkCoordinator, AccountLinkOutcome?>(AccountLinkCoordinator.new);

class AccountLinkCoordinator extends Notifier<AccountLinkOutcome?> {
  String? _lastUid;

  @override
  AccountLinkOutcome? build() {
    ref.listen<AsyncValue<AuthUser?>>(authStateProvider, (_, next) {
      final uid = next.value?.uid;
      if (uid == _lastUid) return;
      _lastUid = uid;
      if (uid != null) unawaited(_link(uid));
    }, fireImmediately: true);
    return null;
  }

  Future<void> _link(String uid) async {
    try {
      state = await ref.read(accountLinkServiceProvider).linkAfterSignIn(uid);
    } catch (e, st) {
      AppLogger.error('Linking local data to the account failed.', e, st);
    }
  }

  /// User chose to replace this device's data with the signed-in account's.
  Future<void> replaceLocalData() async {
    final uid = ref.read(currentUserProvider)?.uid;
    if (uid == null) return;
    await ref.read(accountLinkServiceProvider).replaceLocalDataWithAccount(uid);
    state = AccountLinkOutcome.linked;
  }

  /// Clears a shown outcome.
  void acknowledge() => state = null;
}
