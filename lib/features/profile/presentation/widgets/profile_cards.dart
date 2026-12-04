import 'package:daylight/app/routes.dart';
import 'package:daylight/core/domain/limit_policy.dart';
import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/core/sync/sync_status.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/features/settings/application/settings_controller.dart';
import 'package:daylight/features/settings/application/settings_format.dart';
import 'package:daylight/features/settings/application/settings_providers.dart';
import 'package:daylight/features/settings/presentation/widgets/settings_widgets.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/profile_controller.dart';

// ------------------------------------------------------------------ header

/// Avatar, name (editable) and account line.
class ProfileHeader extends ConsumerWidget {
  const ProfileHeader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dl = context.dl;
    final profile = ref.watch(profileProvider);
    final user = ref.watch(currentUserProvider);
    final name = profile.value?.displayName ?? user?.displayName;
    final email = user?.email;
    final initials = SettingsFormat.initials(name, email);

    if (profile.hasError && !profile.hasValue) {
      return SettingsErrorCard(
        message: 'We couldn\'t load your profile.',
        onRetry: () => ref.invalidate(profileProvider),
      );
    }

    return GlassCard(
      blur: true,
      padding: const EdgeInsets.all(Space.xl),
      child: Row(
        children: [
          _Avatar(initials: initials),
          const SizedBox(width: Space.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (name == null || name.isEmpty) ? 'Add your name' : name,
                  style: AppText.title.copyWith(
                    color: (name == null || name.isEmpty) ? dl.textSecondary : dl.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: Space.xs),
                Row(
                  children: [
                    Icon(
                      email != null ? Icons.alternate_email_rounded : Icons.smartphone_rounded,
                      size: 14,
                      color: dl.textTertiary,
                    ),
                    const SizedBox(width: Space.xs),
                    Expanded(
                      child: Text(
                        email ?? 'Guest — data stays on this device',
                        style: AppText.caption.copyWith(color: dl.textSecondary),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          DaylightIconButton(
            icon: Icons.edit_rounded,
            tooltip: 'Edit name',
            filled: true,
            onPressed: profile.hasValue ? () => showEditNameSheet(context, name ?? '') : null,
          ),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.initials});

  final String initials;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return ExcludeSemantics(
      child: Container(
        width: 64,
        height: 64,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: GlassStyle.fill(dl, strong: true, tint: dl.accent),
          border: GlassStyle.border(dl),
          boxShadow: [BoxShadow(color: dl.accent.withValues(alpha: 0.2), blurRadius: 24)],
        ),
        alignment: Alignment.center,
        child: ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) => dl.accentGradient.createShader(bounds),
          child: initials.isEmpty
              ? const Icon(Icons.person_rounded, size: 30, color: Color(0xFFFFFFFF))
              : Text(initials, style: AppText.title.copyWith(color: const Color(0xFFFFFFFF), fontSize: 22)),
        ),
      ),
    );
  }
}

/// Edits the display name in a glass sheet.
Future<void> showEditNameSheet(BuildContext context, String current) async {
  final saved = await showGlassSheet<bool>(
    context,
    title: 'Your name',
    builder: (_) => _EditNameSheet(initial: current),
  );
  if (saved == true && context.mounted) AppSnack.success(context, 'Name updated');
}

class _EditNameSheet extends ConsumerStatefulWidget {
  const _EditNameSheet({required this.initial});

  final String initial;

  @override
  ConsumerState<_EditNameSheet> createState() => _EditNameSheetState();
}

class _EditNameSheetState extends ConsumerState<_EditNameSheet> {
  late final TextEditingController _controller = TextEditingController(text: widget.initial);
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(profileControllerProvider).rename(_controller.text);
      Haptics.success();
      if (mounted) Navigator.of(context).pop(true);
    } on ValidationException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.userMessage;
        });
      }
    } catch (e, st) {
      AppLogger.error('Saving the display name failed.', e, st);
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'We couldn\'t save your name. Please try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Shown on your Today greeting. Leave it empty to stay anonymous.',
          style: AppText.body.copyWith(color: dl.textSecondary),
        ),
        const SizedBox(height: Space.lg),
        DaylightTextField(
          controller: _controller,
          label: 'Display name',
          hint: 'e.g. Sam',
          autofocus: true,
          maxLength: ProfileController.maxNameLength,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.name],
          errorText: _error,
          enabled: !_saving,
          onSubmitted: (_) => _save(),
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
        ),
        const SizedBox(height: Space.lg),
        DaylightButton(label: 'Save', loading: _saving, onPressed: _saving ? null : _save),
      ],
    );
  }
}

// -------------------------------------------------------------------- plan

/// Free / Daylight Plus summary → premium screen.
class PlanCard extends ConsumerWidget {
  const PlanCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dl = context.dl;
    final entitlement = ref.watch(entitlementProvider);
    final premium = ref.watch(premiumProvider);
    final e = entitlement.value ?? Entitlement.free;
    final expiry = e.expiryDate;

    final String title;
    final String detail;
    if (entitlement.isLoading && !entitlement.hasValue) {
      title = 'Your plan';
      detail = 'Checking your subscription…';
    } else if (premium) {
      title = 'Daylight Plus';
      detail = switch (e.status) {
        EntitlementStatus.canceled when expiry != null => 'Ends ${SettingsFormat.date(expiry)}. You can resubscribe anytime.',
        EntitlementStatus.inGracePeriod => 'Payment issue — update your payment method in Google Play to keep Plus.',
        _ when expiry != null => 'Active · renews ${SettingsFormat.date(expiry)}',
        _ => 'Active',
      };
    } else {
      title = 'Free plan';
      detail = switch (e.status) {
        EntitlementStatus.onHold => 'Your Plus subscription is on hold. Update your payment method in Google Play.',
        EntitlementStatus.paused => 'Your Plus subscription is paused in Google Play.',
        EntitlementStatus.pending => 'Your purchase is pending in Google Play.',
        _ => 'Up to ${LimitPolicy.freeActiveHabits} habits and ${LimitPolicy.freeCustomRoutines} custom routines. '
            'Plus adds unlimited habits, deeper insights and cloud backup.',
      };
    }

    return GlassCard(
      tint: dl.accent,
      borderColor: premium ? dl.accent.withValues(alpha: 0.5) : null,
      semanticLabel: '$title. $detail',
      onTap: () => context.push(Routes.premium),
      child: Row(
        children: [
          TileIcon(icon: premium ? Icons.workspace_premium_rounded : Icons.wb_sunny_rounded, size: 44),
          const SizedBox(width: Space.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(child: Text(title, style: AppText.headline.copyWith(color: dl.textPrimary))),
                    if (premium) ...[const SizedBox(width: Space.sm), const PremiumBadge(compact: true)],
                  ],
                ),
                const SizedBox(height: Space.xs),
                Text(detail, style: AppText.caption.copyWith(color: dl.textSecondary)),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          if (!premium && !(entitlement.isLoading && !entitlement.hasValue))
            Container(
              padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(Radii.pill),
                gradient: dl.accentGradient,
              ),
              child: Text('Upgrade', style: AppText.label.copyWith(color: const Color(0xFFFFFFFF), fontSize: 13)),
            )
          else
            Icon(Icons.chevron_right_rounded, color: dl.textTertiary),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------------- sync

/// Cloud backup state with an honest explanation and "Sync now".
class SyncStatusCard extends ConsumerStatefulWidget {
  const SyncStatusCard({super.key});

  @override
  ConsumerState<SyncStatusCard> createState() => _SyncStatusCardState();
}

class _SyncStatusCardState extends ConsumerState<SyncStatusCard> {
  bool _running = false;

  Future<void> _syncNow() async {
    if (_running) return;
    setState(() => _running = true);
    Haptics.light();
    try {
      final status = await ref.read(settingsControllerProvider).syncNow();
      if (!mounted) return;
      switch (status) {
        case SyncIdle():
          Haptics.success();
          AppSnack.success(context, 'Everything is backed up.');
        case SyncOffline():
          AppSnack.show(context, 'You\'re offline. We\'ll sync when you\'re back online.');
        case SyncError(:final message):
          AppSnack.error(context, message);
        case SyncDisabled(:final reason):
          AppSnack.show(context, reason);
        case SyncSyncing():
          break;
      }
    } catch (e, st) {
      AppLogger.warning('Manual sync failed.', e, st);
      if (mounted) AppSnack.error(context, 'Sync didn\'t complete. Please try again.');
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final reason = ref.watch(cloudSyncUnavailableReasonProvider);
    final status = ref.watch(syncStatusProvider);
    final lastSync = ref.watch(lastSyncAtProvider).value;
    final now = ref.watch(clockProvider).now();
    final user = ref.watch(currentUserProvider);
    final cloudConfigured = ref.watch(cloudStatusProvider).isConfigured;

    final IconData icon;
    final Color iconColor;
    final String title;
    final String detail;
    Widget? action;

    if (reason != null) {
      icon = Icons.cloud_off_rounded;
      iconColor = dl.textTertiary;
      title = 'Cloud backup is off';
      detail = reason;
      if (cloudConfigured && user == null) {
        action = DaylightButton.ghost(
          label: 'Sign in',
          size: DaylightButtonSize.compact,
          onPressed: () => context.push(Routes.auth),
        );
      } else if (cloudConfigured) {
        action = DaylightButton.ghost(
          label: 'See Plus',
          size: DaylightButtonSize.compact,
          onPressed: () => context.push(Routes.premium),
        );
      }
    } else {
      final s = status.value;
      final syncing = _running || s is SyncSyncing;
      final last = lastSync == null ? 'Not synced yet' : 'Last synced ${SettingsFormat.relative(lastSync, now)}';
      switch (s) {
        case SyncOffline():
          icon = Icons.cloud_queue_rounded;
          iconColor = dl.warning;
          title = 'Waiting for connection';
          detail = 'Changes will sync when you\'re back online. $last.';
        case SyncError(:final message):
          icon = Icons.sync_problem_rounded;
          iconColor = dl.danger;
          title = 'Sync needs attention';
          detail = message;
        case SyncDisabled(:final reason):
          icon = Icons.cloud_off_rounded;
          iconColor = dl.textTertiary;
          title = 'Cloud backup is off';
          detail = reason;
        case _ when syncing:
          icon = Icons.cloud_sync_rounded;
          iconColor = dl.accent;
          title = 'Syncing…';
          detail = last;
        case _:
          icon = Icons.cloud_done_rounded;
          iconColor = dl.success;
          title = 'Backed up';
          detail = last;
      }
      if (s is! SyncDisabled) {
        action = DaylightButton.ghost(
          label: 'Sync now',
          size: DaylightButtonSize.compact,
          loading: syncing,
          onPressed: syncing ? null : _syncNow,
        );
      }
    }

    return GlassCard(
      child: Row(
        children: [
          TileIcon(icon: icon, color: iconColor),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.bodyStrong.copyWith(color: dl.textPrimary)),
                const SizedBox(height: 2),
                Text(detail, style: AppText.caption.copyWith(color: dl.textSecondary)),
              ],
            ),
          ),
          if (action != null) ...[const SizedBox(width: Space.sm), action],
        ],
      ),
    );
  }
}
