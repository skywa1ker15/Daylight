import 'dart:math' as math;

import 'package:daylight/app/routes.dart';
import 'package:daylight/core/domain/limit_policy.dart';
import 'package:daylight/core/domain/routine_templates.dart';
import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/core/services/entitlement_providers.dart';
import 'package:daylight/core/utilities/formatting.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../application/routines_controller.dart';
import 'widgets/routine_cards.dart';
import 'widgets/routine_limit_sheet.dart';

/// Routines tab: the user's routines with today's status, plus the free
/// built-in templates.
class RoutinesScreen extends ConsumerStatefulWidget {
  const RoutinesScreen({super.key});

  @override
  ConsumerState<RoutinesScreen> createState() => _RoutinesScreenState();
}

class _RoutinesScreenState extends ConsumerState<RoutinesScreen> {
  final _templatesKey = GlobalKey();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Scrolls the free templates into view (from the limit sheet).
  void _revealTemplates() {
    final motion = Motion.of(context);
    final target = _templatesKey.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(target, duration: motion.medium, curve: Motion.standard, alignment: 0.1);
    } else if (_scroll.hasClients) {
      // Templates sit at the end of the list; not built yet when far away.
      _scroll.animateTo(_scroll.position.maxScrollExtent, duration: motion.medium, curve: Motion.standard);
    }
  }

  void _newRoutine() => openNewRoutine(context, ref, onUseTemplate: _revealTemplates);

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final statuses = ref.watch(todayRoutineStatusProvider);
    final premium = ref.watch(premiumProvider);
    final customCount = ref.watch(customRoutineCountProvider).value;
    final navSpace = math.max(MediaQuery.paddingOf(context).bottom, GlassNavBar.occupiedHeight(context));
    final addedTemplates = {
      for (final s in statuses.value ?? const <RoutineDayStatus>[])
        if (s.routine.templateKey != null) s.routine.templateKey!,
    };

    return Material(
      type: MaterialType.transparency,
      child: CustomScrollView(
        key: const PageStorageKey('routines-scroll'),
        controller: _scroll,
        slivers: [
          SliverSafeArea(
            bottom: false,
            sliver: SliverPadding(
              padding: EdgeInsets.fromLTRB(Space.screen, Space.lg, Space.screen, navSpace + Space.xxl),
              sliver: SliverList.list(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Semantics(
                              header: true,
                              child: Text('Routines', style: AppText.display.copyWith(color: dl.textPrimary)),
                            ),
                            const SizedBox(height: Space.xs),
                            Text(
                              'Small sequences that shape your day.',
                              style: AppText.body.copyWith(color: dl.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      DaylightIconButton(
                        key: const ValueKey('new-routine-button'),
                        icon: Icons.add_rounded,
                        filled: true,
                        size: 44,
                        tooltip: 'New routine',
                        onPressed: _newRoutine,
                      ),
                    ],
                  ),
                  ...statuses.when(
                    loading: () => const [
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: Space.huge),
                        child: Center(child: CircularProgressIndicator.adaptive()),
                      ),
                    ],
                    error: (e, _) => [
                      const SizedBox(height: Space.xxl),
                      EmptyState(
                        icon: Icons.cloud_off_rounded,
                        title: 'Couldn\'t load routines',
                        message: e is AppException ? e.userMessage : 'Something went wrong. Please try again.',
                        actionLabel: 'Try again',
                        onAction: () => ref.invalidate(todayRoutineStatusProvider),
                      ),
                    ],
                    data: (list) => _yourRoutines(context, list, premium: premium, customCount: customCount),
                  ),
                  SectionHeader(
                    key: _templatesKey,
                    title: 'Templates',
                    subtitle: 'Free starting points — add one and make it yours.',
                  ),
                  _TemplateGrid(added: addedTemplates),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _yourRoutines(
    BuildContext context,
    List<RoutineDayStatus> list, {
    required bool premium,
    required int? customCount,
  }) {
    final dl = context.dl;
    if (list.isEmpty) {
      return [
        const SizedBox(height: Space.xxl),
        GlassCard(
          padding: const EdgeInsets.symmetric(vertical: Space.xxl, horizontal: Space.lg),
          child: EmptyState(
            icon: Icons.auto_awesome_rounded,
            title: 'No routines yet',
            message: 'Start from a template below, or build your own step by step.',
            actionLabel: 'Create a routine',
            onAction: _newRoutine,
            compact: true,
          ),
        ),
      ];
    }
    return [
      SectionHeader(
        title: 'Your routines',
        subtitle: !premium && customCount != null
            ? '${math.min(customCount, LimitPolicy.freeCustomRoutines)} of ${LimitPolicy.freeCustomRoutines} custom routines on the free plan'
            : null,
      ),
      for (final s in list)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.md),
          child: RoutineCard(
            status: s,
            onTap: () => context.push(Routes.routineDetail(s.routine.id)),
            onStart: s.stepCount == 0 || s.isCompletedToday
                ? null
                : () {
                    Haptics.medium();
                    context.push(Routes.routineRun(s.routine.id));
                  },
          ),
        ),
      if (list.any((s) => s.isCompletedToday) && list.every((s) => s.isCompletedToday || !s.isDue))
        Padding(
          padding: const EdgeInsets.only(top: Space.xs),
          child: Text(
            'All of today\'s routines are done.',
            textAlign: TextAlign.center,
            style: AppText.caption.copyWith(color: dl.textTertiary),
          ),
        ),
    ];
  }
}

class _TemplateGrid extends ConsumerWidget {
  const _TemplateGrid({required this.added});

  final Set<String> added;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth - Space.md) / 2;
        return Wrap(
          spacing: Space.md,
          runSpacing: Space.md,
          children: [
            for (final t in kRoutineTemplates)
              SizedBox(
                width: width,
                child: TemplateCard(
                  template: t,
                  added: added.contains(t.key),
                  onTap: () => showTemplateSheet(context, ref, t),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Previews a template's steps and adds an editable copy.
Future<void> showTemplateSheet(BuildContext context, WidgetRef ref, RoutineTemplate t) async {
  final created = await showGlassSheet<Routine>(
    context,
    title: '${t.name} routine',
    builder: (sheetContext) => _TemplatePreview(template: t),
  );
  if (created == null || !context.mounted) return;
  Haptics.success();
  AppSnack.show(
    context,
    '${created.name} added to your routines',
    kind: AppSnackKind.success,
    actionLabel: 'Customise',
    onAction: () => context.push(Routes.routineEdit(created.id)),
  );
}

class _TemplatePreview extends ConsumerStatefulWidget {
  const _TemplatePreview({required this.template});

  final RoutineTemplate template;

  @override
  ConsumerState<_TemplatePreview> createState() => _TemplatePreviewState();
}

class _TemplatePreviewState extends ConsumerState<_TemplatePreview> {
  bool _busy = false;

  Future<void> _add() async {
    setState(() => _busy = true);
    try {
      final r = await ref.read(routinesControllerProvider).addFromTemplate(widget.template);
      if (mounted) Navigator.of(context).pop(r);
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      AppSnack.error(context, e.userMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final t = widget.template;
    final color = Color(t.color);
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              RoutineIconTile(icon: t.icon, color: color),
              const SizedBox(width: Space.md),
              Expanded(
                child: Text(t.description, style: AppText.body.copyWith(color: dl.textSecondary)),
              ),
            ],
          ),
          const SizedBox(height: Space.lg),
          for (var i = 0; i < t.steps.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.xs + 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: color.withValues(alpha: 0.14), shape: BoxShape.circle),
                    child: Text('${i + 1}', style: AppText.caption.copyWith(color: color, fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t.steps[i].title, style: AppText.bodyStrong.copyWith(color: dl.textPrimary)),
                        if (t.steps[i].description != null)
                          Text(t.steps[i].description!, style: AppText.caption.copyWith(color: dl.textSecondary)),
                      ],
                    ),
                  ),
                  if (t.steps[i].durationMinutes != null)
                    Text(
                      Formatting.durationMinutes(t.steps[i].durationMinutes!),
                      style: AppText.caption.copyWith(color: dl.textTertiary),
                    ),
                ],
              ),
            ),
          const SizedBox(height: Space.lg),
          Text(
            'Templates are free and don\'t count towards your custom routines. You can rename, reorder and edit every step.',
            style: AppText.caption.copyWith(color: dl.textTertiary),
          ),
          const SizedBox(height: Space.lg),
          DaylightButton(
            key: const ValueKey('template-add'),
            label: 'Add to my routines',
            icon: Icons.add_rounded,
            loading: _busy,
            onPressed: _busy ? null : _add,
          ),
        ],
      ),
    );
  }
}
