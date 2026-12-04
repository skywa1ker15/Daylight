import 'package:daylight/app/routes.dart';
import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/core/utilities/formatting.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../application/notification_settings_controller.dart';
import 'widgets/reminder_time_sheet.dart';

/// Reminder settings (spec §11): OS permission, master switch, morning and
/// evening Daily Reset reminders with times, habit / routine reminders and
/// the Daylight Plus streak guard. Every change is persisted and the
/// notification schedule is rebuilt immediately.
class NotificationSettingsScreen extends ConsumerWidget {
  const NotificationSettingsScreen({super.key});

  NotificationSettingsController _controller(WidgetRef ref) => ref.read(notificationSettingsControllerProvider);

  Future<void> _run(BuildContext context, Future<void> Function() action) async {
    try {
      await action();
    } on ValidationException catch (e) {
      if (context.mounted) AppSnack.error(context, e.userMessage);
    } on PremiumRequiredException {
      if (context.mounted) await _offerUpgrade(context);
    } catch (e, st) {
      AppLogger.warning('Updating reminder settings failed.', e, st);
      if (context.mounted) AppSnack.error(context, 'Couldn\'t save that change. Please try again.');
    }
  }

  Future<void> _toggleMaster(BuildContext context, WidgetRef ref, bool on) async {
    if (on) Haptics.medium();
    try {
      final result = await _controller(ref).setEnabled(on);
      if (!context.mounted) return;
      switch (result) {
        case MasterToggleResult.enabled:
          AppSnack.success(context, 'Reminders are on');
        case MasterToggleResult.disabled:
          AppSnack.show(context, 'All reminders are off');
        case MasterToggleResult.permissionDenied:
          AppSnack.error(context, 'Notifications are blocked for Daylight. Allow them to turn reminders on.');
      }
    } catch (e, st) {
      AppLogger.warning('Toggling reminders failed.', e, st);
      if (context.mounted) AppSnack.error(context, 'Couldn\'t save that change. Please try again.');
    }
  }

  Future<void> _offerUpgrade(BuildContext context) async {
    final go = await confirm(
      context,
      title: 'Streak guard is a Plus feature',
      message: 'Get a single evening nudge at ${Formatting.minutesTo12h(kStreakGuardMinutes)} only when '
          'habits are still open — so a busy day never quietly breaks your streak.',
      confirmLabel: 'See Daylight Plus',
      cancelLabel: 'Not now',
      icon: Icons.local_fire_department_rounded,
    );
    if (go && context.mounted) context.push(Routes.premium);
  }

  Future<void> _pickTime(BuildContext context, WidgetRef ref, {required bool morning, required int current}) async {
    final picked = await showReminderTimeSheet(
      context,
      title: morning ? 'Morning reminder' : 'Daily Reset reminder',
      initialMinutes: current,
    );
    if (picked == null || picked == current || !context.mounted) return;
    await _run(context, () async {
      final c = _controller(ref);
      await (morning ? c.setMorningTime(picked) : c.setEveningTime(picked));
      if (context.mounted) AppSnack.success(context, 'Reminder set for ${Formatting.minutesTo12h(picked)}');
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(notificationSettingsProvider);
    final profile = ref.watch(profileProvider);
    final permission = ref.watch(notificationPermissionViewProvider);
    final premium = ref.watch(premiumProvider);

    return DaylightPage(
      title: 'Notifications',
      subtitle: 'Gentle reminders, only when you want them.',
      body: settings.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(Space.screen),
            child: EmptyState(
              icon: Icons.notifications_off_rounded,
              title: 'Couldn\'t load your reminder settings',
              message: 'Something went wrong reading your settings. Please try again.',
              actionLabel: 'Try again',
              onAction: () => ref.invalidate(notificationSettingsProvider),
            ),
          ),
        ),
        data: (s) {
          final morningMinutes = profile.value?.morningMinutes ?? 420;
          final eveningMinutes = profile.value?.eveningMinutes ?? 1260;
          final on = s.enabled;
          final c = _controller(ref);
          return ListView(
            padding: EdgeInsets.fromLTRB(Space.screen, Space.md, Space.screen, GlassNavBar.occupiedHeight(context)),
            children: [
              permission.maybeWhen(
                data: (p) => _PermissionCard(view: p),
                orElse: () => const SizedBox.shrink(),
              ),
              DaylightListGroup(
                header: 'Reminders',
                footer: on
                    ? 'Reminders follow your phone\'s time zone and are rescheduled automatically when '
                        'your habits or routines change.'
                    : 'While this is off, Daylight sends no notifications at all.',
                children: [
                  DaylightSwitchTile(
                    icon: Icons.notifications_active_rounded,
                    title: 'Allow reminders',
                    subtitle: on ? 'Daylight will remind you as set below' : 'Off — no notifications',
                    value: on,
                    onChanged: (v) => _toggleMaster(context, ref, v),
                  ),
                ],
              ),
              const SizedBox(height: Space.lg),
              DaylightListGroup(
                header: 'Daily',
                children: [
                  DaylightSwitchTile(
                    icon: Icons.wb_sunny_rounded,
                    title: 'Morning reminder',
                    subtitle: 'A calm look at today\'s plan',
                    value: s.morning,
                    onChanged: on ? (v) => _run(context, () => c.setMorning(v)) : null,
                  ),
                  DaylightListTile(
                    icon: Icons.schedule_rounded,
                    title: 'Morning time',
                    value: Formatting.minutesTo12h(morningMinutes),
                    enabled: on && s.morning,
                    onTap: on && s.morning
                        ? () => _pickTime(context, ref, morning: true, current: morningMinutes)
                        : null,
                  ),
                  DaylightSwitchTile(
                    icon: Icons.nights_stay_rounded,
                    title: 'Daily Reset reminder',
                    subtitle: 'Two minutes to reflect each evening',
                    value: s.evening,
                    onChanged: on ? (v) => _run(context, () => c.setEvening(v)) : null,
                  ),
                  DaylightListTile(
                    icon: Icons.schedule_rounded,
                    title: 'Evening time',
                    value: Formatting.minutesTo12h(eveningMinutes),
                    enabled: on && s.evening,
                    onTap: on && s.evening
                        ? () => _pickTime(context, ref, morning: false, current: eveningMinutes)
                        : null,
                  ),
                ],
              ),
              const SizedBox(height: Space.lg),
              DaylightListGroup(
                header: 'Habits & routines',
                footer: 'Set a reminder time on each habit or routine in its editor.',
                children: [
                  DaylightSwitchTile(
                    icon: Icons.check_circle_rounded,
                    title: 'Habit reminders',
                    subtitle: 'At the time set on each habit',
                    value: s.habits,
                    onChanged: on ? (v) => _run(context, () => c.setHabitReminders(v)) : null,
                  ),
                  DaylightSwitchTile(
                    icon: Icons.view_agenda_rounded,
                    title: 'Routine reminders',
                    subtitle: 'At the time set on each routine',
                    value: s.routines,
                    onChanged: on ? (v) => _run(context, () => c.setRoutineReminders(v)) : null,
                  ),
                ],
              ),
              const SizedBox(height: Space.lg),
              DaylightListGroup(
                header: 'Streak guard',
                footer: 'One nudge at ${Formatting.minutesTo12h(kStreakGuardMinutes)} only if habits are still '
                    'open today. It\'s cancelled automatically as soon as all of today\'s habits are done.',
                children: [
                  DaylightSwitchTile(
                    icon: Icons.local_fire_department_rounded,
                    title: 'Streak guard',
                    subtitle: premium ? 'Evening nudge for open habits' : 'Daylight Plus',
                    value: premium && s.streakGuard,
                    locked: !premium,
                    onLockedTap: () => _offerUpgrade(context),
                    onChanged: on ? (v) => _run(context, () => c.setStreakGuard(v)) : null,
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PermissionCard extends ConsumerStatefulWidget {
  const _PermissionCard({required this.view});
  final PermissionView view;

  @override
  ConsumerState<_PermissionCard> createState() => _PermissionCardState();
}

class _PermissionCardState extends ConsumerState<_PermissionCard> {
  bool _busy = false;

  Future<void> _request() async {
    Haptics.medium();
    setState(() => _busy = true);
    try {
      final granted = await ref.read(notificationPermissionViewProvider.notifier).request();
      if (!mounted) return;
      if (granted) {
        AppSnack.success(context, 'Notifications allowed');
      } else {
        AppSnack.show(context, 'Notifications are still off. You can allow them in system settings.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkAgain() async {
    Haptics.light();
    await ref.read(notificationPermissionViewProvider.notifier).refresh();
    if (!mounted) return;
    final view = ref.read(notificationPermissionViewProvider).value;
    if (view != null && view.status == NotificationPermission.granted) {
      AppSnack.success(context, 'Notifications allowed');
    } else {
      AppSnack.show(context, 'Notifications are still turned off for Daylight.');
    }
  }

  Future<void> _openSettings() async {
    Haptics.medium();
    final opened = await ref.read(openSystemNotificationSettingsProvider)();
    if (!opened && mounted) _showGuide();
  }

  void _showGuide() {
    Haptics.light();
    showGlassSheet<void>(
      context,
      title: 'Turn on notifications',
      builder: (sheetContext) {
        final dl = sheetContext.dl;
        const steps = [
          'Open your phone\'s Settings app.',
          'Tap Apps (or Apps & notifications), then Daylight.',
          'Tap Notifications and switch on "Allow notifications".',
          'Come back to Daylight — we\'ll pick it up automatically.',
        ];
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, step) in steps.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.md),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 12,
                      backgroundColor: dl.accentSoft,
                      child: Text('${i + 1}', style: AppText.label.copyWith(color: dl.accent)),
                    ),
                    const SizedBox(width: Space.md),
                    Expanded(child: Text(step, style: AppText.body.copyWith(color: dl.textPrimary))),
                  ],
                ),
              ),
            const SizedBox(height: Space.sm),
            DaylightButton(
              label: 'I\'ve turned them on',
              onPressed: () {
                Navigator.of(sheetContext).pop();
                _checkAgain();
              },
            ),
            const SizedBox(height: Space.sm),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final view = widget.view;
    if (view.status == NotificationPermission.unknown) return const SizedBox.shrink();
    if (view.status == NotificationPermission.granted) {
      return Padding(
        padding: const EdgeInsets.only(bottom: Space.lg),
        child: GlassCard(
          padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
          child: Row(
            children: [
              Icon(Icons.verified_rounded, color: dl.success, size: 22),
              const SizedBox(width: Space.md),
              Expanded(
                child: Text('Notifications are allowed on this device',
                    style: AppText.bodyStrong.copyWith(color: dl.textPrimary)),
              ),
            ],
          ),
        ),
      );
    }
    final settings = view.needsSystemSettings;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.lg),
      child: GlassCard(
        tint: dl.warning,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                TileIcon(icon: Icons.notifications_off_rounded, color: dl.warning),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Text(
                    settings ? 'Notifications are turned off for Daylight' : 'Notifications are blocked',
                    style: AppText.headline.copyWith(color: dl.textPrimary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.sm),
            Text(
              settings
                  ? 'Android won\'t ask again from inside the app. Turn notifications on for Daylight in '
                      'your phone\'s system settings to receive reminders.'
                  : 'Allow notifications so Daylight can send the reminders you choose. Nothing is sent '
                      'without your say-so.',
              style: AppText.body.copyWith(color: dl.textSecondary),
            ),
            const SizedBox(height: Space.md),
            if (settings) ...[
              DaylightButton(
                label: 'Open system settings',
                icon: Icons.settings_rounded,
                onPressed: _openSettings,
              ),
              const SizedBox(height: Space.sm),
              Row(
                children: [
                  Expanded(child: DaylightButton.secondary(label: 'How to turn them on', onPressed: _showGuide)),
                  const SizedBox(width: Space.sm),
                  Expanded(child: DaylightButton.secondary(label: 'Check again', onPressed: _checkAgain)),
                ],
              ),
            ] else
              DaylightButton(
                label: 'Allow notifications',
                icon: Icons.notifications_active_rounded,
                loading: _busy,
                onPressed: _busy ? null : _request,
              ),
          ],
        ),
      ),
    );
  }
}
