import 'package:daylight/app/routes.dart';
import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../application/premium_controller.dart';
import 'widgets/premium_widgets.dart';

/// Daylight Plus upgrade / plan screen (spec §13).
///
/// Prices, billing period and trials come only from Google Play
/// ([premiumStoreProvider]). Tapping Subscribe never unlocks anything: Plus
/// is unlocked only when the server-verified entitlement says so.
class PremiumScreen extends ConsumerStatefulWidget {
  const PremiumScreen({super.key});

  @override
  ConsumerState<PremiumScreen> createState() => _PremiumScreenState();
}

class _PremiumScreenState extends ConsumerState<PremiumScreen> {
  bool _restoring = false;
  bool _starting = false;

  PremiumActions get _actions => ref.read(premiumActionsProvider);

  Future<void> _subscribe(SubscriptionOffer offer) async {
    Haptics.medium();
    if (!_actions.isSignedIn) return _promptSignIn(forRestore: false);
    setState(() => _starting = true);
    try {
      final outcome = await _actions.subscribe(offer);
      if (!mounted) return;
      if (outcome == PurchaseRequestOutcome.needsSignIn) await _promptSignIn(forRestore: false);
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _restore() async {
    Haptics.light();
    if (!_actions.isSignedIn) return _promptSignIn(forRestore: true);
    setState(() => _restoring = true);
    try {
      final outcome = await _actions.restore();
      if (!mounted) return;
      if (outcome == PurchaseRequestOutcome.needsSignIn) await _promptSignIn(forRestore: true);
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  Future<void> _manage() async {
    Haptics.light();
    final ok = await _actions.manageSubscription();
    if (!ok && mounted) AppSnack.error(context, 'Couldn\'t open Google Play. Open Play Store › Subscriptions instead.');
  }

  Future<void> _promptSignIn({required bool forRestore}) async {
    final go = await confirm(
      context,
      title: 'Sign in to continue',
      message: forRestore
          ? 'Purchases are restored to your Daylight account, so Plus follows you to every device. '
              'Sign in or create a free account first.'
          : 'Daylight Plus is verified securely on our server and linked to your account, so it follows '
              'you to every device. Sign in or create a free account to subscribe.',
      confirmLabel: 'Sign in',
      cancelLabel: 'Not now',
      icon: Icons.person_rounded,
    );
    if (go && mounted) context.push(Routes.auth);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<PurchaseView>(purchaseViewProvider, (prev, next) {
      if (next.stage == PurchaseStage.celebrating && prev?.stage != PurchaseStage.celebrating) Haptics.success();
      if (next.stage == PurchaseStage.error && prev?.stage != PurchaseStage.error) Haptics.warning();
    });

    final dl = context.dl;
    final premium = ref.watch(premiumProvider);
    final signedIn = ref.watch(currentUserProvider) != null;
    final view = ref.watch(purchaseViewProvider);
    final plan = ref.watch(planStatusProvider);
    final store = premium ? null : ref.watch(premiumStoreProvider);
    final offer = store?.value?.offer;
    final bottomInset = GlassNavBar.occupiedHeight(context);

    return DaylightPage(
      title: 'Daylight Plus',
      body: ListView(
        padding: EdgeInsets.fromLTRB(Space.screen, Space.sm, Space.screen, bottomInset),
        children: [
          PurchaseStatusBanner(view: view, onDismiss: _actions.dismiss),
          if (view.stage != PurchaseStage.celebrating) PremiumHero(isPremium: premium),
          const SizedBox(height: Space.lg),
          plan.when(
            data: (s) => PlanStatusCard(status: s),
            loading: () => const SizedBox(height: 72, child: Center(child: CircularProgressIndicator())),
            error: (_, _) => const StoreNoticeCard(
              icon: Icons.cloud_off_rounded,
              title: 'Plan status unavailable',
              message: 'We couldn\'t check your plan right now. Your free features keep working.',
            ),
          ),
          if (!premium) ...[
            const SectionHeader(title: 'Your price'),
            _OfferSection(store: store!, signedIn: signedIn, onRetry: _actions.reloadOffer),
          ],
          SectionHeader(title: premium ? 'Included in your plan' : 'Everything in Plus'),
          BenefitList(unlocked: premium),
          const SizedBox(height: Space.lg),
          DaylightListGroup(
            header: 'Subscription',
            children: [
              DaylightListTile(
                icon: Icons.restore_rounded,
                title: 'Restore purchases',
                subtitle: 'Already subscribed on this Google account?',
                trailing: _restoring
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: dl.accent),
                      )
                    : null,
                onTap: _restoring || view.busy ? null : _restore,
              ),
              DaylightListTile(
                icon: Icons.open_in_new_rounded,
                title: 'Manage subscription',
                subtitle: 'Change or cancel in Google Play',
                onTap: _manage,
              ),
            ],
          ),
          const SizedBox(height: Space.lg),
          DaylightListGroup(
            header: 'Legal',
            footer: offer == null
                ? null
                : 'Payment is charged to your Google Play account. The subscription renews automatically '
                    'unless cancelled at least 24 hours before the end of the current period. Manage or '
                    'cancel anytime in Google Play. If Plus ends, nothing is deleted.',
            children: [
              DaylightListTile(
                icon: Icons.description_rounded,
                title: 'Terms of Service',
                onTap: () => context.push(Routes.terms),
              ),
              DaylightListTile(
                icon: Icons.privacy_tip_rounded,
                title: 'Privacy Policy',
                onTap: () => context.push(Routes.privacy),
              ),
            ],
          ),
        ],
      ),
      bottom: premium ? null : _subscribeButton(offer, signedIn, view),
    );
  }

  Widget? _subscribeButton(SubscriptionOffer? offer, bool signedIn, PurchaseView view) {
    if (offer == null) return null;
    if (!signedIn) {
      return DaylightButton(
        label: 'Sign in to subscribe',
        icon: Icons.person_rounded,
        onPressed: () {
          Haptics.light();
          context.push(Routes.auth);
        },
      );
    }
    final label = offer.hasFreeTrial ? 'Start ${offer.freeTrial!.period.label} free trial' : 'Subscribe · ${offer.priceLabel}';
    return DaylightButton(
      label: label,
      icon: Icons.workspace_premium_rounded,
      loading: _starting || view.stage == PurchaseStage.verifying || view.stage == PurchaseStage.unlocking,
      onPressed: view.busy || _starting ? null : () => _subscribe(offer),
    );
  }
}

class _OfferSection extends StatelessWidget {
  const _OfferSection({required this.store, required this.signedIn, required this.onRetry});
  final AsyncValue<StoreSnapshot> store;
  final bool signedIn;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return store.when(
      loading: () => GlassCard(
        child: Row(
          children: [
            SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: dl.accent)),
            const SizedBox(width: Space.md),
            Expanded(
              child: Text('Loading prices from Google Play…', style: AppText.body.copyWith(color: dl.textSecondary)),
            ),
          ],
        ),
      ),
      error: (_, _) => StoreNoticeCard(
        icon: Icons.cloud_off_rounded,
        title: 'Couldn\'t reach Google Play',
        message: 'Check your connection and try again. Your free features keep working.',
        actionLabel: 'Try again',
        onAction: onRetry,
        color: dl.warning,
      ),
      data: (snapshot) {
        final offer = snapshot.offer;
        if (!snapshot.availability.isAvailable) {
          return StoreNoticeCard(
            icon: Icons.storefront_rounded,
            title: 'Subscriptions are not available in this build or region',
            message: '${snapshot.availability.reason ?? 'Google Play Billing isn\'t available.'} '
                'Daylight Plus is sold only through Google Play: prices and purchases appear here once '
                'this build is installed from Play with the subscription product configured in the Play '
                'Console. Nothing has been charged, and every free feature keeps working.',
            actionLabel: 'Check again',
            onAction: onRetry,
          );
        }
        if (offer == null) {
          return StoreNoticeCard(
            icon: Icons.storefront_rounded,
            title: 'Subscriptions are not available in this build or region',
            message: 'Google Play didn\'t return a Daylight Plus plan for your account or country. '
                'This usually means the subscription isn\'t configured or published in the Play Console '
                'for this region yet. Every free feature keeps working.',
            actionLabel: 'Check again',
            onAction: onRetry,
          );
        }
        return Column(
          children: [
            OfferCard(offer: offer),
            if (!signedIn) ...[
              const SizedBox(height: Space.md),
              const StoreNoticeCard(
                icon: Icons.verified_user_rounded,
                title: 'An account is needed to subscribe',
                message: 'Purchases are verified securely on our server and linked to your account, so '
                    'Daylight Plus follows you to new devices. Your guest data comes with you when you sign in.',
              ),
            ],
          ],
        );
      },
    );
  }
}
