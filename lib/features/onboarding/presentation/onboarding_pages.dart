import 'package:daylight/core/domain/limit_policy.dart';
import 'package:daylight/core/domain/routine_templates.dart';
import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/core/utilities/formatting.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../application/onboarding_controller.dart';
import '../application/onboarding_options.dart';
import 'widgets/onboarding_widgets.dart';

/// Daylight's sun mark in a frosted, accent-tinted circle.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 104});

  final double size;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return Semantics(
      label: 'Daylight',
      image: true,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: GlassStyle.fill(dl, strong: true, tint: dl.accent),
          border: GlassStyle.border(dl),
          boxShadow: [BoxShadow(color: dl.accent.withValues(alpha: 0.25), blurRadius: size * 0.5)],
        ),
        child: ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) => dl.accentGradient.createShader(bounds),
          child: Icon(Icons.wb_sunny_rounded, size: size * 0.46, color: const Color(0xFFFFFFFF)),
        ),
      ),
    );
  }
}

/// Fades and lifts [child] in once (instant under reduced motion).
class _Entrance extends StatelessWidget {
  const _Entrance({required this.child, this.delay = 0});

  final Widget child;

  /// 0..1 fraction of the animation spent waiting.
  final double delay;

  @override
  Widget build(BuildContext context) {
    final motion = Motion.of(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: motion.emphasized,
      curve: Interval(delay, 1, curve: Motion.emphasizedCurve),
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, (1 - t) * 16), child: child),
      ),
      child: child,
    );
  }
}

// ------------------------------------------------------------------ welcome

class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: Space.screen),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const _Entrance(child: BrandMark()),
              const SizedBox(height: Space.xxxl),
              _Entrance(
                delay: 0.15,
                child: Semantics(
                  header: true,
                  child: Text(
                    'Welcome to Daylight',
                    textAlign: TextAlign.center,
                    style: AppText.display.copyWith(color: dl.textPrimary),
                  ),
                ),
              ),
              const SizedBox(height: Space.sm),
              _Entrance(
                delay: 0.25,
                child: ShaderMask(
                  blendMode: BlendMode.srcIn,
                  shaderCallback: (bounds) => dl.accentGradient.createShader(bounds),
                  child: Text(
                    'Make today count.',
                    textAlign: TextAlign.center,
                    style: AppText.title.copyWith(color: const Color(0xFFFFFFFF)),
                  ),
                ),
              ),
              const SizedBox(height: Space.lg),
              _Entrance(
                delay: 0.35,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 340),
                  child: Text(
                    'A calm home for your habits, routines and the small things that make a good day. '
                    'Setup takes about a minute.',
                    textAlign: TextAlign.center,
                    style: AppText.body.copyWith(color: dl.textSecondary),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ concept

class ConceptPage extends StatelessWidget {
  const ConceptPage({super.key});

  static const _items = [
    (
      Icons.wb_sunny_rounded,
      'Today',
      'Everything that matters today in one calm view, with your progress at a glance.',
    ),
    (Icons.repeat_rounded, 'Habits', 'Small daily actions with honest streaks that respect your rest days.'),
    (Icons.format_list_bulleted_rounded, 'Routines', 'Step-by-step flows for mornings, evenings, study and workouts.'),
    (Icons.nights_stay_rounded, 'Daily Reset', 'A two-minute evening reflection to close the day and plan tomorrow.'),
  ];

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return OnboardingPageBody(
      eyebrow: 'How it works',
      title: 'Your day, gently organised',
      subtitle: 'Daylight brings four simple ideas together.',
      children: [
        for (final (i, item) in _items.indexed)
          _Entrance(
            delay: (i * 0.12).clamp(0, 0.6),
            child: Padding(
              padding: const EdgeInsets.only(bottom: Space.md),
              child: GlassCard(
                child: Row(
                  children: [
                    TileIcon(icon: item.$1, size: 44),
                    const SizedBox(width: Space.lg),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item.$2, style: AppText.headline.copyWith(color: dl.textPrimary)),
                          const SizedBox(height: Space.xxs),
                          Text(item.$3, style: AppText.caption.copyWith(color: dl.textSecondary)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// ------------------------------------------------------------ goals/interests

class _ChoiceWrap extends StatelessWidget {
  const _ChoiceWrap({required this.options, required this.selected, required this.onToggle});

  final List<OnboardingOption> options;
  final Set<String> selected;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: Space.sm,
    runSpacing: Space.sm,
    children: [
      for (final o in options)
        SelectableChip(label: o.label, icon: o.icon, selected: selected.contains(o.key), onTap: () => onToggle(o.key)),
    ],
  );
}

class GoalsPage extends StatelessWidget {
  const GoalsPage({super.key, required this.selected, required this.onToggle});

  final Set<String> selected;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) => OnboardingPageBody(
    eyebrow: 'Your goals',
    title: 'What would you like more of?',
    subtitle: 'Pick as many as you like. This helps Daylight suggest a good starting point.',
    children: [_ChoiceWrap(options: OnboardingOptions.goals, selected: selected, onToggle: onToggle)],
  );
}

class InterestsPage extends StatelessWidget {
  const InterestsPage({super.key, required this.selected, required this.onToggle});

  final Set<String> selected;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) => OnboardingPageBody(
    eyebrow: 'Interests',
    title: 'What are you focusing on?',
    subtitle: 'We\'ll suggest routines and habits that fit. You can change everything later.',
    children: [_ChoiceWrap(options: OnboardingOptions.interests, selected: selected, onToggle: onToggle)],
  );
}

// -------------------------------------------------------------------- theme

class ThemePage extends StatelessWidget {
  const ThemePage({super.key, required this.selected, required this.onChanged});

  final ThemePreference selected;
  final ValueChanged<ThemePreference> onChanged;

  static const _options = [
    (ThemePreference.system, Icons.brightness_auto_rounded, 'Match system', 'Follows your phone\'s setting.'),
    (ThemePreference.light, Icons.light_mode_rounded, 'Light', 'Soft and bright, like morning light.'),
    (ThemePreference.dark, Icons.dark_mode_rounded, 'Dark', 'Calm and easy on the eyes at night.'),
  ];

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return OnboardingPageBody(
      eyebrow: 'Appearance',
      title: 'Light, dark or automatic?',
      subtitle: 'Your choice applies straight away.',
      children: [
        for (final (value, icon, title, description) in _options)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.md),
            child: Semantics(
              selected: value == selected,
              inMutuallyExclusiveGroup: true,
              child: GlassCard(
                semanticLabel: '$title. $description',
                borderColor: value == selected ? dl.accent : null,
                tint: value == selected ? dl.accent : null,
                onTap: () {
                  Haptics.selection();
                  onChanged(value);
                },
                child: Row(
                  children: [
                    TileIcon(icon: icon, size: 40),
                    const SizedBox(width: Space.lg),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: AppText.headline.copyWith(color: dl.textPrimary)),
                          const SizedBox(height: Space.xxs),
                          Text(description, style: AppText.caption.copyWith(color: dl.textSecondary)),
                        ],
                      ),
                    ),
                    AnimatedScale(
                      scale: value == selected ? 1 : 0,
                      duration: Motion.of(context).fast,
                      curve: Motion.spring,
                      child: Icon(Icons.check_circle_rounded, color: dl.accent),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// -------------------------------------------------------------------- times

class TimesPage extends StatelessWidget {
  const TimesPage({super.key, required this.state, required this.onMorning, required this.onEvening});

  final OnboardingState state;
  final ValueChanged<int> onMorning;
  final ValueChanged<int> onEvening;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final motion = Motion.of(context);
    return OnboardingPageBody(
      eyebrow: 'Your rhythm',
      title: 'When do your days begin and end?',
      subtitle: 'Daylight uses these times for your morning plan and your evening Daily Reset.',
      children: [
        TimeTile(
          label: 'Morning',
          description: 'When you usually start your day',
          icon: Icons.wb_twilight_rounded,
          minutes: state.morningMinutes,
          onChanged: onMorning,
        ),
        const SizedBox(height: Space.md),
        TimeTile(
          label: 'Evening',
          description: 'When you like to wind down',
          icon: Icons.nights_stay_rounded,
          minutes: state.eveningMinutes,
          onChanged: onEvening,
        ),
        AnimatedSize(
          duration: motion.medium,
          curve: Motion.standard,
          child: state.timesValid
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: Space.lg),
                  child: Row(
                    children: [
                      Icon(Icons.info_rounded, size: 18, color: dl.warning),
                      const SizedBox(width: Space.sm),
                      Expanded(
                        child: Text(
                          'Your evening should come after your morning. Please adjust one of the times.',
                          style: AppText.caption.copyWith(color: dl.textSecondary),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------ starter

class StarterPage extends ConsumerWidget {
  const StarterPage({super.key, required this.state, required this.onToggleTemplate, required this.onToggleHabit});

  final OnboardingState state;
  final ValueChanged<String> onToggleTemplate;
  final ValueChanged<String> onToggleHabit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dl = context.dl;
    final premium = ref.watch(premiumProvider);
    final suggested = OnboardingOptions.suggestedTemplateKeys(state.interests);
    final habits = OnboardingOptions.habitSuggestions(state.interests);
    return OnboardingPageBody(
      eyebrow: 'Your starting point',
      title: 'Build your first routine',
      subtitle: 'Pick what you\'d like to start with. Each one is fully editable later.',
      children: [
        const SectionHeader(title: 'Routines', padding: EdgeInsets.fromLTRB(Space.xs, 0, Space.xs, Space.md)),
        for (final t in OnboardingOptions.orderedTemplates(state.interests))
          Padding(
            padding: const EdgeInsets.only(bottom: Space.md),
            child: _TemplateCard(
              template: t,
              suggested: suggested.contains(t.key),
              added: state.createdTemplates.contains(t.key),
              selected: state.selectedTemplates.contains(t.key),
              onTap: () => onToggleTemplate(t.key),
            ),
          ),
        SectionHeader(
          title: 'Habits',
          subtitle: premium
              ? 'A few small habits to get going.'
              : 'A few small habits to get going. The free plan includes up to '
                    '${LimitPolicy.freeActiveHabits} active habits.',
        ),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            for (final h in habits)
              if (state.habitExists(h))
                _AddedChip(label: h.name)
              else
                SelectableChip(
                  label: h.name,
                  icon: iconFor(h.icon),
                  selected: state.selectedHabits.contains(h.id),
                  onTap: () => onToggleHabit(h.id),
                ),
          ],
        ),
        const SizedBox(height: Space.lg),
        Text(
          'Nothing is created until you tap “Add to my day”.',
          style: AppText.caption.copyWith(color: dl.textTertiary),
        ),
      ],
    );
  }
}

class _AddedChip extends StatelessWidget {
  const _AddedChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return Semantics(
      label: '$label, already added',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Radii.pill),
          color: dl.success.withValues(alpha: 0.12),
          border: Border.all(color: dl.success.withValues(alpha: 0.4), width: Strokes.fine),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle_rounded, size: 18, color: dl.success),
            const SizedBox(width: Space.sm),
            Text(label, style: AppText.bodyStrong.copyWith(color: dl.textPrimary, fontSize: 15)),
          ],
        ),
      ),
    );
  }
}

class _TemplateCard extends StatelessWidget {
  const _TemplateCard({
    required this.template,
    required this.suggested,
    required this.added,
    required this.selected,
    required this.onTap,
  });

  final RoutineTemplate template;
  final bool suggested;
  final bool added;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final color = Color(template.color);
    final steps = template.steps.length;
    final meta = '$steps steps · ${Formatting.durationMinutes(template.totalMinutes)} · ${template.timeOfDay.label}';
    final status = added ? 'Added' : (selected ? 'Selected' : 'Not selected');
    return Semantics(
      selected: selected || added,
      child: GlassCard(
        semanticLabel: '${template.name} routine. $meta. $status.${suggested ? ' Suggested for you.' : ''}',
        tint: selected || added ? color : null,
        borderColor: selected ? dl.accent : null,
        onTap: added
            ? null
            : () {
                Haptics.selection();
                onTap();
              },
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TileIcon(icon: iconFor(template.icon), color: color, size: 44),
            const SizedBox(width: Space.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(template.name, style: AppText.headline.copyWith(color: dl.textPrimary)),
                      ),
                      if (suggested && !added) ...[
                        const SizedBox(width: Space.sm),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: Space.xxs),
                          decoration: BoxDecoration(
                            color: dl.accentSoft,
                            borderRadius: BorderRadius.circular(Radii.pill),
                          ),
                          child: Text('Suggested', style: AppText.caption.copyWith(color: dl.accent, fontSize: 11)),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: Space.xxs),
                  Text(template.description, style: AppText.caption.copyWith(color: dl.textSecondary)),
                  const SizedBox(height: Space.xs),
                  Text(meta, style: AppText.caption.copyWith(color: dl.textTertiary)),
                ],
              ),
            ),
            const SizedBox(width: Space.sm),
            if (added)
              Icon(Icons.check_circle_rounded, color: dl.success)
            else
              AnimatedSwitcher(
                duration: Motion.of(context).fast,
                child: Icon(
                  selected ? Icons.check_circle_rounded : Icons.add_circle_outline_rounded,
                  key: ValueKey(selected),
                  color: selected ? dl.accent : dl.textTertiary,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ notifications

class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key, required this.state});

  final OnboardingState state;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final morning = formatMinutes(context, state.morningMinutes);
    final evening = formatMinutes(context, state.eveningMinutes);
    final points = [
      (Icons.wb_twilight_rounded, 'A gentle nudge around $morning to plan your day.'),
      (Icons.nights_stay_rounded, 'An evening reminder around $evening for your Daily Reset.'),
      (Icons.alarm_rounded, 'Habit and routine reminders only when you set them.'),
    ];
    return OnboardingPageBody(
      eyebrow: 'Reminders',
      title: 'A little nudge at the right time',
      subtitle: 'Reminders help most people stick with new habits. Daylight keeps them few and quiet.',
      children: [
        GlassCard(
          child: Column(
            children: [
              for (final (i, p) in points.indexed) ...[
                if (i > 0) const SizedBox(height: Space.lg),
                Row(
                  children: [
                    TileIcon(icon: p.$1, size: 36),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Text(p.$2, style: AppText.body.copyWith(color: dl.textPrimary)),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: Space.lg),
        AnimatedSwitcher(
          duration: Motion.of(context).medium,
          child: switch (state.notifications) {
            NotificationChoice.undecided => Text(
              'You\'re in control: change reminders any time in Settings.',
              key: const ValueKey('undecided'),
              style: AppText.caption.copyWith(color: dl.textTertiary),
            ),
            NotificationChoice.granted => _StatusLine(
              key: const ValueKey('granted'),
              icon: Icons.check_circle_rounded,
              color: dl.success,
              text: 'Reminders are on. You can fine-tune them in Settings.',
            ),
            NotificationChoice.denied => _StatusLine(
              key: const ValueKey('denied'),
              icon: Icons.notifications_off_rounded,
              color: dl.textSecondary,
              text: 'No problem — reminders stay off. You can allow them later in Settings.',
            ),
            NotificationChoice.skipped => _StatusLine(
              key: const ValueKey('skipped'),
              icon: Icons.schedule_rounded,
              color: dl.textSecondary,
              text: 'Reminders are off for now. Turn them on any time in Settings.',
            ),
          },
        ),
      ],
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({super.key, required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 20, color: color),
      const SizedBox(width: Space.sm),
      Expanded(
        child: Text(text, style: AppText.body.copyWith(color: context.dl.textSecondary)),
      ),
    ],
  );
}

// ------------------------------------------------------------------ account

class AccountPage extends ConsumerWidget {
  const AccountPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dl = context.dl;
    final available = ref.watch(authServiceProvider).isAvailable;
    final points = [
      (Icons.phone_android_rounded, 'Everything works on this device, even offline. No account needed.'),
      (Icons.cloud_sync_rounded, 'An account lets you back up and sync across devices with Daylight Plus.'),
      (Icons.link_rounded, 'Connect an account later and your existing data comes with you.'),
    ];
    return OnboardingPageBody(
      eyebrow: 'Almost there',
      title: 'Keep your progress safe',
      subtitle: available
          ? 'Create an account now, or start right away and decide later.'
          : 'Cloud accounts aren\'t set up in this build, so Daylight will keep everything on this device.',
      children: [
        GlassCard(
          child: Column(
            children: [
              for (final (i, p) in points.indexed) ...[
                if (i > 0) const SizedBox(height: Space.lg),
                Row(
                  children: [
                    TileIcon(icon: p.$1, size: 36),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Text(p.$2, style: AppText.body.copyWith(color: dl.textPrimary)),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
