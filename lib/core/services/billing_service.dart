import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:in_app_purchase/in_app_purchase.dart';
// in_app_purchase always depends on in_app_purchase_android; it is the only
// way to read Play subscription offer details (offer token, phases, trial).
// ignore: depend_on_referenced_packages
import 'package:in_app_purchase_android/billing_client_wrappers.dart' show RecurrenceMode;
// ignore: depend_on_referenced_packages
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

import '../../app/configuration/app_config.dart';
import 'app_logger.dart';
import 'hashing.dart';

// ---------------------------------------------------------------- offers

/// An ISO-8601 billing period such as `P1M`, `P1W`, `P7D`, `P1Y`.
class BillingPeriod {
  const BillingPeriod(this.count, this.unit, this.iso);

  /// Parses `P<n><D|W|M|Y>` (Play only uses a single component). Returns
  /// null for anything else.
  static BillingPeriod? tryParse(String? iso) {
    if (iso == null) return null;
    final m = RegExp(r'^P(\d+)([DWMY])$').firstMatch(iso.trim().toUpperCase());
    if (m == null) return null;
    final count = int.parse(m.group(1)!);
    final unit = switch (m.group(2)!) {
      'D' => BillingPeriodUnit.day,
      'W' => BillingPeriodUnit.week,
      'M' => BillingPeriodUnit.month,
      _ => BillingPeriodUnit.year,
    };
    return BillingPeriod(count, unit, iso);
  }

  final int count;
  final BillingPeriodUnit unit;
  final String iso;

  /// e.g. `month`, `3 months`, `7 days`.
  String get label {
    final name = unit.name;
    return count == 1 ? name : '$count ${name}s';
  }

  /// e.g. `monthly`, `yearly`, `every 3 months`.
  String get adverb => switch ((count, unit)) {
        (1, BillingPeriodUnit.day) => 'daily',
        (1, BillingPeriodUnit.week) => 'weekly',
        (1, BillingPeriodUnit.month) => 'monthly',
        (1, BillingPeriodUnit.year) => 'yearly',
        _ => 'every $label',
      };

  @override
  bool operator ==(Object other) => other is BillingPeriod && other.count == count && other.unit == unit;
  @override
  int get hashCode => Object.hash(count, unit);
  @override
  String toString() => iso;
}

enum BillingPeriodUnit { day, week, month, year }

/// One pricing phase of a Play subscription offer.
class PlayPricingPhase {
  const PlayPricingPhase({
    required this.formattedPrice,
    required this.priceAmountMicros,
    required this.currencyCode,
    required this.billingPeriod,
    required this.billingCycleCount,
    required this.isInfinite,
  });

  final String formattedPrice;
  final int priceAmountMicros;
  final String currencyCode;
  final String billingPeriod;
  final int billingCycleCount;
  final bool isInfinite;

  bool get isFree => priceAmountMicros == 0;
}

/// Neutral view of a Play `SubscriptionOfferDetails` (testable without Play).
class PlayOfferInfo {
  const PlayOfferInfo({
    required this.basePlanId,
    required this.offerId,
    required this.offerToken,
    required this.phases,
  });

  final String basePlanId;
  final String? offerId;
  final String offerToken;
  final List<PlayPricingPhase> phases;
}

/// A free trial **as reported by Google Play** for this user.
class FreeTrial {
  const FreeTrial(this.period);
  final BillingPeriod period;
}

/// A discounted introductory phase as reported by Google Play.
class IntroductoryPrice {
  const IntroductoryPrice({required this.formattedPrice, required this.period, required this.cycles});
  final String formattedPrice;
  final BillingPeriod period;
  final int cycles;
}

/// The Daylight Plus offer the user can buy. Every value comes from Google
/// Play's product details; nothing is hard-coded or invented.
class SubscriptionOffer {
  const SubscriptionOffer({
    required this.productId,
    required this.basePlanId,
    required this.offerId,
    required this.offerToken,
    required this.title,
    required this.formattedPrice,
    required this.priceAmountMicros,
    required this.currencyCode,
    required this.billingPeriod,
    this.freeTrial,
    this.introductoryPrice,
    this.productDetails,
  });

  final String productId;
  final String basePlanId;
  final String? offerId;
  final String offerToken;
  final String title;

  /// Recurring price, formatted by Play in the user's locale (e.g. `R 29,99`).
  final String formattedPrice;
  final int priceAmountMicros;
  final String currencyCode;
  final BillingPeriod billingPeriod;

  /// Non-null only when Play reports a free-trial phase the user is eligible for.
  final FreeTrial? freeTrial;
  final IntroductoryPrice? introductoryPrice;

  /// Opaque store object needed to launch the purchase flow.
  final ProductDetails? productDetails;

  bool get hasFreeTrial => freeTrial != null;

  /// e.g. `R 29,99 / month`.
  String get priceLabel => '$formattedPrice / ${billingPeriod.label}';
}

/// Chooses the offer to present for [basePlanId]: a Play-reported free-trial
/// or intro offer when the user is eligible (Play only returns eligible
/// offers), otherwise the plain base plan. Returns null when the base plan
/// is not available.
SubscriptionOffer? selectSubscriptionOffer({
  required String productId,
  required String title,
  required String basePlanId,
  required List<PlayOfferInfo> offers,
  ProductDetails? Function(PlayOfferInfo offer)? productDetailsFor,
}) {
  final candidates = offers.where((o) => o.basePlanId == basePlanId && o.phases.isNotEmpty).toList();
  if (candidates.isEmpty) return null;

  PlayPricingPhase recurring(PlayOfferInfo o) =>
      o.phases.lastWhere((p) => p.isInfinite, orElse: () => o.phases.last);
  bool hasTrial(PlayOfferInfo o) => o.phases.any((p) => p.isFree && p != recurring(o));
  bool hasIntro(PlayOfferInfo o) => o.phases.any((p) => !p.isFree && p != recurring(o));

  final chosen = candidates.where(hasTrial).firstOrNull ??
      candidates.where(hasIntro).firstOrNull ??
      candidates.where((o) => o.offerId == null).firstOrNull ??
      candidates.first;

  final base = recurring(chosen);
  final period = BillingPeriod.tryParse(base.billingPeriod);
  if (period == null) return null;

  FreeTrial? trial;
  IntroductoryPrice? intro;
  for (final phase in chosen.phases) {
    if (identical(phase, base)) continue;
    final p = BillingPeriod.tryParse(phase.billingPeriod);
    if (p == null) continue;
    if (phase.isFree) {
      trial ??= FreeTrial(p);
    } else {
      intro ??= IntroductoryPrice(formattedPrice: phase.formattedPrice, period: p, cycles: phase.billingCycleCount);
    }
  }

  return SubscriptionOffer(
    productId: productId,
    basePlanId: chosen.basePlanId,
    offerId: chosen.offerId,
    offerToken: chosen.offerToken,
    title: title,
    formattedPrice: base.formattedPrice,
    priceAmountMicros: base.priceAmountMicros,
    currencyCode: base.currencyCode,
    billingPeriod: period,
    freeTrial: trial,
    introductoryPrice: intro,
    productDetails: productDetailsFor?.call(chosen),
  );
}

// ---------------------------------------------------------- flow states

/// Purchase flow as observed by the UI.
sealed class PurchaseFlowState {
  const PurchaseFlowState();

  const factory PurchaseFlowState.idle() = PurchaseIdle;
  const factory PurchaseFlowState.pending() = PurchasePending;
  const factory PurchaseFlowState.verifying() = PurchaseVerifying;
  const factory PurchaseFlowState.success() = PurchaseSuccess;
  const factory PurchaseFlowState.cancelled() = PurchaseCancelled;
  const factory PurchaseFlowState.nothingToRestore() = PurchaseNothingToRestore;
  const factory PurchaseFlowState.error(String message) = PurchaseError;

  bool get isBusy => this is PurchaseVerifying;
}

final class PurchaseIdle extends PurchaseFlowState {
  const PurchaseIdle();
  @override
  bool operator ==(Object other) => other is PurchaseIdle;
  @override
  int get hashCode => 1;
  @override
  String toString() => 'PurchaseFlowState.idle';
}

/// Payment is pending (e.g. cash / carrier billing). Premium is NOT granted.
final class PurchasePending extends PurchaseFlowState {
  const PurchasePending();
  @override
  bool operator ==(Object other) => other is PurchasePending;
  @override
  int get hashCode => 2;
  @override
  String toString() => 'PurchaseFlowState.pending';
}

/// The purchase is being verified by the Daylight backend.
final class PurchaseVerifying extends PurchaseFlowState {
  const PurchaseVerifying();
  @override
  bool operator ==(Object other) => other is PurchaseVerifying;
  @override
  int get hashCode => 3;
  @override
  String toString() => 'PurchaseFlowState.verifying';
}

/// The server verified an active subscription and recorded the entitlement.
final class PurchaseSuccess extends PurchaseFlowState {
  const PurchaseSuccess();
  @override
  bool operator ==(Object other) => other is PurchaseSuccess;
  @override
  int get hashCode => 4;
  @override
  String toString() => 'PurchaseFlowState.success';
}

final class PurchaseCancelled extends PurchaseFlowState {
  const PurchaseCancelled();
  @override
  bool operator ==(Object other) => other is PurchaseCancelled;
  @override
  int get hashCode => 5;
  @override
  String toString() => 'PurchaseFlowState.cancelled';
}

/// Restore finished and Google Play reported no Daylight Plus purchase.
final class PurchaseNothingToRestore extends PurchaseFlowState {
  const PurchaseNothingToRestore();
  @override
  bool operator ==(Object other) => other is PurchaseNothingToRestore;
  @override
  int get hashCode => 6;
  @override
  String toString() => 'PurchaseFlowState.nothingToRestore';
}

final class PurchaseError extends PurchaseFlowState {
  const PurchaseError(this.message);
  final String message;
  @override
  bool operator ==(Object other) => other is PurchaseError && other.message == message;
  @override
  int get hashCode => Object.hash(7, message);
  @override
  String toString() => 'PurchaseFlowState.error';
}

/// Why billing can or cannot be used.
class BillingAvailability {
  const BillingAvailability.available()
      : isAvailable = true,
        reason = null;
  const BillingAvailability.unavailable(String this.reason) : isAvailable = false;

  final bool isAvailable;
  final String? reason;
}

// --------------------------------------------------------------- service

/// Google Play Billing for Daylight Plus (ARCHITECTURE §10).
///
/// Premium is never granted by this class: success only means the backend
/// verified the purchase with the Play Developer API and wrote
/// `entitlements/{uid}`; the entitlement service observes that document.
abstract interface class BillingService {
  Future<bool> isAvailable();
  Future<BillingAvailability> availability();

  /// The purchasable offer, or null when Play doesn't return the product.
  Future<SubscriptionOffer?> loadProducts();
  Future<void> buy(SubscriptionOffer offer);
  Future<void> restore();

  PurchaseFlowState get state;

  /// Current state first, then every change.
  Stream<PurchaseFlowState> get purchaseStates;

  /// Resets a terminal state (success/cancelled/error) back to idle.
  void acknowledgeState();

  /// Play Store page where the user manages / cancels the subscription.
  Uri get manageSubscriptionUri;

  void dispose();
}

/// Minimal wrapper over [InAppPurchase] so the flow can be unit tested.
abstract interface class StoreClient {
  Stream<List<PurchaseDetails>> get purchaseStream;
  Future<bool> isAvailable();
  Future<ProductDetailsResponse> queryProductDetails(Set<String> ids);
  Future<bool> buyNonConsumable(PurchaseParam param);
  Future<void> completePurchase(PurchaseDetails purchase);
  Future<void> restorePurchases({String? applicationUserName});
}

class InAppPurchaseStoreClient implements StoreClient {
  InAppPurchaseStoreClient([InAppPurchase? iap]) : _iap = iap ?? InAppPurchase.instance;
  final InAppPurchase _iap;

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => _iap.purchaseStream;
  @override
  Future<bool> isAvailable() => _iap.isAvailable();
  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> ids) => _iap.queryProductDetails(ids);
  @override
  Future<bool> buyNonConsumable(PurchaseParam param) => _iap.buyNonConsumable(purchaseParam: param);
  @override
  Future<void> completePurchase(PurchaseDetails purchase) => _iap.completePurchase(purchase);
  @override
  Future<void> restorePurchases({String? applicationUserName}) =>
      _iap.restorePurchases(applicationUserName: applicationUserName);
}

/// Result returned by the `verifyPlayPurchase` Cloud Function.
class PurchaseVerification {
  const PurchaseVerification({required this.entitled, required this.status, this.expiryDate});

  factory PurchaseVerification.fromJson(Map<Object?, Object?> json) {
    final expiry = json['expiryDate'];
    return PurchaseVerification(
      entitled: json['entitled'] == true,
      status: json['status'] is String ? json['status']! as String : 'none',
      expiryDate: expiry is num ? DateTime.fromMillisecondsSinceEpoch(expiry.toInt(), isUtc: true) : null,
    );
  }

  /// True when the server found an active (or grace / canceled-not-expired)
  /// subscription and granted the entitlement.
  final bool entitled;
  final String status;
  final DateTime? expiryDate;
}

/// Thrown when verification could not be completed.
class PurchaseVerificationException implements Exception {
  const PurchaseVerificationException(this.userMessage, {this.retryable = true});
  final String userMessage;
  final bool retryable;
  @override
  String toString() => 'PurchaseVerificationException';
}

/// Server-side verification seam.
abstract interface class PurchaseVerifier {
  bool get isConfigured;
  Future<PurchaseVerification> verify({required String purchaseToken, required String productId});
}

/// Calls the `verifyPlayPurchase` callable function (requires sign-in).
class CloudFunctionsPurchaseVerifier implements PurchaseVerifier {
  CloudFunctionsPurchaseVerifier({required String region, FirebaseFunctions? functions})
      : _functions = functions ?? FirebaseFunctions.instanceFor(region: region);

  final FirebaseFunctions _functions;

  @override
  bool get isConfigured => true;

  @override
  Future<PurchaseVerification> verify({required String purchaseToken, required String productId}) async {
    try {
      final callable = _functions.httpsCallable(
        'verifyPlayPurchase',
        options: HttpsCallableOptions(timeout: const Duration(seconds: 45)),
      );
      final result = await callable.call<Map<Object?, Object?>>({
        'purchaseToken': purchaseToken,
        'productId': productId,
      });
      return PurchaseVerification.fromJson(result.data);
    } on FirebaseFunctionsException catch (e) {
      throw PurchaseVerificationException(
        switch (e.code) {
          'unauthenticated' => 'Please sign in to activate Daylight Plus.',
          'already-exists' => 'This purchase is linked to a different Daylight account.',
          'invalid-argument' || 'not-found' => 'Google Play couldn\'t confirm this purchase.',
          'permission-denied' => 'This purchase couldn\'t be verified for this app.',
          'unavailable' || 'deadline-exceeded' || 'internal' =>
            'We couldn\'t reach the verification server. We\'ll retry automatically.',
          _ => 'We couldn\'t verify the purchase yet. We\'ll retry automatically.',
        },
        retryable: !{'already-exists', 'invalid-argument', 'not-found', 'permission-denied'}.contains(e.code),
      );
    } on TimeoutException {
      throw const PurchaseVerificationException('Verification timed out. We\'ll retry automatically.');
    } catch (e, st) {
      AppLogger.warning('Purchase verification failed.', e, st);
      throw const PurchaseVerificationException('We couldn\'t verify the purchase yet. We\'ll retry automatically.');
    }
  }
}

/// Used when the backend isn't configured: every verification fails, so a
/// purchase can never unlock premium without the server.
class UnavailablePurchaseVerifier implements PurchaseVerifier {
  const UnavailablePurchaseVerifier();
  @override
  bool get isConfigured => false;
  @override
  Future<PurchaseVerification> verify({required String purchaseToken, required String productId}) =>
      Future.error(const PurchaseVerificationException(
          'Purchases can\'t be verified in this build because the Daylight backend isn\'t configured.',
          retryable: false));
}

/// Real Play Billing implementation.
class PlayBillingService implements BillingService {
  PlayBillingService({
    required this._store,
    required this._verifier,
    required this._currentUid,
    required this.productId,
    required this.basePlanId,
    this.packageName = AppConfig.androidPackageName,
    this.restoreWindow = const Duration(seconds: 4),
  }) {
    _subscription = _store.purchaseStream.listen(
      _onPurchases,
      onError: (Object e, StackTrace st) {
        AppLogger.warning('Purchase stream error.', e, st);
        _setState(const PurchaseFlowState.error('Google Play reported a problem. Please try again.'));
      },
    );
  }

  final StoreClient _store;
  final PurchaseVerifier _verifier;
  final String? Function() _currentUid;
  final String productId;
  final String basePlanId;
  final String packageName;
  final Duration restoreWindow;

  late final StreamSubscription<List<PurchaseDetails>> _subscription;
  final StreamController<PurchaseFlowState> _states = StreamController<PurchaseFlowState>.broadcast();
  PurchaseFlowState _state = const PurchaseFlowState.idle();
  Completer<void>? _restoreSignal;
  bool _disposed = false;

  /// Tokens currently being verified (avoid double processing).
  final Set<String> _inFlight = {};

  static const String notSignedInMessage = 'Sign in or create an account to subscribe, so Daylight Plus follows you.';
  static const String unavailableMessage = 'Google Play Billing isn\'t available on this device right now.';

  @override
  PurchaseFlowState get state => _state;

  @override
  Stream<PurchaseFlowState> get purchaseStates => Stream<PurchaseFlowState>.multi((c) {
        c.add(_state);
        final sub = _states.stream.listen(c.add, onDone: c.close);
        c.onCancel = sub.cancel;
      });

  @override
  Uri get manageSubscriptionUri => Uri.https('play.google.com', '/store/account/subscriptions', {
        'sku': productId,
        'package': packageName,
      });

  void _setState(PurchaseFlowState s) {
    if (_disposed) return;
    _state = s;
    _states.add(s);
  }

  @override
  void acknowledgeState() {
    if (_state is! PurchaseVerifying && _state is! PurchasePending) _setState(const PurchaseFlowState.idle());
  }

  @override
  Future<bool> isAvailable() async => (await availability()).isAvailable;

  @override
  Future<BillingAvailability> availability() async {
    if (!_verifier.isConfigured) {
      return const BillingAvailability.unavailable(
          'Subscriptions aren\'t set up in this build yet. All free features keep working.');
    }
    try {
      if (!await _store.isAvailable()) return const BillingAvailability.unavailable(unavailableMessage);
    } catch (e) {
      AppLogger.warning('Billing availability check failed.', e);
      return const BillingAvailability.unavailable(unavailableMessage);
    }
    return const BillingAvailability.available();
  }

  @override
  Future<SubscriptionOffer?> loadProducts() async {
    if (!await _store.isAvailable()) return null;
    final response = await _store.queryProductDetails({productId});
    if (response.error != null) {
      AppLogger.warning('Product query failed: ${response.error!.code}');
    }
    final details = response.productDetails.where((p) => p.id == productId).toList();
    if (details.isEmpty) return null;

    final offers = <PlayOfferInfo>[];
    final detailsByToken = <String, ProductDetails>{};
    var title = details.first.title;
    for (final d in details) {
      if (d is! GooglePlayProductDetails) continue;
      final index = d.subscriptionIndex;
      final subOffers = d.productDetails.subscriptionOfferDetails;
      if (index == null || subOffers == null || index >= subOffers.length) continue;
      final o = subOffers[index];
      title = d.productDetails.title;
      final info = PlayOfferInfo(
        basePlanId: o.basePlanId,
        offerId: o.offerId,
        offerToken: o.offerIdToken,
        phases: [
          for (final p in o.pricingPhases)
            PlayPricingPhase(
              formattedPrice: p.formattedPrice,
              priceAmountMicros: p.priceAmountMicros,
              currencyCode: p.priceCurrencyCode,
              billingPeriod: p.billingPeriod,
              billingCycleCount: p.billingCycleCount,
              isInfinite: p.recurrenceMode == RecurrenceMode.infiniteRecurring,
            ),
        ],
      );
      offers.add(info);
      detailsByToken[info.offerToken] = d;
    }
    return selectSubscriptionOffer(
      productId: productId,
      title: title,
      basePlanId: basePlanId,
      offers: offers,
      productDetailsFor: (o) => detailsByToken[o.offerToken],
    );
  }

  /// Obfuscated account id sent to Play: SHA-256 of the Firebase uid (never
  /// the uid or e-mail itself).
  static String obfuscatedAccountId(String uid) => Hashing.sha256Hex(uid);

  @override
  Future<void> buy(SubscriptionOffer offer) async {
    if (_state is PurchaseVerifying || _state is PurchasePending) return;
    final uid = _currentUid();
    if (uid == null) {
      _setState(const PurchaseFlowState.error(notSignedInMessage));
      return;
    }
    final availability = await this.availability();
    if (!availability.isAvailable) {
      _setState(PurchaseFlowState.error(availability.reason!));
      return;
    }
    final details = offer.productDetails;
    if (details == null) {
      _setState(const PurchaseFlowState.error('This offer is no longer available. Please reload and try again.'));
      return;
    }
    final param = details is GooglePlayProductDetails
        ? GooglePlayPurchaseParam(
            productDetails: details,
            applicationUserName: obfuscatedAccountId(uid),
            offerToken: offer.offerToken,
          )
        : PurchaseParam(productDetails: details, applicationUserName: obfuscatedAccountId(uid));
    try {
      final launched = await _store.buyNonConsumable(param);
      if (!launched) _setState(const PurchaseFlowState.error('Google Play couldn\'t start the purchase.'));
    } on PlatformException catch (e) {
      _setState(PurchaseFlowState.error(_messageForPlayError(e.code, e.message)));
    } catch (e, st) {
      AppLogger.warning('Launching purchase failed.', e, st);
      _setState(const PurchaseFlowState.error('Google Play couldn\'t start the purchase.'));
    }
  }

  @override
  Future<void> restore() async {
    final uid = _currentUid();
    if (uid == null) {
      _setState(const PurchaseFlowState.error(notSignedInMessage));
      return;
    }
    final availability = await this.availability();
    if (!availability.isAvailable) {
      _setState(PurchaseFlowState.error(availability.reason!));
      return;
    }
    final signal = _restoreSignal = Completer<void>();
    try {
      await _store.restorePurchases(applicationUserName: obfuscatedAccountId(uid));
    } catch (e, st) {
      AppLogger.warning('Restore failed.', e, st);
      _restoreSignal = null;
      _setState(const PurchaseFlowState.error('Couldn\'t reach Google Play to restore purchases.'));
      return;
    }
    // Restored purchases arrive on the purchase stream; if nothing arrives
    // within the window, Play has no purchase for this account.
    await Future.any([signal.future, Future<void>.delayed(restoreWindow)]);
    if (identical(_restoreSignal, signal) && !signal.isCompleted) {
      _restoreSignal = null;
      _setState(const PurchaseFlowState.nothingToRestore());
    }
  }

  Future<void> _onPurchases(List<PurchaseDetails> purchases) async {
    for (final p in purchases) {
      if (p.productID != productId) continue;
      final signal = _restoreSignal;
      if (signal != null && !signal.isCompleted && p.status == PurchaseStatus.restored) {
        signal.complete();
        _restoreSignal = null;
      }
      await _handle(p);
    }
  }

  Future<void> _handle(PurchaseDetails p) async {
    switch (p.status) {
      case PurchaseStatus.pending:
        _setState(const PurchaseFlowState.pending());
      case PurchaseStatus.canceled:
        _setState(const PurchaseFlowState.cancelled());
      case PurchaseStatus.error:
        final err = p.error;
        _setState(PurchaseFlowState.error(_messageForPlayError(err?.code, err?.message)));
      case PurchaseStatus.purchased:
      case PurchaseStatus.restored:
        await _verifyAndComplete(p);
    }
  }

  Future<void> _verifyAndComplete(PurchaseDetails p) async {
    final token = p.verificationData.serverVerificationData;
    if (token.isEmpty) {
      _setState(const PurchaseFlowState.error('Google Play returned an incomplete purchase.'));
      return;
    }
    if (!_inFlight.add(token)) return;
    _setState(const PurchaseFlowState.verifying());
    try {
      if (_currentUid() == null) {
        // Keep the purchase un-acknowledged; it will be re-delivered and
        // verified after sign-in.
        _setState(const PurchaseFlowState.error(notSignedInMessage));
        return;
      }
      final PurchaseVerification result;
      try {
        result = await _verifier.verify(purchaseToken: token, productId: p.productID);
      } on PurchaseVerificationException catch (e) {
        _setState(PurchaseFlowState.error(e.userMessage));
        return;
      } catch (e, st) {
        AppLogger.warning('Verification failed unexpectedly.', e, st);
        _setState(const PurchaseFlowState.error('We couldn\'t verify the purchase yet. We\'ll retry automatically.'));
        return;
      }
      // The server confirmed the token with Google; only now finish it.
      if (p.pendingCompletePurchase) {
        try {
          await _store.completePurchase(p);
        } catch (e, st) {
          AppLogger.warning('completePurchase failed (server already acknowledged).', e, st);
        }
      }
      _setState(result.entitled
          ? const PurchaseFlowState.success()
          : PurchaseFlowState.error(_messageForInactiveStatus(result.status)));
    } finally {
      _inFlight.remove(token);
    }
  }

  static String _messageForInactiveStatus(String status) => switch (status) {
        'pending' => 'Your payment is still pending. Daylight Plus unlocks once Google Play confirms it.',
        'onHold' => 'Your subscription is on hold because of a payment problem. Fix it in Google Play to continue.',
        'paused' => 'Your subscription is paused. Resume it in Google Play to continue.',
        'expired' => 'This subscription has expired.',
        'revoked' => 'This subscription was refunded or revoked.',
        _ => 'No active Daylight Plus subscription was found.',
      };

  static String _messageForPlayError(String? code, String? message) {
    final text = '${code ?? ''} ${message ?? ''}';
    if (text.contains('itemAlreadyOwned') || text.contains('ITEM_ALREADY_OWNED')) {
      return 'You already have Daylight Plus on this Google account. Tap "Restore purchases".';
    }
    if (text.contains('serviceUnavailable') || text.contains('serviceDisconnected') || text.contains('network')) {
      return 'Google Play is unreachable. Check your connection and try again.';
    }
    if (text.contains('billingUnavailable') || text.contains('BILLING_UNAVAILABLE')) {
      return unavailableMessage;
    }
    if (text.contains('itemUnavailable') || text.contains('ITEM_UNAVAILABLE')) {
      return 'Daylight Plus isn\'t available in your country or for this account yet.';
    }
    if (text.contains('developerError') || text.contains('DEVELOPER_ERROR')) {
      return 'This build can\'t sell subscriptions. Install Daylight from Google Play to subscribe.';
    }
    return 'The purchase didn\'t go through. Please try again.';
  }

  @override
  void dispose() {
    _disposed = true;
    _subscription.cancel();
    _states.close();
  }
}
