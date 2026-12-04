import 'package:daylight/app/routes.dart';
import 'package:daylight/core/domain/schedule.dart';
import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/core/utilities/formatting.dart';
import 'package:daylight/core/utilities/validation.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../application/routine_editor_draft.dart';
import '../application/routine_stats.dart';
import '../application/routines_controller.dart';
import 'widgets/routine_cards.dart';
import 'widgets/routine_limit_sheet.dart';
import 'widgets/step_sheet.dart';

/// Creates a custom routine ([routineId] null) or edits an existing one.
class RoutineEditorScreen extends ConsumerStatefulWidget {
  const RoutineEditorScreen({super.key, this.routineId});

  final String? routineId;

  @override
  ConsumerState<RoutineEditorScreen> createState() => _RoutineEditorScreenState();
}

class _RoutineEditorScreenState extends ConsumerState<RoutineEditorScreen> {
  RoutineEditorDraft? _draft;
  Object? _loadError;
  bool _notFound = false;
  bool _saving = false;
  bool _dirty = false;
  EditorErrors _errors = const EditorErrors();

  /// A colour outside the palette (e.g. from a template), kept selectable
  /// even after another colour is picked.
  int? _extraColor;

  final _name = TextEditingController();
  final _description = TextEditingController();

  bool get _isNew => widget.routineId == null;

  @override
  void initState() {
    super.initState();
    if (_isNew) {
      _draft = RoutineEditorDraft();
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loadError = null;
      _notFound = false;
    });
    try {
      final repo = ref.read(routineRepositoryProvider);
      final routine = await repo.getRoutine(widget.routineId!);
      if (routine == null) {
        if (mounted) setState(() => _notFound = true);
        return;
      }
      final steps = await repo.getSteps(routine.id);
      if (!mounted) return;
      final draft = RoutineEditorDraft.fromRoutine(routine, steps);
      _name.text = draft.name;
      _description.text = draft.description;
      setState(() {
        _draft = draft;
        _extraColor = kHabitColors.contains(draft.color) ? null : draft.color;
      });
    } catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  void _edit(void Function(RoutineEditorDraft d) change) {
    setState(() {
      change(_draft!);
      _dirty = true;
    });
  }

  // ------------------------------------------------------------- actions

  Future<void> _save() async {
    final draft = _draft!;
    draft
      ..name = _name.text
      ..description = _description.text;
    final errors = draft.validate();
    setState(() => _errors = errors);
    if (!errors.isEmpty) {
      AppSnack.error(context, errors.name ?? errors.schedule ?? errors.steps!);
      return;
    }
    setState(() => _saving = true);
    try {
      final saved = await ref.read(routinesControllerProvider).save(draft);
      if (!mounted) return;
      Haptics.success();
      _dirty = false;
      if (_isNew) {
        AppSnack.success(context, '${saved.name} created');
        context.pushReplacement(Routes.routineDetail(saved.id));
      } else {
        AppSnack.success(context, 'Changes saved');
        _close();
      }
    } on LimitReachedException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      await showRoutineLimitSheet(context, e.userMessage);
    } on ValidationException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        if (e.field == 'name') _errors = EditorErrors(name: e.userMessage);
      });
      AppSnack.error(context, e.userMessage);
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      AppSnack.error(context, e.userMessage);
    }
  }

  Future<void> _delete() async {
    final draft = _draft!;
    final ok = await confirm(
      context,
      title: 'Delete ${draft.name.trim().isEmpty ? 'routine' : draft.name.trim()}?',
      message: 'This removes the routine, its steps and its completion history. This can\'t be undone.',
      confirmLabel: 'Delete',
      destructive: true,
      icon: Icons.delete_rounded,
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(routinesControllerProvider).delete(draft.routineId!);
      if (!mounted) return;
      _dirty = false;
      Haptics.medium();
      AppSnack.show(context, 'Routine deleted');
      context.go(Routes.routines);
    } on AppException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    }
  }

  void _close() {
    final router = GoRouter.maybeOf(context);
    if (router != null && router.canPop()) {
      router.pop();
    } else if (router != null) {
      router.go(Routes.routines);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _maybeLeave() async {
    if (!_dirty) {
      _close();
      return;
    }
    final discard = await confirm(
      context,
      title: 'Discard changes?',
      message: 'Your edits to this routine haven\'t been saved.',
      confirmLabel: 'Discard',
      cancelLabel: 'Keep editing',
      destructive: true,
    );
    if (discard && mounted) {
      _dirty = false;
      _close();
    }
  }

  Future<void> _addStep() async {
    final step = await showStepSheet(context);
    if (step == null || !mounted) return;
    _edit((d) => d.steps = [...d.steps, step]);
    setState(() => _errors = EditorErrors(name: _errors.name, schedule: _errors.schedule));
  }

  Future<void> _editStep(int index) async {
    final step = await showStepSheet(context, existing: _draft!.steps[index]);
    if (step == null || !mounted) return;
    _edit((d) => d.steps = [...d.steps]..[index] = step);
  }

  void _removeStep(int index) {
    final removed = _draft!.steps[index];
    _edit((d) => d.steps = [...d.steps]..removeAt(index));
    Haptics.light();
    AppSnack.show(
      context,
      'Step removed',
      actionLabel: 'Undo',
      onAction: () {
        if (!mounted || _draft == null) return;
        _edit((d) {
          final at = index.clamp(0, d.steps.length);
          d.steps = [...d.steps]..insert(at, removed);
        });
      },
    );
  }

  void _reorder(int oldIndex, int newIndex) {
    if (newIndex == oldIndex) return;
    Haptics.selection();
    _edit((d) {
      final list = [...d.steps];
      final item = list.removeAt(oldIndex);
      list.insert(newIndex, item);
      d.steps = list;
    });
  }

  Future<void> _pickReminder() async {
    final current = _draft!.reminderMinutes ?? _defaultReminder(_draft!.timeOfDay);
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
      helpText: 'Reminder time',
    );
    if (picked == null || !mounted) return;
    _edit((d) => d.reminderMinutes = picked.hour * 60 + picked.minute);
  }

  static int _defaultReminder(RoutineTimeOfDay t) => switch (t) {
        RoutineTimeOfDay.morning => 7 * 60,
        RoutineTimeOfDay.afternoon => 13 * 60,
        RoutineTimeOfDay.evening => 21 * 60,
        RoutineTimeOfDay.anytime => 9 * 60,
      };

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final title = _isNew ? 'New routine' : 'Edit routine';
    final draft = _draft;
    if (draft == null) {
      return DaylightPage(
        title: title,
        body: Center(
          child: _notFound
              ? const EmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'Routine not found',
                  message: 'It may have been deleted on another device.',
                )
              : _loadError != null
                  ? EmptyState(
                      icon: Icons.error_outline_rounded,
                      title: 'Couldn\'t open this routine',
                      message: _loadError is AppException
                          ? (_loadError! as AppException).userMessage
                          : 'Something went wrong. Please try again.',
                      actionLabel: 'Try again',
                      onAction: _load,
                    )
                  : const CircularProgressIndicator.adaptive(),
        ),
      );
    }

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _maybeLeave();
      },
      child: DaylightPage(
        title: title,
        backIcon: Icons.close_rounded,
        onBack: _maybeLeave,
        actions: [
          if (!_isNew)
            DaylightIconButton(
              key: const ValueKey('delete-routine'),
              icon: Icons.delete_rounded,
              tooltip: 'Delete routine',
              iconColor: context.dl.danger,
              onPressed: _saving ? null : _delete,
            ),
        ],
        bottom: DaylightButton(
          key: const ValueKey('save-routine'),
          label: _isNew ? 'Create routine' : 'Save changes',
          icon: Icons.check_rounded,
          loading: _saving,
          onPressed: _saving ? null : _save,
        ),
        body: _form(context, draft),
      ),
    );
  }

  Widget _form(BuildContext context, RoutineEditorDraft d) {
    final dl = context.dl;
    final color = Color(d.color);
    final total = d.steps.where((s) => s.durationMinutes != null).fold<int>(0, (s, e) => s + e.durationMinutes!);
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(Space.screen, Space.sm, Space.screen, Space.xxxl),
      children: [
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  RoutineIconTile(icon: d.icon, color: color, size: 52),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: DaylightTextField(
                      key: const ValueKey('routine-name-field'),
                      controller: _name,
                      label: 'Name',
                      hint: 'e.g. Slow morning',
                      errorText: _errors.name,
                      maxLength: TextLimits.name,
                      textInputAction: TextInputAction.next,
                      onChanged: (v) {
                        _dirty = true;
                        if (_errors.name != null) {
                          setState(() => _errors = EditorErrors(steps: _errors.steps, schedule: _errors.schedule));
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.md),
              DaylightTextField(
                key: const ValueKey('routine-description-field'),
                controller: _description,
                label: 'Description (optional)',
                hint: 'What is this routine for?',
                maxLines: 3,
                minLines: 1,
                maxLength: TextLimits.description,
                onChanged: (_) => _dirty = true,
              ),
            ],
          ),
        ),
        const SectionHeader(title: 'Icon & colour'),
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              HabitIconPicker(selectedKey: d.icon, color: color, onChanged: (k) => _edit((x) => x.icon = k)),
              const SizedBox(height: Space.lg),
              Wrap(
                spacing: Space.xs,
                runSpacing: Space.xs,
                children: [
                  for (var i = 0; i < kHabitColors.length; i++)
                    ColorDot(
                      color: Color(kHabitColors[i]),
                      selected: kHabitColors[i] == d.color,
                      semanticLabel: kHabitColorNames[i],
                      onTap: () => _edit((x) => x.color = kHabitColors[i]),
                    ),
                  if (_extraColor case final extra?)
                    ColorDot(
                      key: const ValueKey('extra-colour'),
                      color: Color(extra),
                      selected: d.color == extra,
                      semanticLabel: 'Original colour',
                      onTap: () => _edit((x) => x.color = extra),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SectionHeader(title: 'When'),
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Time of day', style: AppText.label.copyWith(color: dl.textSecondary)),
              const SizedBox(height: Space.sm),
              SegmentedPills<RoutineTimeOfDay>(
                segments: [
                  for (final t in RoutineTimeOfDay.values) PillSegment(value: t, label: t.label),
                ],
                selected: d.timeOfDay,
                onChanged: (t) => _edit((x) => x.timeOfDay = t),
              ),
              const SizedBox(height: Space.lg),
              Text('Repeat', style: AppText.label.copyWith(color: dl.textSecondary)),
              const SizedBox(height: Space.sm),
              SegmentedPills<ScheduleType>(
                segments: const [
                  PillSegment(value: ScheduleType.daily, label: 'Every day'),
                  PillSegment(value: ScheduleType.weekdays, label: 'Specific days'),
                ],
                selected: d.scheduleType,
                onChanged: (t) => _edit((x) => x.scheduleType = t),
              ),
              AnimatedSize(
                duration: Motion.of(context).medium,
                curve: Motion.standard,
                child: d.scheduleType == ScheduleType.weekdays
                    ? Padding(
                        padding: const EdgeInsets.only(top: Space.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _WeekdayPicker(
                              selected: d.weekdays,
                              color: color,
                              onToggle: (day) => _edit((x) {
                                final next = {...x.weekdays};
                                next.contains(day) ? next.remove(day) : next.add(day);
                                x.weekdays = next;
                              }),
                            ),
                            if (d.weekdays.isEmpty || _errors.schedule != null)
                              Padding(
                                padding: const EdgeInsets.only(top: Space.sm),
                                child: Text(
                                  'Choose at least one day of the week.',
                                  style: AppText.caption.copyWith(color: dl.danger),
                                ),
                              ),
                          ],
                        ),
                      )
                    : const SizedBox(width: double.infinity),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        DaylightListGroup(
          children: [
            DaylightSwitchTile(
              key: const ValueKey('reminder-switch'),
              title: 'Reminder',
              subtitle: d.reminderMinutes == null
                  ? 'Get a gentle nudge on scheduled days'
                  : 'Daily at ${Formatting.minutesTo12h(d.reminderMinutes!)} on scheduled days',
              icon: Icons.notifications_rounded,
              value: d.reminderMinutes != null,
              onChanged: (on) => _edit((x) => x.reminderMinutes = on ? _defaultReminder(x.timeOfDay) : null),
            ),
            if (d.reminderMinutes != null)
              DaylightListTile(
                key: const ValueKey('reminder-time'),
                title: 'Reminder time',
                icon: Icons.schedule_rounded,
                value: Formatting.minutesTo12h(d.reminderMinutes!),
                onTap: _pickReminder,
              ),
          ],
        ),
        SectionHeader(
          title: 'Steps',
          subtitle: d.steps.isEmpty
              ? 'Break the routine into small, clear actions.'
              : '${Formatting.plural(d.steps.length, 'step')}${total > 0 ? ' · about ${Formatting.durationMinutes(total)}' : ''} · drag to reorder',
        ),
        if (d.steps.isEmpty)
          GlassCard(
            borderColor: _errors.steps != null ? dl.danger : null,
            child: EmptyState(
              icon: Icons.format_list_numbered_rounded,
              title: 'No steps yet',
              message: _errors.steps ?? 'Add the first step of your routine.',
              compact: true,
            ),
          )
        else
          ReorderableListView.builder(
            key: const ValueKey('steps-list'),
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: d.steps.length,
            onReorderItem: _reorder,
            proxyDecorator: (child, index, animation) => AnimatedBuilder(
              animation: animation,
              builder: (context, child) => Transform.scale(
                scale: 1 + 0.03 * Curves.easeOut.transform(animation.value),
                child: Material(type: MaterialType.transparency, child: child),
              ),
              child: child,
            ),
            itemBuilder: (context, i) => Padding(
              key: ValueKey(d.steps[i].localKey),
              padding: const EdgeInsets.only(bottom: Space.sm),
              child: _StepRow(
                index: i,
                step: d.steps[i],
                color: color,
                onTap: () => _editStep(i),
                onRemove: () => _removeStep(i),
              ),
            ),
          ),
        const SizedBox(height: Space.md),
        DaylightButton.secondary(
          key: const ValueKey('add-step'),
          label: 'Add step',
          icon: Icons.add_rounded,
          onPressed: _addStep,
        ),
      ],
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.index,
    required this.step,
    required this.color,
    required this.onTap,
    required this.onRemove,
  });

  final int index;
  final EditableStep step;
  final Color color;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final meta = [
      if (step.durationMinutes != null) Formatting.durationMinutes(step.durationMinutes!),
      if (step.description != null) step.description!,
    ].join(' · ');
    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.xs, Space.md),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.14), shape: BoxShape.circle),
            child: Text('${index + 1}', style: AppText.caption.copyWith(color: color, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(step.title, style: AppText.bodyStrong.copyWith(color: dl.textPrimary)),
                if (meta.isNotEmpty)
                  Text(meta,
                      style: AppText.caption.copyWith(color: dl.textSecondary),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          IconButton(
            key: ValueKey('remove-step-$index'),
            tooltip: 'Remove ${step.title}',
            icon: Icon(Icons.remove_circle_outline_rounded, color: dl.textTertiary),
            onPressed: onRemove,
          ),
          ReorderableDragStartListener(
            index: index,
            child: Semantics(
              label: 'Reorder ${step.title}',
              child: Padding(
                key: ValueKey('drag-step-$index'),
                padding: const EdgeInsets.all(Space.sm),
                child: Icon(Icons.drag_indicator_rounded, color: dl.textTertiary),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WeekdayPicker extends StatelessWidget {
  const _WeekdayPicker({required this.selected, required this.color, required this.onToggle});

  final Set<int> selected;
  final Color color;
  final ValueChanged<int> onToggle;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final motion = Motion.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (var day = 1; day <= 7; day++)
          Semantics(
            button: true,
            selected: selected.contains(day),
            label: kWeekdayShort[day - 1],
            excludeSemantics: true,
            child: PressableScale(
              key: ValueKey('weekday-$day'),
              haptic: PressHaptic.selection,
              onTap: () => onToggle(day),
              child: AnimatedContainer(
                duration: motion.fast,
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected.contains(day) ? color : dl.glassFillStrong,
                  border: Border.all(color: selected.contains(day) ? color : dl.glassBorder),
                ),
                child: Text(
                  kWeekdayInitial[day - 1],
                  style: AppText.label.copyWith(
                    color: selected.contains(day) ? const Color(0xFFFFFFFF) : dl.textSecondary,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
