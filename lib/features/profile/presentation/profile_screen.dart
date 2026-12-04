import 'package:daylight/app/routes.dart';
import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/features/settings/application/settings_providers.dart';
import 'package:daylight/features/settings/presentation/widgets/settings_widgets.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'widgets/profile_cards.dart';

/// Profile tab: who you are, your plan, cloud backup and all settings.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dl = context.dl;
    final theme = ref.watch(themePreferenceProvider).value;
    final accent = AccentPalette.of(ref.watch(accentKeyProvider).value);
    final premium = ref.watch(premiumProvider);
    final user = ref.watch(currentUserProvider);
    final authAvailable = ref.watch(authServiceProvider).isAvailable;
    final version = ref.watch(appVersionProvider);

    final themeLabel = switch (theme) {
      ThemePreference.light => 'Light',
      ThemePreference.dark => 'Dark',
      _ => 'System',
    };

    return Scaffold(
      backgroundColor: const Color(0x00000000),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            Space.screen,
            Space.lg,
            Space.screen,
            settingsBottomPadding(context, tab: true),
          ),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.xs, 0, Space.xs, Space.lg),
              child: Semantics(
                header: true,
                child: Text('Profile', style: AppText.display.copyWith(color: dl.textPrimary)),
              ),
            ),
            const ProfileHeader(),
            const SizedBox(height: Space.md),
            const PlanCard(),
            const SizedBox(height: Space.md),
            const SyncStatusCard(),
            DaylightListGroup(
              header: 'Preferences',
              children: [
                DaylightListTile(
                  icon: Icons.palette_rounded,
                  title: 'Appearance',
                  value: '$themeLabel · ${accent.name}',
                  onTap: () => context.push(Routes.appearanceSettings),
                ),
                DaylightListTile(
                  icon: Icons.notifications_rounded,
                  title: 'Notifications',
                  subtitle: 'Reminders and daily check-ins',
                  onTap: () => context.push(Routes.notificationSettings),
                ),
              ],
            ),
            DaylightListGroup(
              header: 'Account',
              children: [
                DaylightListTile(
                  icon: Icons.person_rounded,
                  title: 'Account',
                  value: user != null ? 'Signed in' : (authAvailable ? 'Guest' : 'This device'),
                  onTap: () => context.push(Routes.account),
                ),
                DaylightListTile(
                  icon: Icons.workspace_premium_rounded,
                  title: 'Subscription',
                  value: premium ? 'Daylight Plus' : 'Free',
                  onTap: () => context.push(Routes.premium),
                ),
              ],
            ),
            DaylightListGroup(
              header: 'Privacy',
              children: [
                DaylightListTile(
                  icon: Icons.shield_rounded,
                  title: 'Data & privacy',
                  subtitle: 'Export, consent and deletion',
                  onTap: () => context.push(Routes.dataPrivacy),
                ),
                DaylightListTile(
                  icon: Icons.privacy_tip_rounded,
                  title: 'Privacy policy',
                  onTap: () => context.push(Routes.privacy),
                ),
                DaylightListTile(
                  icon: Icons.gavel_rounded,
                  title: 'Terms of use',
                  onTap: () => context.push(Routes.terms),
                ),
              ],
            ),
            DaylightListGroup(
              header: 'About',
              children: [
                DaylightListTile(
                  icon: Icons.wb_sunny_rounded,
                  title: 'About Daylight',
                  onTap: () => context.push(Routes.about),
                ),
                DaylightListTile(
                  icon: Icons.info_rounded,
                  title: 'Version',
                  value: version.when(
                    data: (v) => v.label,
                    loading: () => '…',
                    error: (_, _) => 'Unavailable',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
