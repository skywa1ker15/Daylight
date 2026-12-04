import 'package:daylight/core/domain/limit_policy.dart';
import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

// ------------------------------------------------------------------ store

/// What Google Play reports for Daylight Plus right now.
///
/// [offer] is null either because billing is unavailable ([availability]
/// carries the reason) or because Play did not return the configured
/// product / base plan for this account or region.
class StoreSnapshot {
  const StoreSnapshot({required this.availability, this.offer});

  final BillingAvailability availability;
  final SubscriptionOffer? offer;

  bool get canPurchase => availability.isAvailable && offer != null;
}

/// Loads availability and the Play-provided offer. Every price, period and
/// trial shown on the premium screen comes from here — nothing is hard-coded.
final premiumStoreProvider = FutureProvider.autoDispose<StoreSnapshot>((ref) async {
  final billing = ref.watch(billingServiceProvider);
  final availability = await billing.availability();
  if (!availability.isAvailable) return StoreSnapshot(availability: availability);
  final offer = await billing.loadProducts();
  return StoreSnapshot(availability: availability, offer: offer);
});

// ---------------------------------------------------------- purchase flow

/// What the purchase banner on the premium screen should show.
enum PurchaseStage {
  idle,

  /// Play accepted the order but payment is not complete (e.g. cash/bank).
  pending,

  /// Our server is verifying the purchase token with Google.
  verifying,

  /// Server verified the purchase; waiting for the entitlement to arrive.
  unlocking,

  /// Entitlement is premium — celebrate.
  celebrating,
  cancelled,
  nothingToRestore,
  error,
}

class PurchaseView {
  const PurchaseView(this.stage, [this.message]);
  final PurchaseStage stage;
  final String? message;

  /// The subscribe / restore actions must wait while this is true.
  bool get busy => stage == PurchaseStage.pending || stage == PurchaseStage.verifying || stage == PurchaseStage.unlocking;

  /// Terminal states the user can dismiss.
  bool get dismissible =>
      stage == PurchaseStage.cancelled || stage == PurchaseStage.nothingToRestore || stage == PurchaseStage.error;
}

/// Maps the billing flow + the server entitlement to the UI stage.
///
/// A billing "success" alone never celebrates: the celebration appears only
/// once the server-written entitlement makes [premium] true.
PurchaseView describePurchase(PurchaseFlowState state, {required bool premium}) => switch (state) {
      PurchaseIdle() => const PurchaseView(PurchaseStage.idle),
      PurchasePending() => const PurchaseView(PurchaseStage.pending),
      PurchaseVerifying() => const PurchaseView(PurchaseStage.verifying),
      PurchaseSuccess() => PurchaseView(premium ? PurchaseStage.celebrating : PurchaseStage.unlocking),
      PurchaseCancelled() => const PurchaseView(PurchaseStage.cancelled),
      PurchaseNothingToRestore() => const PurchaseView(PurchaseStage.nothingToRestore),
      PurchaseError(:final message) => PurchaseView(PurchaseStage.error, message),
    };

/// Current purchase view (idle while the stream is loading).
final purchaseViewProvider = Provider<PurchaseView>((ref) {
  final state = ref.watch(purchaseFlowStateProvider).value ?? const PurchaseFlowState.idle();
  return describePurchase(state, premium: ref.watch(premiumProvider));
});

// ------------------------------------------------------------- plan status

enum PlanTone { free, active, warning, ended }

/// Human description of the user's plan from the server entitlement.
class PlanStatus {
  const PlanStatus({required this.title, required this.detail, required this.tone, required this.isPremium});
  final String title;
  final String detail;
  final PlanTone tone;
  final bool isPremium;
}

String formatPlanDate(DateTime d) => DateFormat.yMMMMd('en_US').format(d.toLocal());

PlanStatus describePlan(Entitlement e, DateTime now) {
  final premium = e.isPremiumAt(now);
  final expiry = e.expiryDate;
  final date = expiry == null ? null : formatPlanDate(expiry);
  if (premium) {
    return switch (e.status) {
      EntitlementStatus.canceled => PlanStatus(
          title: 'Daylight Plus',
          detail: 'Auto-renew is off. Your Plus access continues until $date.',
          tone: PlanTone.warning,
          isPremium: true,
        ),
      EntitlementStatus.inGracePeriod => PlanStatus(
          title: 'Daylight Plus',
          detail: 'Google Play couldn\'t take your last payment. Update your payment method '
              'before $date to keep Plus.',
          tone: PlanTone.warning,
          isPremium: true,
        ),
      _ => PlanStatus(
          title: 'Daylight Plus',
          detail: 'Active · renews on $date.',
          tone: PlanTone.active,
          isPremium: true,
        ),
    };
  }
  final ended = switch (e.status) {
    EntitlementStatus.expired ||
    EntitlementStatus.canceled ||
    EntitlementStatus.active ||
    EntitlementStatus.inGracePeriod =>
      date == null ? 'Your Daylight Plus subscription has ended.' : 'Your Daylight Plus subscription ended on $date.',
    EntitlementStatus.revoked => 'Your Daylight Plus subscription was refunded or revoked.',
    EntitlementStatus.onHold =>
      'Your subscription is on hold because of a payment problem. Fix it in Google Play to get Plus back.',
    EntitlementStatus.paused => 'Your subscription is paused. Resume it in Google Play whenever you\'re ready.',
    EntitlementStatus.pending => 'Your payment is still pending with Google Play. Plus unlocks once it\'s confirmed.',
    EntitlementStatus.none => null,
  };
  if (ended != null) {
    return PlanStatus(
      title: 'Free',
      detail: '$ended Your habits, routines and history are all still here.',
      tone: PlanTone.ended,
      isPremium: false,
    );
  }
  return const PlanStatus(
    title: 'Free',
    detail: 'Up to ${LimitPolicy.freeActiveHabits} active habits, '
        '${LimitPolicy.freeCustomRoutines} custom routines and 7-day insights.',
    tone: PlanTone.free,
    isPremium: false,
  );
}

final planStatusProvider = Provider<AsyncValue<PlanStatus>>((ref) {
  final now = ref.watch(clockProvider).now();
  ref.watch(premiumProvider); // re-evaluate at expiry
  return ref.watch(entitlementProvider).whenData((e) => describePlan(e, now));
});

// ---------------------------------------------------------------- actions

/// Opens an external URL (Play subscription centre); overridable in tests.
final subscriptionUrlLauncherProvider = Provider<Future<bool> Function(Uri)>(
  (ref) => (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);

enum PurchaseRequestOutcome {
  /// Handed to Google Play; progress arrives on the purchase flow stream.
  started,

  /// Purchases are verified server-side against an account — sign in first.
  needsSignIn,

  /// Another purchase is already pending / being verified.
  busy,
}

final premiumActionsProvider = Provider<PremiumActions>(PremiumActions.new);

/// Subscribe / restore / manage. Never grants premium itself: entitlement
/// only changes when the server-verified entitlement stream says so.
class PremiumActions {
  PremiumActions(this._ref);
  final Ref _ref;

  BillingService get _billing => _ref.read(billingServiceProvider);
  bool get isSignedIn => _ref.read(currentUserProvider) != null;

  Future<PurchaseRequestOutcome> subscribe(SubscriptionOffer offer) async {
    if (!isSignedIn) return PurchaseRequestOutcome.needsSignIn;
    if (_ref.read(purchaseViewProvider).busy) return PurchaseRequestOutcome.busy;
    await _billing.buy(offer);
    return PurchaseRequestOutcome.started;
  }

  Future<PurchaseRequestOutcome> restore() async {
    if (!isSignedIn) return PurchaseRequestOutcome.needsSignIn;
    if (_ref.read(purchaseViewProvider).busy) return PurchaseRequestOutcome.busy;
    await _billing.restore();
    return PurchaseRequestOutcome.started;
  }

  /// Opens Google Play's subscription centre. False when it couldn't open.
  Future<bool> manageSubscription() async {
    try {
      return await _ref.read(subscriptionUrlLauncherProvider)(_billing.manageSubscriptionUri);
    } catch (e, st) {
      AppLogger.warning('Opening subscription management failed.', e, st);
      return false;
    }
  }

  /// Clears a finished state (cancelled / error / nothing to restore / success).
  void dismiss() => _billing.acknowledgeState();

  void reloadOffer() => _ref.invalidate(premiumStoreProvider);
}
