import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../application/dashboard_controller.dart';
import '../application/dashboard_logic.dart';
import '../application/motivation.dart';
import 'dashboard_actions.dart';
import 'widgets/daily_reset_card.dart';
import 'widgets/dashboard_common.dart';
import 'widgets/habits_section.dart';
import 'widgets/progress_hero.dart';
import 'widgets/routines_section.dart';
import 'widgets/tasks_section.dart';
import 'widgets/welcome_card.dart';

/// The Today dashboard (spec §6): greeting, progress hero, today's habits,
/// tasks and routines, and the Daily Reset — in that order of importance.
class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key});

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends ConsumerState<TodayScreen> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _onResume);
  }

  void _onResume() {
    // Catch up after the device slept past midnight or changed time zone.
    ref.read(todayProvider.notifier).refresh();
    ref.read(dashboardNowProvider.notifier).refresh();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(dashboardNowProvider);
    final today = ref.watch(todayProvider);
    final name = ref.watch(profileProvider.select((p) => p.value?.displayName));
    final hasContent = ref.watch(dashboardHasContentProvider);
    final evening = ref.watch(dashboardEveningProvider);
    final resetDone = ref.watch(todayDailyResetProvider.select((r) => r.value != null));

    final navSpace = math.max(MediaQuery.paddingOf(context).bottom, GlassNavBar.occupiedHeight(context));
    final isNewUser = hasContent.value == false;

    final sections = <(String, Widget)>[
      (
        'header',
        DashboardHeader(
          greeting: DashboardText.greeting(now, name),
          date: DashboardText.longDate(today),
          motivation: motivationFor(today),
        ),
      ),
      if (isNewUser)
        ('welcome', const WelcomeCard())
      else ...[
        ('hero', const Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [ProgressHero(), ProgressCaption()])),
        // In the evening an unreviewed day surfaces the reset right under the hero.
        if (evening && !resetDone) ('reset', const Padding(padding: EdgeInsets.only(top: Space.lg), child: DailyResetCard())),
        ('habits', const HabitsSection()),
        ('tasks', const TasksSection()),
        ('routines', const RoutinesSection()),
        if (!evening || resetDone) ('reset', const Padding(padding: EdgeInsets.only(top: Space.xxl), child: DailyResetCard())),
      ],
    ];

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          CustomScrollView(
            key: const PageStorageKey('today-scroll'),
            slivers: [
              SliverSafeArea(
                bottom: false,
                sliver: SliverPadding(
                  padding: EdgeInsets.fromLTRB(Space.screen, Space.lg, Space.screen, navSpace + 96),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < sections.length; i++)
                          StaggeredEntrance(key: ValueKey('section-${sections[i].$1}'), index: i, child: sections[i].$2),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          Positioned(
            right: Space.screen,
            bottom: navSpace + Space.md,
            child: _QuickAddButton(onPressed: () => showQuickAddSheet(context, ref)),
          ),
        ],
      ),
    );
  }
}

/// Floating frosted "+" button that opens the quick-add sheet.
class _QuickAddButton extends StatelessWidget {
  const _QuickAddButton({required this.onPressed});

  final VoidCallback onPressed;

  static const double size = 58;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return Tooltip(
      message: 'Quick add',
      child: PressableScale(
        key: const ValueKey('quick-add-button'),
        semanticLabel: 'Quick add',
        haptic: PressHaptic.medium,
        pressedScale: 0.92,
        onTap: onPressed,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(color: dl.accent.withValues(alpha: 0.35), blurRadius: 24, spreadRadius: -6, offset: const Offset(0, 10)),
              ...GlassStyle.shadow(dl, elevation: 0.8),
            ],
          ),
          child: ClipOval(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: dl.blurSigma, sigmaY: dl.blurSigma),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      for (final c in dl.accentGradient.colors) c.withValues(alpha: 0.92),
                    ],
                  ),
                  border: Border.all(color: const Color(0x66FFFFFF), width: Strokes.fine),
                ),
                child: Icon(Icons.add_rounded, size: 30, color: dl.onAccent),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
