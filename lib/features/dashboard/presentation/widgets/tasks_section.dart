import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/dashboard_controller.dart';
import '../dashboard_actions.dart';
import 'dashboard_common.dart';

/// Today's task list: check / uncheck, swipe to delete (with undo) and
/// long-press to rename or move.
class TasksSection extends ConsumerStatefulWidget {
  const TasksSection({super.key});

  @override
  ConsumerState<TasksSection> createState() => _TasksSectionState();
}

class _TasksSectionState extends ConsumerState<TasksSection> {
  /// Tasks swiped away whose delete has not reached the stream yet. A
  /// dismissed [Dismissible] must leave the tree immediately.
  final Set<String> _dismissed = {};

  Future<void> _delete(DayTask task, List<DayTask> visible) async {
    setState(() => _dismissed.add(task.id));
    Haptics.medium();
    final controller = ref.read(dashboardControllerProvider);
    final messengerContext = context;
    try {
      final deleted = await controller.deleteTask(task, visible);
      if (!messengerContext.mounted) return;
      AppSnack.show(
        messengerContext,
        'Task deleted',
        actionLabel: 'Undo',
        duration: const Duration(seconds: 4),
        onAction: () async {
          try {
            await controller.restoreTask(deleted);
          } on AppException catch (e) {
            if (messengerContext.mounted) AppSnack.error(messengerContext, e.userMessage);
          }
        },
      );
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _dismissed.remove(task.id));
      AppSnack.error(context, e.userMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tasks = ref.watch(todayTasksProvider);
    final list = tasks.value;
    if (list != null) {
      // Forget dismissed ids once the stream no longer contains them.
      _dismissed.removeWhere((id) => !list.any((t) => t.id == id));
    }
    final visible = list?.where((t) => !_dismissed.contains(t.id)).toList();
    final done = visible?.where((t) => t.isDone).length ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'Tasks',
          subtitle: visible == null || visible.isEmpty ? null : '$done of ${visible.length} done',
          actionLabel: 'Add',
          onAction: () => showQuickAddSheet(context, ref, showShortcuts: false),
        ),
        tasks.when(
          skipLoadingOnReload: true,
          loading: () => const SectionLoading(rows: 1),
          error: (_, _) => SectionError(
            message: 'We couldn\'t load today\'s tasks.',
            onRetry: () => ref.invalidate(todayTasksProvider),
          ),
          data: (_) {
            final items = visible ?? const <DayTask>[];
            if (items.isEmpty) {
              return InlinePrompt(
                icon: Icons.playlist_add_rounded,
                title: 'Plan your day',
                message: 'Add one or two things you want to get done today.',
                onTap: () => showQuickAddSheet(context, ref, showShortcuts: false),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final t in items)
                  Padding(
                    key: ValueKey('task-${t.id}'),
                    padding: const EdgeInsets.only(bottom: Space.sm),
                    child: _SwipeToDelete(
                      id: t.id,
                      onDismissed: () => _delete(t, items),
                      child: TaskRow(task: t),
                    ),
                  ),
                const _SwipeHint(),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _SwipeToDelete extends StatelessWidget {
  const _SwipeToDelete({required this.id, required this.onDismissed, required this.child});

  final String id;
  final VoidCallback onDismissed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return Dismissible(
      key: ValueKey('dismiss-$id'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onDismissed(),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: Space.xl),
        decoration: BoxDecoration(
          color: dl.danger.withValues(alpha: dl.isDark ? 0.28 : 0.16),
          borderRadius: BorderRadius.circular(Radii.lg),
        ),
        child: Icon(Icons.delete_rounded, color: dl.danger),
      ),
      child: child,
    );
  }
}

class _SwipeHint extends StatelessWidget {
  const _SwipeHint();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.xs, Space.xs, Space.xs, 0),
      child: Text(
        'Swipe left to delete · Press and hold to edit',
        style: AppText.caption.copyWith(color: context.dl.textTertiary),
      ),
    );
  }
}

/// A task: check, title (struck through when done); long-press to edit.
class TaskRow extends ConsumerStatefulWidget {
  const TaskRow({super.key, required this.task});

  final DayTask task;

  @override
  ConsumerState<TaskRow> createState() => _TaskRowState();
}

class _TaskRowState extends ConsumerState<TaskRow> {
  bool? _pending;

  @override
  void didUpdateWidget(TaskRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_pending != null && widget.task.isDone == _pending) _pending = null;
  }

  Future<void> _toggle() async {
    final next = !(_pending ?? widget.task.isDone);
    setState(() => _pending = next);
    try {
      await ref.read(dashboardControllerProvider).toggleTask(widget.task.id);
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _pending = null);
      AppSnack.error(context, e.userMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final task = widget.task;
    final checked = _pending ?? task.isDone;
    final motion = Motion.of(context);

    return GlassCard(
      onLongPress: () {
        Haptics.medium();
        showTaskEditSheet(context, ref, task);
      },
      padding: const EdgeInsets.fromLTRB(Space.xs, Space.xs, Space.lg, Space.xs),
      child: Row(
        children: [
          AnimatedCheck(
            key: ValueKey('task-check-${task.id}'),
            checked: checked,
            size: 26,
            semanticLabel: checked ? '${task.title}, done. Tap to undo' : 'Complete ${task.title}',
            onChanged: (_) => _toggle(),
          ),
          const SizedBox(width: Space.xs),
          Expanded(
            child: AnimatedDefaultTextStyle(
              duration: motion.medium,
              style: AppText.body.copyWith(
                color: checked ? dl.textTertiary : dl.textPrimary,
                decoration: checked ? TextDecoration.lineThrough : TextDecoration.none,
                decorationColor: dl.textTertiary,
              ),
              child: Text(task.title, maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
          ),
        ],
      ),
    );
  }
}
