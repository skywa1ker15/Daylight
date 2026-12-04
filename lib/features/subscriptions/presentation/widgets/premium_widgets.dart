import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/premium_controller.dart';

/// One Daylight Plus benefit.
class PremiumBenefit {
  const PremiumBenefit(this.icon, this.title, this.detail);
  final IconData icon;
  final String title;
  final String detail;
}

const List<PremiumBenefit> kPremiumBenefits = [
  PremiumBenefit(Icons.all_inclusive_rounded, 'Unlimited habits', 'Track everything that matters, with no cap.'),
  PremiumBenefit(Icons.view_agenda_rounded, 'Unlimited custom routines', 'Build as many routines as your days need.'),
  PremiumBenefit(Icons.insights_rounded, 'Advanced analytics', 'Trends, comparisons and weekday patterns.'),
  PremiumBenefit(Icons.history_rounded, 'Extended progress history', 'See 30, 90 and 365 days of progress.'),
  PremiumBenefit(Icons.palette_rounded, 'Custom accent colours', 'Make Daylight feel like yours.'),
  PremiumBenefit(Icons.local_fire_department_rounded, 'Streak guard reminder',
      'An evening nudge only when habits are still open.'),
  PremiumBenefit(Icons.ios_share_rounded, 'Exportable progress reports', 'Download your progress as a CSV report.'),
  PremiumBenefit(Icons.cloud_done_rounded, 'Cloud backup & sync', 'Your data, safely backed up across devices.'),
];

/// Soft glowing sun badge used by the hero.
class PlusGlyph extends StatelessWidget {
  const PlusGlyph({super.key, this.size = 72, this.icon = Icons.wb_sunny_rounded});
  final double size;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: PremiumBadge.gradient,
        boxShadow: [
          BoxShadow(color: const Color(0xFFE8912D).withValues(alpha: 0.35), blurRadius: 28, spreadRadius: 2),
        ],
      ),
      child: Icon(icon, size: size * 0.5, color: const Color(0xFF2A1A05)),
    );
  }
}

class PremiumHero extends StatelessWidget {
  const PremiumHero({super.key, required this.isPremium});
  final bool isPremium;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return GlassCard(
      blur: true,
      padding: const EdgeInsets.fromLTRB(Space.xl, Space.xxl, Space.xl, Space.xl),
      child: Column(
        children: [
          const PlusGlyph(),
          const SizedBox(height: Space.lg),
          const PremiumBadge(label: 'Daylight Plus'),
          const SizedBox(height: Space.md),
          Text(
            isPremium ? 'You have the full Daylight' : 'Make every day count',
            textAlign: TextAlign.center,
            style: AppText.title.copyWith(color: dl.textPrimary),
          ),
          const SizedBox(height: Space.sm),
          Text(
            isPremium
                ? 'Thank you for supporting Daylight. Every Plus feature is unlocked.'
                : 'No limits, deeper insights and your progress safely backed up — '
                    'a calmer, more complete way to plan your days.',
            textAlign: TextAlign.center,
            style: AppText.body.copyWith(color: dl.textSecondary),
          ),
        ],
      ),
    );
  }
}

class BenefitList extends StatelessWidget {
  const BenefitList({super.key, required this.unlocked});
  final bool unlocked;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
      child: Column(
        children: [
          for (final (i, b) in kPremiumBenefits.indexed) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: dl.divider),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.md),
              child: Row(
                children: [
                  TileIcon(icon: b.icon, color: dl.accent),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(b.title, style: AppText.bodyStrong.copyWith(color: dl.textPrimary)),
                        const SizedBox(height: 2),
                        Text(b.detail, style: AppText.caption.copyWith(color: dl.textSecondary)),
                      ],
                    ),
                  ),
                  if (unlocked) ...[
                    const SizedBox(width: Space.sm),
                    Icon(Icons.check_circle_rounded, size: 20, color: dl.success, semanticLabel: 'Included'),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class PlanStatusCard extends StatelessWidget {
  const PlanStatusCard({super.key, required this.status});
  final PlanStatus status;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final color = switch (status.tone) {
      PlanTone.active => dl.success,
      PlanTone.warning => dl.warning,
      PlanTone.ended => dl.warning,
      PlanTone.free => dl.textSecondary,
    };
    return GlassCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TileIcon(
            icon: status.isPremium ? Icons.workspace_premium_rounded : Icons.person_rounded,
            color: status.isPremium ? dl.accent : dl.textSecondary,
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('CURRENT PLAN', style: AppText.overline.copyWith(color: dl.textTertiary)),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Flexible(child: Text(status.title, style: AppText.headline.copyWith(color: dl.textPrimary))),
                    if (status.isPremium) ...[const SizedBox(width: Space.sm), const PremiumBadge(compact: true)],
                  ],
                ),
                const SizedBox(height: Space.xs),
                Text(status.detail, style: AppText.caption.copyWith(color: color)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Price card built only from the Play-provided [offer].
class OfferCard extends StatelessWidget {
  const OfferCard({super.key, required this.offer});
  final SubscriptionOffer offer;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final trial = offer.freeTrial;
    final intro = offer.introductoryPrice;
    return GlassCard(
      borderColor: dl.accent.withValues(alpha: 0.5),
      tint: dl.accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'DAYLIGHT PLUS',
                  overflow: TextOverflow.ellipsis,
                  style: AppText.overline.copyWith(color: dl.textTertiary),
                ),
              ),
              if (trial != null) _Pill(text: '${trial.period.label} free', color: dl.success),
            ],
          ),
          const SizedBox(height: Space.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(offer.formattedPrice, style: AppText.display.copyWith(color: dl.textPrimary)),
              ),
              const SizedBox(width: Space.xs),
              Text('/ ${offer.billingPeriod.label}', style: AppText.body.copyWith(color: dl.textSecondary)),
            ],
          ),
          const SizedBox(height: Space.xs),
          Text(
            'Billed ${offer.billingPeriod.adverb} through Google Play. Cancel anytime.',
            style: AppText.caption.copyWith(color: dl.textSecondary),
          ),
          if (trial != null) ...[
            const SizedBox(height: Space.md),
            _InfoLine(
              icon: Icons.card_giftcard_rounded,
              text: 'Free for ${trial.period.label}, then ${offer.priceLabel}. '
                  'Cancel before the trial ends and you won\'t be charged.',
            ),
          ],
          if (intro != null) ...[
            const SizedBox(height: Space.md),
            _InfoLine(
              icon: Icons.sell_rounded,
              text: 'Introductory price: ${intro.formattedPrice} / ${intro.period.label}'
                  '${intro.cycles > 1 ? ' for ${intro.cycles} periods' : ''}, then ${offer.priceLabel}.',
            ),
          ],
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(Radii.pill),
        ),
        child: Text(text, style: AppText.label.copyWith(color: color)),
      );
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: dl.accent),
        const SizedBox(width: Space.sm),
        Expanded(child: Text(text, style: AppText.caption.copyWith(color: dl.textPrimary))),
      ],
    );
  }
}

/// Explanatory card for states where nothing can be bought.
class StoreNoticeCard extends StatelessWidget {
  const StoreNoticeCard({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.color,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              TileIcon(icon: icon, color: color ?? dl.textSecondary),
              const SizedBox(width: Space.md),
              Expanded(child: Text(title, style: AppText.headline.copyWith(color: dl.textPrimary))),
            ],
          ),
          const SizedBox(height: Space.sm),
          Text(message, style: AppText.body.copyWith(color: dl.textSecondary)),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: Space.md),
            Align(
              alignment: Alignment.centerLeft,
              child: DaylightButton.secondary(label: actionLabel!, onPressed: onAction, expand: false),
            ),
          ],
        ],
      ),
    );
  }
}

/// Banner for the current purchase flow stage.
class PurchaseStatusBanner extends StatelessWidget {
  const PurchaseStatusBanner({super.key, required this.view, required this.onDismiss});
  final PurchaseView view;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final m = Motion.of(context);
    final Widget child = switch (view.stage) {
      PurchaseStage.idle => const SizedBox.shrink(key: ValueKey('idle')),
      PurchaseStage.celebrating => const _Celebration(key: ValueKey('celebrate')),
      PurchaseStage.pending => _BannerCard(
          key: const ValueKey('pending'),
          leading: Icon(Icons.hourglass_top_rounded, color: dl.warning),
          title: 'Purchase pending',
          message: 'Google Play is waiting for your payment to complete. Daylight Plus unlocks '
              'automatically once it\'s confirmed — you can safely leave this screen.',
        ),
      PurchaseStage.verifying => _BannerCard(
          key: const ValueKey('verifying'),
          leading: _spinner(dl),
          title: 'Verifying your purchase',
          message: 'Confirming your subscription securely with Google Play. This only takes a moment.',
        ),
      PurchaseStage.unlocking => _BannerCard(
          key: const ValueKey('unlocking'),
          leading: _spinner(dl),
          title: 'Purchase confirmed',
          message: 'Unlocking Daylight Plus on your account…',
        ),
      PurchaseStage.cancelled => _BannerCard(
          key: const ValueKey('cancelled'),
          leading: Icon(Icons.info_rounded, color: dl.textSecondary),
          title: 'Purchase cancelled',
          message: 'No worries — you haven\'t been charged.',
          onDismiss: onDismiss,
        ),
      PurchaseStage.nothingToRestore => _BannerCard(
          key: const ValueKey('nothing'),
          leading: Icon(Icons.search_off_rounded, color: dl.textSecondary),
          title: 'Nothing to restore',
          message: 'We couldn\'t find a Daylight Plus purchase on this Google account.',
          onDismiss: onDismiss,
        ),
      PurchaseStage.error => _BannerCard(
          key: const ValueKey('error'),
          leading: Icon(Icons.error_rounded, color: dl.danger),
          title: 'Something went wrong',
          message: view.message ?? 'The purchase couldn\'t be completed.',
          onDismiss: onDismiss,
        ),
    };
    return AnimatedSize(
      duration: m.medium,
      curve: Motion.standard,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(duration: m.medium, child: child),
    );
  }

  static Widget _spinner(DaylightTheme dl) => SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(strokeWidth: 2.4, color: dl.accent),
      );
}

class _BannerCard extends StatelessWidget {
  const _BannerCard({super.key, required this.leading, required this.title, required this.message, this.onDismiss});
  final Widget leading;
  final String title;
  final String message;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: GlassCard(
        child: Semantics(
          liveRegion: true,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(padding: const EdgeInsets.only(top: 2), child: leading),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppText.bodyStrong.copyWith(color: dl.textPrimary)),
                    const SizedBox(height: 2),
                    Text(message, style: AppText.caption.copyWith(color: dl.textSecondary)),
                  ],
                ),
              ),
              if (onDismiss != null)
                DaylightIconButton(icon: Icons.close_rounded, tooltip: 'Dismiss', size: 32, onPressed: onDismiss),
            ],
          ),
        ),
      ),
    );
  }
}

class _Celebration extends StatelessWidget {
  const _Celebration({super.key});

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final m = Motion.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: GlassCard(
        blur: true,
        tint: dl.success,
        child: Semantics(
          liveRegion: true,
          child: Column(
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.6, end: 1),
                duration: m.emphasized,
                curve: Motion.spring,
                builder: (context, v, child) => Transform.scale(scale: v, child: child),
                child: const PlusGlyph(size: 64, icon: Icons.celebration_rounded),
              ),
              const SizedBox(height: Space.md),
              Text('Welcome to Daylight Plus', style: AppText.title.copyWith(color: dl.textPrimary)),
              const SizedBox(height: Space.xs),
              Text(
                'Everything is unlocked. Enjoy unlimited habits, routines and deeper insights.',
                textAlign: TextAlign.center,
                style: AppText.body.copyWith(color: dl.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
