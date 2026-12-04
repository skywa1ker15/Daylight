import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/utilities/formatting.dart';
import '../../../core/widgets/widgets.dart';
import '../../../shared/providers.dart';
import '../application/daily_reset_controller.dart';
import 'widgets/reset_widgets.dart';

/// Daily Reset (spec §9): a calm, paged evening reflection.
///
/// 0 Your day · 1–3 reflection questions · 4 summary. Saving marks the day
/// as reviewed; it never completes habits, routines or tasks.
class DailyResetScreen extends ConsumerStatefulWidget {
  const DailyResetScreen({super.key});

  @override
  ConsumerState<DailyResetScreen> createState() => _DailyResetScreenState();
}

class _DailyResetScreenState extends ConsumerState<DailyResetScreen> {
  static const int _pageCount = 5;
  static const int _summaryPage = 4;

  final PageController _pages = PageController();
  late final Map<ReflectionQuestion, TextEditingController> _fields = {
    for (final q in ReflectionQuestion.values) q: TextEditingController(),
  };
  int _page = 0;
  bool _saving = false;
  bool _closing = false;
  ReflectionAnswers _initialAnswers = ReflectionAnswers.empty;
  final Set<String> _moving = {};

  @override
  void initState() {
    super.initState();
    _loadExisting();
  }

  /// Reads today's reset straight from the repository (never a cached
  /// stream value) so editing always starts from what is stored.
  Future<void> _loadExisting() async {
    try {
      final existing = await ref.read(dailyResetRepositoryProvider).getForDate(ref.read(todayProvider));
      if (mounted) setState(() => _prefill(existing));
    } catch (_) {
      // Stay un-prefilled (saving disabled) so a stored reflection is never
      // overwritten by an empty draft.
      if (mounted) AppSnack.error(context, 'Couldn’t load today’s saved reflection. Please reopen Daily Reset.');
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  DailyResetController get _controller => ref.read(dailyResetControllerProvider.notifier);

  bool get _dirty => ref.read(dailyResetControllerProvider).answers != _initialAnswers;

  void _prefill(DailyReset? existing) {
    if (!_controller.prefill(existing) || existing == null) return;
    _initialAnswers = existing.answers;
    for (final q in ReflectionQuestion.values) {
      _fields[q]!.text = q.answerIn(existing.answers) ?? '';
    }
  }

  // ------------------------------------------------------------ navigation

  Future<void> _goTo(int page) async {
    FocusScope.of(context).unfocus();
    Haptics.selection();
    setState(() => _page = page);
    final m = Motion.of(context);
    if (m.reduced || !_pages.hasClients) {
      if (_pages.hasClients) _pages.jumpToPage(page);
      return;
    }
    await _pages.animateToPage(page, duration: m.slow, curve: Motion.emphasizedCurve);
  }

  void _next() => _goTo((_page + 1).clamp(0, _pageCount - 1));

  Future<void> _back() async {
    if (_page > 0) {
      await _goTo(_page - 1);
      return;
    }
    await _close();
  }

  Future<void> _close() async {
    if (_dirty) {
      final discard = await confirm(
        context,
        title: 'Leave your reflection?',
        message: 'Your answers haven’t been saved yet. If you leave now they’ll be lost.',
        confirmLabel: 'Discard',
        cancelLabel: 'Keep writing',
        destructive: true,
      );
      if (!discard || !mounted) return;
    }
    _leave();
  }

  void _leave() {
    setState(() => _closing = true);
    final router = GoRouter.maybeOf(context);
    if (router == null) {
      Navigator.of(context).maybePop();
    } else if (router.canPop()) {
      router.pop();
    } else {
      router.go(Routes.today);
    }
  }

  // --------------------------------------------------------------- actions

  Future<void> _skip(ReflectionQuestion q) async {
    if (_fields[q]!.text.trim().isNotEmpty) {
      final ok = await confirm(
        context,
        title: 'Skip this question?',
        message: 'What you’ve written for this question will be cleared.',
        confirmLabel: 'Clear & skip',
        destructive: true,
      );
      if (!ok || !mounted) return;
    }
    _fields[q]!.clear();
    _controller.skip(q);
    _next();
  }

  Future<void> _moveToTomorrow(DayTask task) async {
    if (_moving.contains(task.id)) return;
    setState(() => _moving.add(task.id));
    try {
      await _controller.moveToTomorrow(task.id);
      Haptics.light();
      if (mounted) AppSnack.show(context, '“${task.title}” moved to tomorrow');
    } on AppException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } catch (_) {
      if (mounted) AppSnack.error(context, 'Couldn’t move that task. Please try again.');
    } finally {
      if (mounted) setState(() => _moving.remove(task.id));
    }
  }

  Future<void> _moveAll(List<DayTask> tasks) async {
    final ok = await confirm(
      context,
      title: 'Move ${Formatting.plural(tasks.length, 'task')} to tomorrow?',
      message: 'They stay unfinished and will appear on tomorrow’s list.',
      confirmLabel: 'Move all',
    );
    if (!ok || !mounted) return;
    setState(() => _moving.addAll(tasks.map((t) => t.id)));
    var moved = 0;
    try {
      for (final t in tasks) {
        await _controller.moveToTomorrow(t.id);
        moved++;
      }
      Haptics.success();
      if (mounted) AppSnack.success(context, '${Formatting.plural(moved, 'task')} moved to tomorrow');
    } on AppException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } catch (_) {
      if (mounted) AppSnack.error(context, 'Couldn’t move every task. Please try again.');
    } finally {
      if (mounted) setState(() => _moving.removeAll(tasks.map((t) => t.id)));
    }
  }

  Future<void> _save(DaySummary summary) async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      final result = await _controller.save(summary);
      Haptics.success();
      if (!mounted) return;
      _initialAnswers = result.reset.answers;
      AppSnack.success(
        context,
        result.priorityTask == null
            ? 'Day reviewed. Rest well.'
            : 'Day reviewed. Your priority is on tomorrow’s list.',
      );
      _leave();
    } on ValidationException catch (e) {
      Haptics.warning();
      if (!mounted) return;
      AppSnack.error(context, e.userMessage);
      final index = ReflectionQuestion.values.indexWhere((q) => q.name == e.field);
      if (index >= 0) await _goTo(index + 1);
    } on AppException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } catch (_) {
      if (mounted) AppSnack.error(context, 'Couldn’t save your reflection. Please try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ----------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(todayProvider);
    final summary = ref.watch(daySummaryProvider);
    final draft = ref.watch(dailyResetControllerProvider);
    final ready = summary.hasValue && draft.prefilled;

    return PopScope(
      canPop: _closing || (_page == 0 && !(draft.answers != _initialAnswers)),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: DaylightPage(
        title: 'Daily Reset',
        subtitle: formatLongDate(today),
        backIcon: _page == 0 ? Icons.close_rounded : Icons.arrow_back_ios_new_rounded,
        onBack: _back,
        actions: [
          DaylightIconButton(
            icon: Icons.history_rounded,
            tooltip: 'Past reflections',
            onPressed: () => context.push(Routes.reflectionHistory),
          ),
        ],
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: Space.sm),
              child: StepDots(count: _pageCount, index: _page),
            ),
            Expanded(
              child: PageView(
                controller: _pages,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (i) => setState(() => _page = i),
                children: [
                  _FadeOnScroll(
                    controller: _pages,
                    index: 0,
                    child: _DaySummaryPage(
                      summary: summary,
                      editing: draft.editingExisting,
                      moving: _moving,
                      onMove: _moveToTomorrow,
                      onMoveAll: _moveAll,
                    ),
                  ),
                  for (final (i, q) in ReflectionQuestion.values.indexed)
                    _FadeOnScroll(
                      controller: _pages,
                      index: i + 1,
                      child: _QuestionPage(
                        question: q,
                        number: i + 1,
                        controller: _fields[q]!,
                        onChanged: (v) => _controller.setAnswer(q, v),
                        footer: q == ReflectionQuestion.priorityTomorrow
                            ? _PriorityTaskToggle(
                                enabled: draft.answers.priorityTomorrow != null,
                                value: draft.addPriorityAsTask && draft.answers.priorityTomorrow != null,
                                onChanged: _controller.setAddPriorityAsTask,
                              )
                            : null,
                      ),
                    ),
                  _FadeOnScroll(
                    controller: _pages,
                    index: _summaryPage,
                    child: _FinalSummaryPage(
                      summary: summary,
                      draft: draft,
                      onEdit: (q) => _goTo(q.index + 1),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        bottom: _bottomBar(summary, draft, ready),
      ),
    );
  }

  Widget _bottomBar(AsyncValue<DaySummary> summary, DailyResetDraft draft, bool ready) {
    if (_page == 0) {
      return DaylightButton(
        label: draft.editingExisting ? 'Review my answers' : 'Begin reflection',
        icon: Icons.arrow_forward_rounded,
        onPressed: ready ? _next : null,
      );
    }
    if (_page == _summaryPage) {
      return DaylightButton(
        label: draft.editingExisting ? 'Update review' : 'Mark day as reviewed',
        icon: Icons.check_rounded,
        loading: _saving,
        onPressed: ready ? () => _save(summary.requireValue) : null,
      );
    }
    final q = ReflectionQuestion.values[_page - 1];
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _fields[q]!,
      builder: (context, value, _) {
        final hasText = value.text.trim().isNotEmpty;
        return Row(
          children: [
            Expanded(
              child: DaylightButton.secondary(
                label: hasText ? 'Clear & skip' : 'Skip',
                onPressed: () => _skip(q),
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: DaylightButton(
                label: 'Next',
                icon: Icons.arrow_forward_rounded,
                onPressed: _next,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Soft cross-fade as pages slide (opacity follows the page offset).
class _FadeOnScroll extends StatelessWidget {
  const _FadeOnScroll({required this.controller, required this.index, required this.child});

  final PageController controller;
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      child: child,
      builder: (context, child) {
        var opacity = 1.0;
        if (controller.hasClients && controller.position.haveDimensions) {
          final page = controller.page ?? controller.initialPage.toDouble();
          opacity = (1 - (page - index).abs() * 1.4).clamp(0.0, 1.0);
        }
        return Opacity(opacity: opacity, child: child);
      },
    );
  }
}

EdgeInsets _pagePadding(BuildContext context) =>
    EdgeInsets.fromLTRB(Space.screen, Space.md, Space.screen, Space.xxxl + MediaQuery.paddingOf(context).bottom);

// ------------------------------------------------------------- page 0

class _DaySummaryPage extends StatelessWidget {
  const _DaySummaryPage({
    required this.summary,
    required this.editing,
    required this.moving,
    required this.onMove,
    required this.onMoveAll,
  });

  final AsyncValue<DaySummary> summary;
  final bool editing;
  final Set<String> moving;
  final ValueChanged<DayTask> onMove;
  final ValueChanged<List<DayTask>> onMoveAll;

  @override
  Widget build(BuildContext context) {
    return switch (summary) {
      AsyncData(:final value) => _content(context, value),
      AsyncError() => const Center(
          child: EmptyState(
            icon: Icons.cloud_off_rounded,
            title: 'Couldn’t load your day',
            message: 'Something went wrong reading today’s habits and tasks. Please go back and try again.',
          ),
        ),
      _ => const Center(child: CircularProgressIndicator.adaptive()),
    };
  }

  Widget _content(BuildContext context, DaySummary s) {
    final dl = context.dl;
    final headline = s.isEmpty
        ? 'A quiet day'
        : s.percent >= 100
            ? 'You did everything you planned'
            : s.percent >= 60
                ? 'A good, steady day'
                : 'Every step counts';
    final detail = s.isEmpty
        ? 'Nothing was planned for today. That’s okay — take a moment to reflect anyway.'
        : 'You completed ${s.progress.completed} of ${Formatting.plural(s.progress.total, 'thing')} '
            'you planned today.';

    return ListView(
      padding: _pagePadding(context),
      children: [
        if (editing) ...[
          GlassCard(
            tint: dl.success,
            padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
            child: Row(
              children: [
                Icon(Icons.check_circle_rounded, color: dl.success, size: 20),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Text(
                    'You’ve already reviewed today. Your answers are loaded so you can update them.',
                    style: AppText.caption.copyWith(color: dl.textSecondary),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.md),
        ],
        GlassCard(
          blur: true,
          padding: const EdgeInsets.all(Space.xl),
          child: Row(
            children: [
              ResetRing(percent: s.percent, empty: s.isEmpty),
              const SizedBox(width: Space.xl),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('YOUR DAY', style: AppText.overline.copyWith(color: dl.accent)),
                    const SizedBox(height: Space.xs),
                    Text(headline, style: AppText.headline.copyWith(color: dl.textPrimary)),
                    const SizedBox(height: Space.sm),
                    Text(detail, style: AppText.caption.copyWith(color: dl.textSecondary)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        ResetStatsRow.fromSummary(s),
        _missedTasks(context, s),
        _streaks(context, s),
      ],
    );
  }

  Widget _missedTasks(BuildContext context, DaySummary s) {
    final dl = context.dl;
    if (s.tasksTotal == 0) return const SizedBox.shrink();
    if (s.remainingTasks.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: Space.xl),
        child: GlassCard(
          child: Row(
            children: [
              Icon(Icons.task_alt_rounded, color: dl.success),
              const SizedBox(width: Space.md),
              Expanded(
                child: Text('Every task is done. Nice work.', style: AppText.body.copyWith(color: dl.textPrimary)),
              ),
            ],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'Still open',
          subtitle: 'Nothing is marked done for you. Move what still matters to tomorrow.',
          actionLabel: s.remainingTasks.length > 1 ? 'Move all' : null,
          onAction: s.remainingTasks.length > 1 && moving.isEmpty ? () => onMoveAll(s.remainingTasks) : null,
        ),
        for (final t in s.remainingTasks)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            child: GlassCard(
              padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.sm, Space.sm),
              child: Row(
                children: [
                  Icon(Icons.radio_button_unchecked_rounded, size: 20, color: dl.textTertiary),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Text(
                      t.title,
                      style: AppText.body.copyWith(color: dl.textPrimary),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Semantics(
                    button: true,
                    label: 'Move ${t.title} to tomorrow',
                    excludeSemantics: true,
                    child: DaylightButton.ghost(
                      key: ValueKey('move-${t.id}'),
                      label: 'Tomorrow',
                      icon: Icons.east_rounded,
                      size: DaylightButtonSize.compact,
                      loading: moving.contains(t.id),
                      onPressed: moving.contains(t.id) ? null : () => onMove(t),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _streaks(BuildContext context, DaySummary s) {
    final dl = context.dl;
    final highlights = s.streaks.take(3).toList();
    final perfect = s.perfectDays.current;
    if (highlights.isEmpty && perfect == 0) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(title: 'Streaks'),
        GlassCard(
          padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
          child: Column(
            children: [
              if (perfect > 0)
                _StreakRow(
                  leading: TileIcon(icon: Icons.wb_sunny_rounded, color: dl.accent),
                  title: 'Perfect days',
                  count: perfect,
                  unit: 'day',
                ),
              for (final h in highlights)
                _StreakRow(
                  leading: TileIcon(icon: iconFor(h.habit.icon), color: Color(h.habit.color)),
                  title: h.habit.name,
                  count: h.streak.current,
                  unit: h.unitLabel,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StreakRow extends StatelessWidget {
  const _StreakRow({required this.leading, required this.title, required this.count, required this.unit});

  final Widget leading;
  final String title;
  final int count;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.sm),
      child: Row(
        children: [
          leading,
          const SizedBox(width: Space.md),
          Expanded(
            child: Text(
              title,
              style: AppText.bodyStrong.copyWith(color: dl.textPrimary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          StreakBadge(count: count, unit: unit, compact: true),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------- pages 1–3

class _QuestionPage extends StatelessWidget {
  const _QuestionPage({
    required this.question,
    required this.number,
    required this.controller,
    required this.onChanged,
    this.footer,
  });

  final ReflectionQuestion question;
  final int number;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return ListView(
      padding: _pagePadding(context),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        Text(
          'REFLECTION $number OF ${ReflectionQuestion.values.length}',
          style: AppText.overline.copyWith(color: dl.accent),
        ),
        const SizedBox(height: Space.sm),
        Semantics(
          header: true,
          child: Text(question.prompt, style: AppText.display.copyWith(color: dl.textPrimary, fontSize: 26)),
        ),
        const SizedBox(height: Space.sm),
        Text(question.hint, style: AppText.body.copyWith(color: dl.textSecondary)),
        const SizedBox(height: Space.xl),
        DaylightTextField(
          key: ValueKey('reflection-${question.name}'),
          controller: controller,
          hint: 'Write as much or as little as you like…',
          maxLength: kReflectionMaxLength,
          minLines: 5,
          maxLines: 10,
          keyboardType: TextInputType.multiline,
          textInputAction: TextInputAction.newline,
          onChanged: onChanged,
        ),
        if (footer != null) ...[const SizedBox(height: Space.lg), footer!],
        const SizedBox(height: Space.lg),
        const PrivacyNote(),
      ],
    );
  }
}

class _PriorityTaskToggle extends StatelessWidget {
  const _PriorityTaskToggle({required this.enabled, required this.value, required this.onChanged});

  final bool enabled;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return DaylightListGroup(
      children: [
        DaylightSwitchTile(
          title: 'Add as a task for tomorrow',
          subtitle: enabled
              ? 'Your priority will appear on tomorrow’s list when you finish.'
              : 'Write a priority above to add it to tomorrow.',
          icon: Icons.event_available_rounded,
          value: value,
          onChanged: enabled
              ? (v) {
                  Haptics.selection();
                  onChanged(v);
                }
              : null,
        ),
      ],
    );
  }
}

// ------------------------------------------------------------- page 4

class _FinalSummaryPage extends StatelessWidget {
  const _FinalSummaryPage({required this.summary, required this.draft, required this.onEdit});

  final AsyncValue<DaySummary> summary;
  final DailyResetDraft draft;
  final ValueChanged<ReflectionQuestion> onEdit;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final s = summary.value;
    if (s == null) return const Center(child: CircularProgressIndicator.adaptive());
    final answered = draft.answers.answeredCount;
    final priority = draft.answers.priorityTomorrow;
    return ListView(
      padding: _pagePadding(context),
      children: [
        GlassCard(
          blur: true,
          padding: const EdgeInsets.all(Space.xl),
          child: Column(
            children: [
              ResetRing(percent: s.percent, empty: s.isEmpty, size: 112),
              const SizedBox(height: Space.lg),
              Text(
                'Ready to close the day',
                style: AppText.title.copyWith(color: dl.textPrimary),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: Space.xs),
              Text(
                answered == 0
                    ? 'You skipped the questions — that’s fine. Marking the day reviewed still counts.'
                    : 'You answered ${Formatting.plural(answered, 'question')}. Take a breath — tomorrow is a fresh start.',
                style: AppText.caption.copyWith(color: dl.textSecondary),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        ResetStatsRow.fromSummary(s),
        const SectionHeader(title: 'Your reflection'),
        for (final q in ReflectionQuestion.values)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            child: ReflectionAnswerCard(question: q, answer: q.answerIn(draft.answers), onTap: () => onEdit(q)),
          ),
        if (draft.addPriorityAsTask && priority != null) ...[
          const SizedBox(height: Space.sm),
          Row(
            children: [
              Icon(Icons.event_available_rounded, size: 18, color: dl.accent),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Text(
                  'Your priority will be added to tomorrow’s tasks.',
                  style: AppText.caption.copyWith(color: dl.textSecondary),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: Space.lg),
        const PrivacyNote(),
      ],
    );
  }
}
