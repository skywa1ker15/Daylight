// Test doubles for the platform services. Other modules' tests can import
// this file (`import '../core/services/fakes.dart'` relative path) and
// override the providers in `lib/core/services/service_providers.dart`.
import 'dart:async';

import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/core/sync/remote_sync_gateway.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart' show DateTimeComponents;
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:timezone/timezone.dart' as tz;

// ------------------------------------------------------------------ auth

class FakeAuthService implements AuthService {
  FakeAuthService({AuthUser? user, this.isAvailable = true, this.isGoogleSignInAvailable = true}) {
    _user = user;
  }

  AuthUser? _user;
  final StreamController<AuthUser?> _changes = StreamController<AuthUser?>.broadcast();

  @override
  final bool isAvailable;
  @override
  final bool isGoogleSignInAvailable;

  /// Next error thrown by any sign-in call (then cleared).
  AuthException? nextError;
  int deleteCalls = 0;

  void setUser(AuthUser? user) {
    _user = user;
    _changes.add(user);
  }

  Future<AuthUser> _signIn(AuthUser user) async {
    final e = nextError;
    if (e != null) {
      nextError = null;
      throw e;
    }
    setUser(user);
    return user;
  }

  @override
  Stream<AuthUser?> get authState => Stream<AuthUser?>.multi((c) {
        c.add(_user);
        final sub = _changes.stream.listen(c.add);
        c.onCancel = sub.cancel;
      });

  @override
  AuthUser? get currentUser => _user;

  @override
  Future<AuthUser> signInWithEmail(String email, String password) =>
      _signIn(AuthUser(uid: 'uid-${email.hashCode}', email: email, providerIds: const ['password']));

  @override
  Future<AuthUser> registerWithEmail(String email, String password, {String? displayName}) => _signIn(
      AuthUser(uid: 'uid-${email.hashCode}', email: email, displayName: displayName, providerIds: const ['password']));

  @override
  Future<void> sendPasswordReset(String email) async {
    final e = nextError;
    if (e != null) {
      nextError = null;
      throw e;
    }
  }

  @override
  Future<AuthUser> signInWithGoogle() =>
      _signIn(const AuthUser(uid: 'google-uid', email: 'g@example.com', providerIds: ['google.com']));

  @override
  Future<void> signOut() async => setUser(null);

  @override
  Future<void> deleteAccount({String? password}) async {
    deleteCalls++;
    final e = nextError;
    if (e != null) {
      nextError = null;
      throw e;
    }
    setUser(null);
  }
}

// ------------------------------------------------------------------- sync

class FakeRemoteSyncGateway implements RemoteSyncGateway {
  final Map<String, Map<String, Map<String, Object?>>> docs = {};
  bool offline = false;

  @override
  Future<void> push(String table, String id, Map<String, Object?> json) async {
    if (offline) throw const SyncException.offline();
    (docs[table] ??= {})[id] = Map.of(json);
  }

  @override
  Future<List<Map<String, Object?>>> pullSince(String table, int updatedAfterMs) async {
    if (offline) throw const SyncException.offline();
    return [
      for (final d in (docs[table] ?? const <String, Map<String, Object?>>{}).values)
        if ((d['updatedAt'] as int? ?? 0) > updatedAfterMs) Map.of(d),
    ];
  }

  @override
  Future<void> deleteAllUserData() async {
    if (offline) throw const SyncException.offline();
    docs.clear();
  }
}

// ----------------------------------------------------------- entitlement

class FakeEntitlementService implements EntitlementService {
  FakeEntitlementService([Entitlement initial = Entitlement.free]) : _current = initial;
  Entitlement _current;
  final StreamController<Entitlement> _changes = StreamController<Entitlement>.broadcast();

  void emit(Entitlement e) {
    _current = e;
    _changes.add(e);
  }

  @override
  Stream<Entitlement> watch() => Stream<Entitlement>.multi((c) {
        c.add(_current);
        final sub = _changes.stream.listen(c.add);
        c.onCancel = sub.cancel;
      });
}

class FakeEntitlementRemoteSource implements EntitlementRemoteSource {
  final Map<String, StreamController<RemoteEntitlementSnapshot>> controllers = {};

  StreamController<RemoteEntitlementSnapshot> controllerFor(String uid) =>
      controllers[uid] ??= StreamController<RemoteEntitlementSnapshot>.broadcast();

  @override
  Stream<RemoteEntitlementSnapshot> watch(String uid) => controllerFor(uid).stream;
}

class FakeEntitlementCache implements EntitlementCache {
  final Map<String, Entitlement> values = {};
  final List<String> writes = [];

  @override
  Future<Entitlement?> read(String uid) async => values[uid];

  @override
  Future<void> write(String uid, ServerEntitlement value) async {
    writes.add(uid);
    values[uid] = value.entitlement;
  }

  @override
  Future<void> clear(String uid) async => values.remove(uid);
}

// ---------------------------------------------------------------- billing

class FakeStoreClient implements StoreClient {
  final StreamController<List<PurchaseDetails>> purchases = StreamController<List<PurchaseDetails>>.broadcast();
  bool available = true;
  ProductDetailsResponse? response;
  final List<PurchaseParam> buyCalls = [];
  final List<PurchaseDetails> completed = [];
  final List<String?> restoreCalls = [];

  /// Purchases delivered when [restorePurchases] is called.
  List<PurchaseDetails> restorable = [];

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => purchases.stream;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> ids) async =>
      response ?? ProductDetailsResponse(productDetails: const [], notFoundIDs: ids.toList());

  @override
  Future<bool> buyNonConsumable(PurchaseParam param) async {
    buyCalls.add(param);
    return true;
  }

  @override
  Future<void> completePurchase(PurchaseDetails purchase) async {
    completed.add(purchase);
    purchase.pendingCompletePurchase = false;
  }

  @override
  Future<void> restorePurchases({String? applicationUserName}) async {
    restoreCalls.add(applicationUserName);
    if (restorable.isNotEmpty) {
      scheduleMicrotask(() => purchases.add(List.of(restorable)));
    }
  }
}

class FakePurchaseVerifier implements PurchaseVerifier {
  FakePurchaseVerifier({this.isConfigured = true});

  @override
  final bool isConfigured;

  /// Response for the next verifications; an exception is thrown instead
  /// when [error] is set.
  PurchaseVerification result = const PurchaseVerification(entitled: true, status: 'active');
  PurchaseVerificationException? error;
  final List<String> verifiedTokens = [];
  Completer<void>? gate;

  @override
  Future<PurchaseVerification> verify({required String purchaseToken, required String productId}) async {
    verifiedTokens.add(purchaseToken);
    if (gate != null) await gate!.future;
    final e = error;
    if (e != null) throw e;
    return result;
  }
}

class FakeBillingService implements BillingService {
  FakeBillingService({this.offer, this.available = true});

  SubscriptionOffer? offer;
  bool available;
  PurchaseFlowState _state = const PurchaseFlowState.idle();
  final StreamController<PurchaseFlowState> _states = StreamController<PurchaseFlowState>.broadcast();
  int buyCalls = 0;
  int restoreCalls = 0;

  void emit(PurchaseFlowState s) {
    _state = s;
    _states.add(s);
  }

  @override
  Future<bool> isAvailable() async => available;
  @override
  Future<BillingAvailability> availability() async => available
      ? const BillingAvailability.available()
      : const BillingAvailability.unavailable('Billing unavailable (fake).');
  @override
  Future<SubscriptionOffer?> loadProducts() async => offer;
  @override
  Future<void> buy(SubscriptionOffer offer) async => buyCalls++;
  @override
  Future<void> restore() async => restoreCalls++;
  @override
  PurchaseFlowState get state => _state;
  @override
  Stream<PurchaseFlowState> get purchaseStates => Stream<PurchaseFlowState>.multi((c) {
        c.add(_state);
        final sub = _states.stream.listen(c.add);
        c.onCancel = sub.cancel;
      });

  @override
  void acknowledgeState() => emit(const PurchaseFlowState.idle());
  @override
  Uri get manageSubscriptionUri => Uri.parse('https://play.google.com/store/account/subscriptions');
  @override
  void dispose() => _states.close();
}

// ---------------------------------------------------------- notifications

class ScheduledCall {
  ScheduledCall(this.id, this.title, this.when, this.channel, this.match, this.payload);
  final int id;
  final String title;
  final tz.TZDateTime when;
  final ReminderChannel channel;
  final DateTimeComponents? match;
  final String? payload;
}

/// In-memory stand-in for the flutter_local_notifications plugin.
class FakeLocalNotificationsClient implements LocalNotificationsClient {
  final Map<int, ScheduledCall> pending = {};
  final List<int> cancelled = [];
  int cancelAllCalls = 0;
  int initializeCalls = 0;
  List<ReminderChannel> channels = [];
  bool? permission = true;
  void Function(String? payload)? onTap;

  @override
  Future<void> initialize({required void Function(String? payload) onTap}) async {
    initializeCalls++;
    this.onTap = onTap;
  }

  @override
  Future<void> createChannels(List<ReminderChannel> channels) async => this.channels = channels;
  @override
  Future<bool?> requestPermission() async => permission;
  @override
  Future<bool?> areNotificationsEnabled() async => permission;

  @override
  Future<void> zonedSchedule({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required ReminderChannel channel,
    DateTimeComponents? matchDateTimeComponents,
    String? payload,
  }) async {
    pending[id] = ScheduledCall(id, title, scheduledDate, channel, matchDateTimeComponents, payload);
  }

  @override
  Future<void> cancel(int id) async {
    cancelled.add(id);
    pending.remove(id);
  }

  @override
  Future<void> cancelAll() async {
    cancelAllCalls++;
    pending.clear();
  }

  @override
  Future<Set<int>> pendingIds() async => pending.keys.toSet();
  @override
  Future<String?> launchPayload() async => null;
}

class FakeNotificationService implements NotificationService {
  ReminderPlan? lastPlan;
  final Map<String, ReminderSpec> scheduled = {};
  NotificationPermission permission = NotificationPermission.granted;
  int rescheduleAllCalls = 0;
  final StreamController<String> tapController = StreamController<String>.broadcast();

  @override
  Future<void> initialize() async {}
  @override
  Future<bool> requestPermission() async => permission == NotificationPermission.granted;
  @override
  Future<NotificationPermission> permissionStatus() async => permission;
  @override
  Future<void> scheduleDaily(String key, String title, String body, int minutesAfterMidnight,
      {Set<int>? weekdays, ReminderChannel channel = ReminderChannel.reminders, String? payload}) async {
    scheduled[key] = ReminderSpec(
        stableKey: key, title: title, body: body, minutes: minutesAfterMidnight, weekdays: weekdays, channel: channel);
  }

  @override
  Future<void> rescheduleFromPlan(ReminderPlan plan) async {
    lastPlan = plan;
    scheduled
      ..clear()
      ..addAll({for (final r in plan.reminders) r.stableKey: r});
  }

  @override
  Future<void> rescheduleAll() async => rescheduleAllCalls++;
  @override
  Future<void> cancel(String key) async => scheduled.remove(key);
  @override
  Future<void> cancelAll() async => scheduled.clear();
  @override
  Stream<String> get taps => tapController.stream;
  @override
  Future<String?> launchRoute() async => null;
}

// -------------------------------------------------------------- misc

class FakeAnalyticsService implements AnalyticsService {
  bool consent = false;
  final List<(String, Map<String, Object?>)> events = [];
  @override
  bool get isActive => consent;
  @override
  Future<void> setConsent(bool granted) async => consent = granted;
  @override
  Future<void> logEvent(String name, [Map<String, Object?> parameters = const {}]) async {
    if (consent) events.add((name, parameters));
  }

  @override
  Future<void> logScreen(String screenName) => logEvent('screen_view', {'screen': screenName});
}

class FakeCrashReporter implements CrashReporter {
  bool consent = false;
  final List<Object> errors = [];
  @override
  bool get isActive => consent;
  @override
  Future<void> setConsent(bool granted) async => consent = granted;
  @override
  Future<void> recordError(Object error, StackTrace? stackTrace, {String? reason, bool fatal = false}) async {
    if (consent) errors.add(error);
  }
}

/// [MemorySecureStore] from the library doubles as the secure-store fake.
typedef FakeSecureStore = MemorySecureStore;

class FakeExportService implements ExportService {
  FakeExportService({this.premium = false});
  bool premium;
  int jsonCalls = 0;
  int csvCalls = 0;

  @override
  Future<ExportResult> exportAllDataJson() async {
    jsonCalls++;
    return const ExportResult(files: [], shared: true);
  }

  @override
  Future<ExportResult> exportProgressReportCsv() async {
    if (!premium) throw const ExportException('Progress reports are part of Daylight Plus.', requiresPremium: true);
    csvCalls++;
    return const ExportResult(files: [], shared: true);
  }
}

class FakeAccountLinkService implements AccountLinkService {
  AccountLinkOutcome outcome = AccountLinkOutcome.linked;
  final List<String> linked = [];
  int replaceCalls = 0;
  bool? lastRemoveLocalData;

  @override
  Future<AccountLinkOutcome> linkAfterSignIn(String uid) async {
    linked.add(uid);
    return outcome;
  }

  @override
  Future<void> replaceLocalDataWithAccount(String uid) async => replaceCalls++;
  @override
  Future<void> handleSignOut({required bool removeLocalData}) async => lastRemoveLocalData = removeLocalData;
}
