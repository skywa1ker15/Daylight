import 'package:daylight/app/routes.dart';
import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../application/settings_controller.dart';
import 'widgets/settings_widgets.dart';

/// Export, consent and on-device deletion, with an honest summary of where
/// data lives.
class DataPrivacyScreen extends ConsumerStatefulWidget {
  const DataPrivacyScreen({super.key});

  @override
  ConsumerState<DataPrivacyScreen> createState() => _DataPrivacyScreenState();
}

class _DataPrivacyScreenState extends ConsumerState<DataPrivacyScreen> {
  bool _exporting = false;
  bool _wiping = false;

  Future<void> _export() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    Haptics.light();
    try {
      final outcome = await ref.read(settingsControllerProvider).exportAllData();
      if (!mounted) return;
      if (outcome == ExportOutcome.shared) {
        Haptics.success();
        AppSnack.success(context, 'Your data export is ready.');
      } else {
        AppSnack.show(context, 'Export created. Sharing was cancelled.');
      }
    } on ExportException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } catch (e, st) {
      AppLogger.error('Data export failed.', e, st);
      if (mounted) AppSnack.error(context, 'We couldn\'t create the export. Please try again.');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _setConsent(bool analytics, bool value) async {
    Haptics.selection();
    final controller = ref.read(settingsControllerProvider);
    try {
      if (analytics) {
        await controller.setAnalyticsConsent(value);
      } else {
        await controller.setCrashReportsConsent(value);
      }
    } catch (e, st) {
      AppLogger.error('Saving consent failed.', e, st);
      if (mounted) AppSnack.error(context, 'We couldn\'t save that setting. Please try again.');
    }
  }

  Future<void> _wipe() async {
    final first = await confirm(
      context,
      title: 'Delete all data on this device?',
      message: 'This permanently removes your habits, routines, tasks, reflections and settings from this '
          'phone and cancels your reminders. Export your data first if you want a copy.',
      confirmLabel: 'Continue',
      destructive: true,
      icon: Icons.delete_forever_rounded,
    );
    if (!first || !mounted) return;
    final signedIn = ref.read(currentUserProvider) != null;
    final second = await confirm(
      context,
      title: 'This can\'t be undone',
      message: 'Everything stored on this device will be erased and Daylight will start fresh.'
          '${signedIn ? ' You\'ll also be signed out here; your account and its cloud backup are not affected.' : ''}',
      confirmLabel: 'Delete everything',
      destructive: true,
      icon: Icons.warning_amber_rounded,
    );
    if (!second || !mounted) return;
    setState(() => _wiping = true);
    try {
      await ref.read(settingsControllerProvider).wipeDevice();
      if (!mounted) return;
      Haptics.success();
      AppSnack.show(context, 'All data on this device was deleted.');
      context.go(Routes.onboarding);
    } catch (e, st) {
      AppLogger.error('Wiping device data failed.', e, st);
      if (!mounted) return;
      setState(() => _wiping = false);
      AppSnack.error(context, 'We couldn\'t delete your data. Please try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final analytics = ref.watch(analyticsConsentProvider);
    final crashes = ref.watch(crashConsentProvider);
    final cloudConfigured = ref.watch(cloudStatusProvider).isConfigured;

    return DaylightPage(
      title: 'Data & privacy',
      subtitle: 'Your data, your choices.',
      body: ListView(
        padding: EdgeInsets.fromLTRB(Space.screen, 0, Space.screen, settingsBottomPadding(context)),
        children: [
          const SizedBox(height: Space.sm),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Where your data lives', style: AppText.headline.copyWith(color: dl.textPrimary)),
                const SizedBox(height: Space.sm),
                const SettingsBullet(
                  icon: Icons.smartphone_rounded,
                  title: 'On this device',
                  text: 'Habits, routines, tasks, reflections and settings are stored in a private database on '
                      'your phone. Daylight works fully offline without an account.',
                ),
                const SettingsBullet(
                  icon: Icons.cloud_rounded,
                  title: 'In your cloud backup',
                  text: 'Only if you sign in and have Daylight Plus: the same data is synced to your account '
                      '(Google Firebase) so it\'s backed up across devices.',
                ),
                const SettingsBullet(
                  icon: Icons.receipt_long_rounded,
                  title: 'Purchases',
                  text: 'Handled by Google Play. Daylight never sees your payment details.',
                ),
                const SettingsBullet(
                  icon: Icons.insights_rounded,
                  title: 'Diagnostics',
                  text: 'Analytics and crash reports are off unless you turn them on below. No ads, and your '
                      'data is never sold.',
                ),
              ],
            ),
          ),
          DaylightListGroup(
            header: 'Your data',
            footer: 'A JSON file with everything Daylight stores about you on this device.',
            children: [
              DaylightListTile(
                icon: Icons.ios_share_rounded,
                title: 'Export all my data',
                subtitle: _exporting ? 'Preparing your export…' : 'Save or share a copy',
                onTap: _exporting ? null : _export,
                showChevron: !_exporting,
                trailing: _exporting
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2.2, color: dl.accent),
                      )
                    : null,
              ),
            ],
          ),
          DaylightListGroup(
            header: 'Help improve Daylight',
            footer: cloudConfigured
                ? 'Both are optional and off by default. Reports are designed to exclude your habit names and reflections.'
                : 'This build doesn\'t include analytics or crash reporting, so nothing is sent even if '
                    'these are on.',
            children: [
              DaylightSwitchTile(
                icon: Icons.bar_chart_rounded,
                title: 'Share usage analytics',
                subtitle: 'Anonymous app usage events',
                value: analytics.value ?? false,
                onChanged: analytics.hasValue ? (v) => _setConsent(true, v) : null,
              ),
              DaylightSwitchTile(
                icon: Icons.bug_report_rounded,
                title: 'Send crash reports',
                subtitle: 'Technical details when the app crashes',
                value: crashes.value ?? false,
                onChanged: crashes.hasValue ? (v) => _setConsent(false, v) : null,
              ),
            ],
          ),
          DaylightListGroup(
            header: 'Learn more',
            children: [
              DaylightListTile(
                icon: Icons.privacy_tip_rounded,
                title: 'Privacy policy',
                onTap: () => context.push(Routes.privacy),
              ),
            ],
          ),
          DaylightListGroup(
            header: 'Danger zone',
            footer: 'Removes everything from this phone. Your account and cloud backup are not deleted — use '
                'Account → Delete account for that.',
            children: [
              DaylightListTile(
                icon: Icons.delete_forever_rounded,
                iconColor: dl.danger,
                title: _wiping ? 'Deleting…' : 'Delete all data on this device',
                destructive: true,
                enabled: !_wiping,
                onTap: _wiping ? null : _wipe,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
