import 'package:daylight/core/domain/limit_policy.dart';
import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/core/services/entitlement_providers.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../application/settings_controller.dart';
import '../application/settings_providers.dart';
import 'widgets/settings_widgets.dart';

/// Theme mode and accent colour, applied live.
class AppearanceSettingsScreen extends ConsumerWidget {
  const AppearanceSettingsScreen({super.key});

  Future<void> _setTheme(BuildContext context, WidgetRef ref, ThemePreference mode) async {
    Haptics.selection();
    try {
      await ref.read(settingsControllerProvider).setTheme(mode);
    } on AppException catch (e) {
      if (context.mounted) AppSnack.error(context, e.userMessage);
    }
  }

  Future<void> _setAccent(BuildContext context, WidgetRef ref, AccentPalette palette) async {
    final controller = ref.read(settingsControllerProvider);
    final decision = controller.accentDecision(palette.key);
    if (decision.blocked) {
      Haptics.light();
      await showUpgradePrompt(context, decision.message!, title: '${palette.name} is a Plus accent');
      return;
    }
    Haptics.selection();
    try {
      await controller.setAccent(palette.key);
    } on LimitReachedException catch (e) {
      if (context.mounted) await showUpgradePrompt(context, e.userMessage);
    } on AppException catch (e) {
      if (context.mounted) AppSnack.error(context, e.userMessage);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = ref.watch(themePreferenceProvider);
    final accent = ref.watch(accentKeyProvider);
    final premium = ref.watch(premiumProvider);
    final selectedAccent = AccentPalette.of(accent.value);

    return DaylightPage(
      title: 'Appearance',
      subtitle: 'Make Daylight feel like yours.',
      body: ListView(
        padding: EdgeInsets.fromLTRB(Space.screen, Space.sm, Space.screen, settingsBottomPadding(context)),
        children: [
          _PreviewCard(palette: selectedAccent),
          const SectionHeader(title: 'Theme'),
          if (theme.hasError && !theme.hasValue)
            SettingsErrorCard(
              message: 'We couldn\'t load your theme setting.',
              onRetry: () => ref.invalidate(themePreferenceProvider),
            )
          else
            SegmentedPills<ThemePreference>(
              height: 44,
              segments: const [
                PillSegment(value: ThemePreference.system, label: 'System', icon: Icons.brightness_auto_rounded),
                PillSegment(value: ThemePreference.light, label: 'Light', icon: Icons.light_mode_rounded),
                PillSegment(value: ThemePreference.dark, label: 'Dark', icon: Icons.dark_mode_rounded),
              ],
              selected: theme.value ?? ThemePreference.system,
              onChanged: (mode) => _setTheme(context, ref, mode),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.xs, Space.sm, Space.xs, 0),
            child: Text(
              'System follows your phone\'s light and dark setting.',
              style: AppText.caption.copyWith(color: context.dl.textTertiary),
            ),
          ),
          SectionHeader(
            title: 'Accent colour',
            subtitle: premium ? null : 'Amber is included. More accents come with Daylight Plus.',
          ),
          GlassCard(
            padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: Space.lg),
            child: Wrap(
              alignment: WrapAlignment.spaceEvenly,
              runSpacing: Space.lg,
              children: [
                for (final palette in AccentPalette.all)
                  _AccentSwatch(
                    palette: palette,
                    selected: palette == selectedAccent,
                    locked: LimitPolicy.canUseAccent(key: palette.key, isPremium: premium).blocked,
                    onTap: () => _setAccent(context, ref, palette),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AccentSwatch extends StatelessWidget {
  const _AccentSwatch({required this.palette, required this.selected, required this.locked, required this.onTap});

  final AccentPalette palette;
  final bool selected;
  final bool locked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final motion = Motion.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = dark ? palette.primaryOnDark : palette.primary;
    final secondary = dark ? palette.secondaryOnDark : palette.secondary;
    return Semantics(
      button: true,
      selected: selected,
      label: '${palette.name} accent${locked ? ', requires Daylight Plus' : ''}',
      excludeSemantics: true,
      child: PressableScale(
        onTap: onTap,
        child: SizedBox(
          width: 84,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: motion.medium,
                curve: Motion.standard,
                width: 52,
                height: 52,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: selected ? primary : const Color(0x00000000), width: 2.5),
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [secondary, primary],
                    ),
                    boxShadow: [BoxShadow(color: primary.withValues(alpha: 0.28), blurRadius: 14, offset: const Offset(0, 4))],
                  ),
                  child: Center(
                    child: AnimatedSwitcher(
                      duration: motion.fast,
                      child: selected
                          ? const Icon(Icons.check_rounded, key: ValueKey('check'), color: Color(0xFFFFFFFF), size: 22)
                          : locked
                              ? Icon(Icons.lock_rounded,
                                  key: const ValueKey('lock'), color: const Color(0xFFFFFFFF).withValues(alpha: 0.9), size: 18)
                              : const SizedBox.shrink(key: ValueKey('none')),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: Space.sm),
              Text(
                palette.name,
                style: AppText.caption.copyWith(color: selected ? dl.textPrimary : dl.textSecondary),
              ),
              const SizedBox(height: Space.xs),
              SizedBox(
                height: 18,
                child: locked ? const PremiumBadge(compact: true) : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Live preview of the current theme and accent.
class _PreviewCard extends StatefulWidget {
  const _PreviewCard({required this.palette});

  final AccentPalette palette;

  @override
  State<_PreviewCard> createState() => _PreviewCardState();
}

class _PreviewCardState extends State<_PreviewCard> {
  bool _checked = true;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final motion = Motion.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final p = widget.palette;
    final primary = dark ? p.primaryOnDark : p.primary;
    final secondary = dark ? p.secondaryOnDark : p.secondary;

    return GlassCard(
      blur: true,
      semanticLabel: 'Theme preview',
      padding: const EdgeInsets.all(Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('PREVIEW', style: AppText.overline.copyWith(color: dl.textTertiary)),
              const Spacer(),
              AnimatedContainer(
                duration: motion.medium,
                padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.xs),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(Radii.pill),
                  color: primary.withValues(alpha: 0.14),
                ),
                child: Text(p.name, style: AppText.caption.copyWith(color: primary, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
          const SizedBox(height: Space.lg),
          Row(
            children: [
              AnimatedContainer(
                duration: motion.medium,
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(colors: [secondary, primary]),
                ),
                child: const Icon(Icons.wb_sunny_rounded, color: Color(0xFFFFFFFF), size: 20),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Morning stretch', style: AppText.bodyStrong.copyWith(color: dl.textPrimary)),
                    const SizedBox(height: 2),
                    Text('Sample habit', style: AppText.caption.copyWith(color: dl.textSecondary)),
                  ],
                ),
              ),
              AnimatedCheck(
                checked: _checked,
                color: primary,
                onChanged: (v) => setState(() => _checked = v),
              ),
            ],
          ),
          const SizedBox(height: Space.lg),
          ClipRRect(
            borderRadius: BorderRadius.circular(Radii.pill),
            child: SizedBox(
              height: 6,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(color: dl.divider),
                  AnimatedFractionallySizedBox(
                    duration: motion.medium,
                    curve: Motion.standard,
                    alignment: Alignment.centerLeft,
                    widthFactor: _checked ? 1 : 0.5,
                    child: DecoratedBox(
                      decoration: BoxDecoration(gradient: LinearGradient(colors: [secondary, primary])),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
