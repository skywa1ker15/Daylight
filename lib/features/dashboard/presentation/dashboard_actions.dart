import 'package:daylight/app/routes.dart';
import 'package:daylight/core/domain/limit_policy.dart';
import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/core/utilities/validation.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../application/dashboard_controller.dart';

/// Opens the quick-add sheet: add a task for today, or jump to creating a
/// habit / routine. [showShortcuts] false shows the task field only.
Future<void> showQuickAddSheet(BuildContext context, WidgetRef ref, {bool showShortcuts = true}) async {
  final choice = await showGlassSheet<_QuickAddChoice>(
    context,
    title: showShortcuts ? 'Quick add' : 'New task',
    builder: (_) => _QuickAddSheet(showShortcuts: showShortcuts),
  );
  if (!context.mounted || choice == null) return;
  switch (choice) {
    case _QuickAddChoice.taskAdded:
      AppSnack.success(context, 'Added to today');
    case _QuickAddChoice.newHabit:
      await openNewHabit(context, ref);
    case _QuickAddChoice.newRoutine:
      await openNewRoutine(context, ref);
  }
}

/// Opens the habit editor, or explains the free-plan limit.
Future<void> openNewHabit(BuildContext context, WidgetRef ref) async {
  final LimitDecision decision;
  try {
    decision = await ref.read(dashboardControllerProvider).checkNewHabit();
  } on AppException catch (e) {
    if (context.mounted) AppSnack.error(context, e.userMessage);
    return;
  }
  if (!context.mounted) return;
  if (decision.allowed) {
    await context.push(Routes.habitNew);
  } else {
    await showLimitSheet(context, decision);
  }
}

/// Opens the routine editor, or explains the custom-routine limit (and
/// points to the always-free templates).
Future<void> openNewRoutine(BuildContext context, WidgetRef ref) async {
  final LimitDecision decision;
  try {
    decision = await ref.read(dashboardControllerProvider).checkNewRoutine();
  } on AppException catch (e) {
    if (context.mounted) AppSnack.error(context, e.userMessage);
    return;
  }
  if (!context.mounted) return;
  if (decision.allowed) {
    await context.push(Routes.routineNew);
  } else {
    await showLimitSheet(context, decision);
  }
}

/// Explains a blocked action and offers Daylight Plus.
Future<void> showLimitSheet(BuildContext context, LimitDecision decision) async {
  Haptics.warning();
  final isRoutine = decision.kind == LimitKind.customRoutines;
  final go = await showGlassSheet<String>(
    context,
    title: isRoutine ? 'Routine limit reached' : 'Habit limit reached',
    builder: (sheetContext) {
      final dl = sheetContext.dl;
      return SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Align(alignment: Alignment.centerLeft, child: PremiumBadge()),
            const SizedBox(height: Space.md),
            Text(
              decision.message ?? 'This is part of Daylight Plus.',
              style: AppText.body.copyWith(color: dl.textSecondary),
            ),
            const SizedBox(height: Space.xxl),
            DaylightButton(
              label: 'See Daylight Plus',
              icon: Icons.auto_awesome_rounded,
              onPressed: () => Navigator.of(sheetContext).pop(Routes.premium),
            ),
            if (isRoutine) ...[
              const SizedBox(height: Space.sm),
              DaylightButton.secondary(
                label: 'Browse free templates',
                onPressed: () => Navigator.of(sheetContext).pop(Routes.routines),
              ),
            ],
            const SizedBox(height: Space.sm),
            DaylightButton.ghost(label: 'Not now', expand: true, onPressed: () => Navigator.of(sheetContext).pop()),
          ],
        ),
      );
    },
  );
  if (!context.mounted || go == null) return;
  if (go == Routes.premium) {
    await context.push(Routes.premium);
  } else {
    context.go(go);
  }
}

enum _QuickAddChoice { taskAdded, newHabit, newRoutine }

class _QuickAddSheet extends ConsumerStatefulWidget {
  const _QuickAddSheet({required this.showShortcuts});

  final bool showShortcuts;

  @override
  ConsumerState<_QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends ConsumerState<_QuickAddSheet> {
  final _controller = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() => _error = null));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (_controller.text.trim().isEmpty) {
      Haptics.warning();
      setState(() => _error = 'Give your task a short name.');
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(dashboardControllerProvider).addTask(_controller.text);
      Haptics.medium();
      if (mounted) Navigator.of(context).pop(_QuickAddChoice.taskAdded);
    } on ValidationException catch (e) {
      Haptics.warning();
      if (mounted) setState(() => _error = e.userMessage);
    } on AppException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DaylightTextField(
            controller: _controller,
            label: 'Task for today',
            hint: 'e.g. Call the dentist',
            autofocus: true,
            maxLength: TextLimits.taskTitle,
            errorText: _error,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: Space.lg),
          DaylightButton(
            key: const ValueKey('quick-add-task-submit'),
            label: 'Add task',
            icon: Icons.add_rounded,
            loading: _saving,
            onPressed: _controller.text.trim().isEmpty ? null : _submit,
          ),
          if (widget.showShortcuts) ...[
            const SizedBox(height: Space.xxl),
            Text('Or create', style: AppText.overline.copyWith(color: dl.textTertiary)),
            const SizedBox(height: Space.sm),
            Row(
              children: [
                Expanded(
                  child: _ShortcutTile(
                    icon: Icons.task_alt_rounded,
                    label: 'New habit',
                    onTap: () => Navigator.of(context).pop(_QuickAddChoice.newHabit),
                  ),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: _ShortcutTile(
                    icon: Icons.event_repeat_rounded,
                    label: 'New routine',
                    onTap: () => Navigator.of(context).pop(_QuickAddChoice.newRoutine),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ShortcutTile extends StatelessWidget {
  const _ShortcutTile({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return GlassCard(
      onTap: onTap,
      elevation: 0,
      padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.lg),
      child: Column(
        children: [
          TileIcon(icon: icon, size: 40),
          const SizedBox(height: Space.sm),
          Text(label, style: AppText.bodyStrong.copyWith(color: dl.textPrimary)),
        ],
      ),
    );
  }
}

/// Long-press sheet for a task: rename, move to tomorrow or delete.
Future<void> showTaskEditSheet(BuildContext context, WidgetRef ref, DayTask task) async {
  final controller = ref.read(dashboardControllerProvider);
  final result = await showGlassSheet<_TaskEditOutcome>(
    context,
    title: 'Edit task',
    builder: (_) => _TaskEditSheet(task: task),
  );
  if (!context.mounted || result == null) return;
  Future<void> undo(Future<void> Function() action) async {
    try {
      await action();
    } on AppException catch (e) {
      if (context.mounted) AppSnack.error(context, e.userMessage);
    }
  }

  switch (result.kind) {
    case _TaskEditResult.renamed:
      AppSnack.success(context, 'Task updated');
    case _TaskEditResult.moved:
      AppSnack.show(
        context,
        'Moved to tomorrow',
        actionLabel: 'Undo',
        duration: const Duration(seconds: 4),
        onAction: () => undo(() => controller.moveTaskToToday(task.id)),
      );
    case _TaskEditResult.deleted:
      final deleted = result.deleted!;
      AppSnack.show(
        context,
        'Task deleted',
        actionLabel: 'Undo',
        duration: const Duration(seconds: 4),
        onAction: () => undo(() => controller.restoreTask(deleted)),
      );
  }
}

enum _TaskEditResult { renamed, moved, deleted }

class _TaskEditOutcome {
  const _TaskEditOutcome(this.kind, [this.deleted]);

  final _TaskEditResult kind;

  /// Set for [_TaskEditResult.deleted], to undo the delete.
  final DeletedTask? deleted;
}

class _TaskEditSheet extends ConsumerStatefulWidget {
  const _TaskEditSheet({required this.task});

  final DayTask task;

  @override
  ConsumerState<_TaskEditSheet> createState() => _TaskEditSheetState();
}

class _TaskEditSheetState extends ConsumerState<_TaskEditSheet> {
  late final _controller = TextEditingController(text: widget.task.title);
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _run(Future<_TaskEditOutcome> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final outcome = await action();
      if (mounted) Navigator.of(context).pop(outcome);
    } on ValidationException catch (e) {
      Haptics.warning();
      if (mounted) setState(() => _error = e.userMessage);
    } on AppException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (_controller.text.trim().isEmpty) {
      Haptics.warning();
      setState(() => _error = 'A task needs a name.');
      return;
    }
    if (_controller.text.trim() == widget.task.title) {
      Navigator.of(context).pop();
      return;
    }
    await _run(() async {
      await ref.read(dashboardControllerProvider).renameTask(widget.task.id, _controller.text);
      return const _TaskEditOutcome(_TaskEditResult.renamed);
    });
  }

  Future<void> _delete() async {
    final ok = await confirm(
      context,
      title: 'Delete this task?',
      message: '“${widget.task.title}” will be removed from today.',
      confirmLabel: 'Delete',
      destructive: true,
      icon: Icons.delete_rounded,
    );
    if (!ok || !mounted) return;
    await _run(() async {
      final visible = ref.read(todayTasksProvider).value ?? const <DayTask>[];
      final deleted = await ref.read(dashboardControllerProvider).deleteTask(widget.task, visible);
      return _TaskEditOutcome(_TaskEditResult.deleted, deleted);
    });
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DaylightTextField(
            controller: _controller,
            label: 'Task',
            autofocus: true,
            maxLength: TextLimits.taskTitle,
            errorText: _error,
            textInputAction: TextInputAction.done,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: Space.lg),
          DaylightButton(label: 'Save', loading: _busy, onPressed: _save),
          const SizedBox(height: Space.sm),
          DaylightButton.secondary(
            label: 'Move to tomorrow',
            icon: Icons.east_rounded,
            onPressed: _busy
                ? null
                : () => _run(() async {
                    await ref.read(dashboardControllerProvider).moveTaskToTomorrow(widget.task.id);
                    return const _TaskEditOutcome(_TaskEditResult.moved);
                  }),
          ),
          const SizedBox(height: Space.sm),
          DaylightButton.ghost(
            label: 'Delete task',
            icon: Icons.delete_rounded,
            expand: true,
            onPressed: _busy ? null : _delete,
          ),
        ],
      ),
    );
  }
}

/// Explains the perfect-day streak shown in the progress hero.
Future<void> showStreakInfoSheet(BuildContext context, {required int current, required int longest}) {
  Haptics.light();
  return showGlassSheet<void>(
    context,
    title: 'Perfect-day streak',
    builder: (sheetContext) {
      final dl = sheetContext.dl;
      return SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: StreakBadge(count: current, large: true),
            ),
            const SizedBox(height: Space.lg),
            Text(
              'Counts the days in a row on which you completed every habit scheduled for that day.',
              style: AppText.body.copyWith(color: dl.textPrimary),
            ),
            const SizedBox(height: Space.sm),
            Text(
              'Days with nothing scheduled and flexible weekly habits never break it, and today only '
              'counts once everything is done — so there\'s still time.',
              style: AppText.body.copyWith(color: dl.textSecondary),
            ),
            const SizedBox(height: Space.lg),
            Text(
              'Longest: ${longest == 1 ? '1 day' : '$longest days'}',
              style: AppText.bodyStrong.copyWith(color: dl.textSecondary),
            ),
            const SizedBox(height: Space.xxl),
            DaylightButton(label: 'Got it', onPressed: () => Navigator.of(sheetContext).pop()),
          ],
        ),
      );
    },
  );
}
