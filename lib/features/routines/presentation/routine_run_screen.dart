import 'dart:async';

import 'package:daylight/app/routes.dart';
import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/core/utilities/formatting.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../application/routine_stats.dart';
import '../application/routines_controller.dart';
import 'widgets/routine_cards.dart';

enum _Phase { loading, error, running, summary }

/// Full-screen, one-step-at-a-time routine runner.
///
/// Leaving (pause button or Android back) keeps the run in progress so it
/// can be resumed later today; "End" marks it exited; finishing every step
/// completes it and shows a summary.
class RoutineRunScreen extends ConsumerStatefulWidget {
  const RoutineRunScreen({super.key, required this.routineId});

  final String routineId;

  @override
  ConsumerState<RoutineRunScreen> createState() => _RoutineRunScreenState();
}

class _RoutineRunScreenState extends ConsumerState<RoutineRunScreen> {
  _Phase _phase = _Phase.loading;
  String? _error;

  /// True when the routine can't start because it has no steps (the error
  /// view then offers the editor instead of a retry).
  bool _needsSteps = false;
  Routine? _routine;
  List<RoutineStep> _steps = const [];
  RoutineRun? _run;
  int _index = 0;
  bool _busy = false;
  bool _leaving = false;

  // Step timer. Paused progress is kept per step so moving between steps
  // doesn't lose it.
  Timer? _ticker;
  int? _remaining;
  bool _timerRunning = false;
  final Map<String, int> _pausedRemaining = {};

  RoutinesController get _controller => ref.read(routinesControllerProvider);

  /// Done step ids that still exist in the routine (a run can hold ids of
  /// steps removed after it started).
  Set<String> get _done {
    final ids = _run?.completedStepIds.toSet() ?? const <String>{};
    return {for (final s in _steps) if (ids.contains(s.id)) s.id};
  }

  RoutineStep get _current => _steps[_index];

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _phase = _Phase.loading;
      _error = null;
      _needsSteps = false;
    });
    try {
      final run = await _controller.startRun(widget.routineId);
      final repo = ref.read(routineRepositoryProvider);
      final routine = await repo.getRoutine(widget.routineId);
      final steps = await repo.getSteps(widget.routineId);
      if (!mounted) return;
      if (routine == null) throw NotFoundException('routine', widget.routineId);
      setState(() {
        _routine = routine;
        _steps = steps;
        _run = run;
        _index = nextUndoneIndex(steps, run.completedStepIds.toSet()) ?? 0;
        _phase = _Phase.running;
      });
      _resetTimer();
    } catch (e) {
      if (mounted) {
        setState(() {
          _phase = _Phase.error;
          _error = e is AppException ? e.userMessage : 'Something went wrong. Please try again.';
          _needsSteps = e is ValidationException && e.field == 'steps';
        });
      }
    }
  }

  // ---------------------------------------------------------------- timer

  /// Loads the current step's timer (restoring paused progress unless
  /// [restart]).
  void _resetTimer({bool restart = false}) {
    _ticker?.cancel();
    _ticker = null;
    _timerRunning = false;
    if (_steps.isEmpty) {
      _remaining = null;
      return;
    }
    final step = _current;
    final minutes = step.durationMinutes;
    if (restart) _pausedRemaining.remove(step.id);
    _remaining = minutes == null ? null : (_pausedRemaining[step.id] ?? minutes * 60);
  }

  /// Remembers the current step's partly used timer before switching away.
  void _stashTimer() {
    if (_steps.isEmpty) return;
    final step = _current;
    final total = (step.durationMinutes ?? 0) * 60;
    final remaining = _remaining;
    if (remaining != null && remaining > 0 && remaining < total) {
      _pausedRemaining[step.id] = remaining;
    } else {
      _pausedRemaining.remove(step.id);
    }
  }

  void _toggleTimer() {
    final remaining = _remaining;
    if (remaining == null) return;
    Haptics.light();
    if (_timerRunning) {
      _ticker?.cancel();
      setState(() => _timerRunning = false);
      return;
    }
    if (remaining <= 0) _remaining = (_current.durationMinutes ?? 0) * 60;
    setState(() => _timerRunning = true);
    _ticker = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() {
        _remaining = (_remaining ?? 0) - 1;
        if (_remaining! <= 0) {
          _remaining = 0;
          _timerRunning = false;
          t.cancel();
          Haptics.success();
        }
      });
    });
  }

  // -------------------------------------------------------------- actions

  void _goTo(int index) {
    if (index < 0 || index >= _steps.length || index == _index) return;
    Haptics.selection();
    setState(() {
      _stashTimer();
      _index = index;
      _resetTimer();
    });
  }

  Future<void> _toggleCurrent() async {
    final run = _run;
    if (run == null || _busy) return;
    final step = _current;
    final markDone = !run.isStepDone(step.id);
    setState(() => _busy = true);
    try {
      final updated = await _controller.toggleStep(run.id, step.id, markDone);
      if (!mounted) return;
      markDone ? Haptics.medium() : Haptics.light();
      final done = updated.completedStepIds.toSet();
      final allDone = _steps.every((s) => done.contains(s.id));
      setState(() {
        _run = updated;
        _busy = false;
      });
      if (markDone) _pausedRemaining.remove(step.id);
      if (markDone && allDone) {
        await _finish();
      } else if (markDone) {
        final next = nextUndoneIndex(_steps, done, from: _index + 1);
        if (next != null) {
          setState(() {
            _index = next;
            _resetTimer();
          });
        }
      }
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      AppSnack.error(context, e.userMessage);
    }
  }

  Future<void> _finish() async {
    final run = _run;
    if (run == null) return;
    setState(() => _busy = true);
    try {
      final completed = await _controller.completeRun(run.id);
      if (!mounted) return;
      _ticker?.cancel();
      Haptics.success();
      setState(() {
        _run = completed;
        _busy = false;
        _phase = _Phase.summary;
      });
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      AppSnack.error(context, e.userMessage);
    }
  }

  void _pause() {
    _ticker?.cancel();
    Haptics.light();
    AppSnack.show(context, 'Routine paused — resume it any time today.');
    _close();
  }

  Future<void> _confirmPause() async {
    final ok = await confirm(
      context,
      title: 'Pause routine?',
      message: 'Your progress is saved. You can pick up where you left off any time today.',
      confirmLabel: 'Pause',
      cancelLabel: 'Keep going',
      icon: Icons.pause_rounded,
    );
    if (ok && mounted) _pause();
  }

  Future<void> _exit() async {
    final run = _run;
    if (run == null) return;
    final ok = await confirm(
      context,
      title: 'End this routine?',
      message: 'This run will be saved in your history as stopped early. You can start again later.',
      confirmLabel: 'End routine',
      cancelLabel: 'Keep going',
      destructive: true,
      icon: Icons.stop_rounded,
    );
    if (!ok || !mounted) return;
    try {
      await _controller.exitRun(run.id);
      if (!mounted) return;
      _ticker?.cancel();
      Haptics.medium();
      AppSnack.show(context, 'Routine ended');
      _close();
    } on AppException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    }
  }

  void _close() {
    // Leave the running phase first so the pop isn't intercepted.
    setState(() => _leaving = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final router = GoRouter.maybeOf(context);
      if (router != null && router.canPop()) {
        router.pop();
      } else if (router != null) {
        router.go(Routes.routineDetail(widget.routineId));
      } else {
        Navigator.of(context).maybePop();
      }
    });
  }

  Future<void> _showStepList() async {
    final picked = await showGlassSheet<int>(
      context,
      title: 'Steps',
      builder: (sheetContext) {
        final dl = sheetContext.dl;
        final color = Color(_routine!.color);
        return SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < _steps.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.sm),
                  child: GlassCard(
                    key: ValueKey('step-list-$i'),
                    onTap: () => Navigator.of(sheetContext).pop(i),
                    borderColor: i == _index ? color : null,
                    padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
                    child: Row(
                      children: [
                        Icon(
                          _done.contains(_steps[i].id) ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                          color: _done.contains(_steps[i].id) ? color : dl.textTertiary,
                        ),
                        const SizedBox(width: Space.md),
                        Expanded(
                          child: Text(_steps[i].title, style: AppText.bodyStrong.copyWith(color: dl.textPrimary)),
                        ),
                        if (_steps[i].durationMinutes != null)
                          Text(
                            Formatting.durationMinutes(_steps[i].durationMinutes!),
                            style: AppText.caption.copyWith(color: dl.textTertiary),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
    if (picked != null && mounted) _goTo(picked);
  }

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final color = _routine == null ? context.dl.accent : Color(_routine!.color);
    return PopScope(
      canPop: _phase != _Phase.running || _leaving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _phase == _Phase.running && !_leaving) _confirmPause();
      },
      child: Scaffold(
        backgroundColor: const Color(0x00000000),
        body: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0, -0.6),
                      radius: 1.2,
                      colors: [color.withValues(alpha: 0.22), color.withValues(alpha: 0.0)],
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: switch (_phase) {
                _Phase.loading => const Center(child: CircularProgressIndicator.adaptive()),
                _Phase.error => _errorView(context),
                _Phase.running => _runningView(context, color),
                _Phase.summary => _RunSummary(
                    routine: _routine!,
                    run: _run!,
                    stepCount: _steps.length,
                    onDone: _close,
                  ),
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _errorView(BuildContext context) {
    return Column(
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.all(Space.md),
            child: DaylightIconButton(icon: Icons.close_rounded, tooltip: 'Close', onPressed: _close),
          ),
        ),
        Expanded(
          child: Center(
            child: EmptyState(
              icon: _needsSteps ? Icons.playlist_add_rounded : Icons.error_outline_rounded,
              title: 'Can\'t start this routine',
              message: _error ?? 'Something went wrong. Please try again.',
              actionLabel: _needsSteps ? 'Edit routine' : 'Try again',
              onAction: _needsSteps
                  ? () => context.pushReplacement(Routes.routineEdit(widget.routineId))
                  : _start,
            ),
          ),
        ),
      ],
    );
  }

  Widget _runningView(BuildContext context, Color color) {
    final dl = context.dl;
    final step = _current;
    final done = _done;
    final isDone = done.contains(step.id);
    final allDone = _steps.every((s) => done.contains(s.id));
    final motion = Motion.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.screen, Space.sm, Space.screen, Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              DaylightIconButton(
                key: const ValueKey('run-exit'),
                icon: Icons.close_rounded,
                tooltip: 'End routine',
                onPressed: _busy ? null : _exit,
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      _routine!.name,
                      style: AppText.label.copyWith(color: dl.textSecondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${done.length} of ${_steps.length} done',
                      key: const ValueKey('run-count'),
                      style: AppText.caption.copyWith(color: dl.textTertiary),
                    ),
                  ],
                ),
              ),
              DaylightIconButton(
                key: const ValueKey('run-pause'),
                icon: Icons.pause_rounded,
                tooltip: 'Pause routine',
                onPressed: _busy ? null : _pause,
              ),
            ],
          ),
          const SizedBox(height: Space.lg),
          _SegmentBar(
            steps: _steps,
            done: done,
            current: _index,
            color: color,
            onTap: _goTo,
          ),
          const SizedBox(height: Space.lg),
          Expanded(
            child: AnimatedSwitcher(
              duration: motion.medium,
              switchInCurve: Motion.emphasizedCurve,
              switchOutCurve: Motion.exit,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween(begin: const Offset(0, 0.03), end: Offset.zero).animate(animation),
                  child: child,
                ),
              ),
              child: SingleChildScrollView(
                key: ValueKey('run-step-${step.id}'),
                child: GlassCard(
                  blur: true,
                  tint: color,
                  radius: Radii.xl,
                  padding: const EdgeInsets.all(Space.xxl),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'STEP ${_index + 1} OF ${_steps.length}',
                            style: AppText.overline.copyWith(color: color),
                          ),
                          const Spacer(),
                          AnimatedOpacity(
                            opacity: isDone ? 1 : 0,
                            duration: motion.fast,
                            child: Row(
                              children: [
                                Icon(Icons.check_circle_rounded, size: 16, color: dl.success),
                                const SizedBox(width: Space.xs),
                                Text('Done', style: AppText.caption.copyWith(color: dl.success)),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: Space.md),
                      Semantics(
                        header: true,
                        child: Text(
                          step.title,
                          key: const ValueKey('run-step-title'),
                          style: AppText.hero.copyWith(color: dl.textPrimary, fontSize: 34),
                        ),
                      ),
                      if (step.description != null) ...[
                        const SizedBox(height: Space.md),
                        Text(step.description!, style: AppText.body.copyWith(color: dl.textSecondary, fontSize: 17)),
                      ],
                      if (_remaining != null) ...[
                        const SizedBox(height: Space.xxl),
                        Center(child: _timer(context, color)),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: Space.lg),
          Row(
            children: [
              DaylightIconButton(
                key: const ValueKey('run-prev'),
                icon: Icons.chevron_left_rounded,
                tooltip: 'Previous step',
                size: 48,
                onPressed: _index > 0 ? () => _goTo(_index - 1) : null,
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: allDone
                    ? DaylightButton(
                        key: const ValueKey('run-finish'),
                        label: 'Finish routine',
                        icon: Icons.flag_rounded,
                        loading: _busy,
                        onPressed: _busy ? null : _finish,
                      )
                    : isDone
                        ? DaylightButton.secondary(
                            key: const ValueKey('run-undo'),
                            label: 'Mark not done',
                            icon: Icons.undo_rounded,
                            loading: _busy,
                            onPressed: _busy ? null : _toggleCurrent,
                          )
                        : DaylightButton(
                            key: const ValueKey('run-done'),
                            label: 'Mark done',
                            icon: Icons.check_rounded,
                            loading: _busy,
                            onPressed: _busy ? null : _toggleCurrent,
                          ),
              ),
              const SizedBox(width: Space.md),
              DaylightIconButton(
                key: const ValueKey('run-next'),
                icon: Icons.chevron_right_rounded,
                tooltip: 'Next step',
                size: 48,
                onPressed: _index < _steps.length - 1 ? () => _goTo(_index + 1) : null,
              ),
            ],
          ),
          const SizedBox(height: Space.sm),
          Center(
            child: DaylightButton.ghost(
              key: const ValueKey('run-all-steps'),
              label: 'All steps',
              icon: Icons.format_list_numbered_rounded,
              onPressed: _showStepList,
            ),
          ),
        ],
      ),
    );
  }

  Widget _timer(BuildContext context, Color color) {
    final dl = context.dl;
    final total = (_current.durationMinutes ?? 1) * 60;
    final remaining = _remaining ?? total;
    final finished = remaining <= 0;
    return Column(
      children: [
        ProgressRing(
          key: const ValueKey('run-timer-ring'),
          value: total == 0 ? 0 : remaining / total,
          size: 150,
          strokeWidth: 9,
          color: color,
          duration: const Duration(milliseconds: 900),
          semanticLabel: finished ? 'Time is up' : '${formatCountdown(remaining)} remaining',
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                finished ? 'Time\'s up' : formatCountdown(remaining),
                key: const ValueKey('run-timer-text'),
                style: (finished ? AppText.headline : AppText.numeric).copyWith(color: dl.textPrimary),
              ),
              Text(
                _timerRunning ? 'remaining' : (finished ? 'nicely done' : 'timer'),
                style: AppText.caption.copyWith(color: dl.textTertiary),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            DaylightButton.secondary(
              key: const ValueKey('run-timer-toggle'),
              label: _timerRunning ? 'Pause timer' : (finished ? 'Restart timer' : (remaining < total ? 'Resume timer' : 'Start timer')),
              icon: _timerRunning ? Icons.pause_rounded : Icons.play_arrow_rounded,
              expand: false,
              size: DaylightButtonSize.compact,
              onPressed: _toggleTimer,
            ),
            if (!_timerRunning && remaining < total && !finished) ...[
              const SizedBox(width: Space.sm),
              DaylightIconButton(
                key: const ValueKey('run-timer-reset'),
                icon: Icons.replay_rounded,
                tooltip: 'Reset timer',
                onPressed: () {
                  Haptics.light();
                  setState(() => _resetTimer(restart: true));
                },
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// Tappable segmented progress bar; each segment jumps to its step.
class _SegmentBar extends StatelessWidget {
  const _SegmentBar({
    required this.steps,
    required this.done,
    required this.current,
    required this.color,
    required this.onTap,
  });

  final List<RoutineStep> steps;
  final Set<String> done;
  final int current;
  final Color color;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final motion = Motion.of(context);
    return Row(
      key: const ValueKey('run-progress'),
      children: [
        for (var i = 0; i < steps.length; i++)
          Expanded(
            child: Semantics(
              button: true,
              selected: i == current,
              label: 'Step ${i + 1}: ${steps[i].title}${done.contains(steps[i].id) ? ', done' : ''}',
              excludeSemantics: true,
              child: GestureDetector(
                key: ValueKey('segment-$i'),
                behavior: HitTestBehavior.opaque,
                onTap: () => onTap(i),
                child: Padding(
                  padding: EdgeInsets.only(right: i == steps.length - 1 ? 0 : Space.xs, top: Space.sm, bottom: Space.sm),
                  child: AnimatedContainer(
                    duration: motion.medium,
                    curve: Motion.standard,
                    height: i == current ? 8 : 6,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(Radii.pill),
                      color: done.contains(steps[i].id)
                          ? color
                          : i == current
                              ? color.withValues(alpha: 0.45)
                              : dl.textTertiary.withValues(alpha: 0.22),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Celebratory end screen.
class _RunSummary extends StatelessWidget {
  const _RunSummary({required this.routine, required this.run, required this.stepCount, required this.onDone});

  final Routine routine;
  final RoutineRun run;
  final int stepCount;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final motion = Motion.of(context);
    final color = Color(routine.color);
    final completedAt = run.completedAt ?? run.startedAt;
    final taken = completedAt.difference(run.startedAt);
    return SingleChildScrollView(
      key: const ValueKey('run-summary'),
      padding: const EdgeInsets.fromLTRB(Space.screen, Space.huge, Space.screen, Space.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.6, end: 1),
              duration: motion.emphasized,
              curve: Motion.spring,
              builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
              child: ProgressRing(
                value: 1,
                size: 148,
                strokeWidth: 10,
                color: color,
                duration: motion.emphasized,
                semanticLabel: 'Routine complete',
                child: RoutineIconTile(icon: routine.icon, color: color, size: 72),
              ),
            ),
          ),
          const SizedBox(height: Space.xxl),
          Semantics(
            header: true,
            child: Text(
              'Routine complete',
              textAlign: TextAlign.center,
              style: AppText.display.copyWith(color: dl.textPrimary),
            ),
          ),
          const SizedBox(height: Space.sm),
          Text(
            '${routine.name} is done. Lovely work.',
            textAlign: TextAlign.center,
            style: AppText.body.copyWith(color: dl.textSecondary),
          ),
          const SizedBox(height: Space.xxl),
          Row(
            children: [
              Expanded(
                child: _SummaryStat(
                  key: const ValueKey('summary-steps'),
                  icon: Icons.check_circle_rounded,
                  color: dl.success,
                  value: '${run.completedStepIds.length} of ${run.totalSteps == 0 ? stepCount : run.totalSteps}',
                  label: 'steps completed',
                ),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: _SummaryStat(
                  key: const ValueKey('summary-time'),
                  icon: Icons.schedule_rounded,
                  color: color,
                  value: formatTimeTaken(taken),
                  label: 'time taken',
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.xxxl),
          DaylightButton(key: const ValueKey('summary-done'), label: 'Done', icon: Icons.check_rounded, onPressed: onDone),
        ],
      ),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  const _SummaryStat({super.key, required this.icon, required this.color, required this.value, required this.label});

  final IconData icon;
  final Color color;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return GlassCard(
      padding: const EdgeInsets.all(Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: Space.sm),
          Text(value, style: AppText.headline.copyWith(color: dl.textPrimary)),
          Text(label, style: AppText.caption.copyWith(color: dl.textSecondary)),
        ],
      ),
    );
  }
}
