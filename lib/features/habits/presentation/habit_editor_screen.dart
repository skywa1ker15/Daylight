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

import '../application/habit_form.dart';
import '../application/habits_controller.dart';
import 'habit_actions.dart';
import 'widgets/habit_common.dart';
import 'widgets/habit_limit_sheet.dart';

/// Create (no [habitId]) or edit a habit.
class HabitEditorScreen extends ConsumerStatefulWidget {
  const HabitEditorScreen({super.key, this.habitId});

  final String? habitId;

  @override
  ConsumerState<HabitEditorScreen> createState() => _HabitEditorScreenState();
}

class _HabitEditorScreenState extends ConsumerState<HabitEditorScreen> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _description = TextEditingController();

  HabitForm? _initial;
  HabitForm _form = const HabitForm();
  bool _submitted = false;
  bool _saving = false;
  bool _leaving = false;
  Map<String, String> _serverErrors = const {};

  bool get _isEdit => widget.habitId != null;

  @override
  void initState() {
    super.initState();
    if (!_isEdit) _initial = _form;
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  void _initFrom(Habit habit) {
    final form = HabitForm.fromHabit(habit);
    _initial = form;
    _form = form;
    _name.text = form.name;
    _description.text = form.description;
  }

  bool get _dirty => _initial != null && _form != _initial;

  /// Applies [edit] to the latest form state (never a stale copy captured
  /// by an older build, so quick successive taps all count).
  void _edit(HabitForm Function(HabitForm form) edit) {
    setState(() {
      _form = edit(_form);
      _serverErrors = const {};
    });
  }

  Map<String, String> get _errors => {...(_submitted ? _form.validate() : const {}), ..._serverErrors};

  Future<void> _pickTime() async {
    final m = _form.reminderMinutes;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
      helpText: 'Reminder time',
    );
    if (picked == null || !mounted) return;
    Haptics.selection();
    _edit((f) => f.copyWith(reminderMinutes: picked.hour * 60 + picked.minute));
  }

  Future<void> _save(Habit? existing) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _submitted = true;
      _serverErrors = const {};
    });
    final errors = _form.validate();
    if (errors.isNotEmpty) {
      Haptics.warning();
      AppSnack.error(context, errors.values.first);
      return;
    }
    setState(() => _saving = true);
    final controller = ref.read(habitsControllerProvider);
    try {
      if (existing == null) {
        await controller.create(_form);
      } else {
        await controller.update(existing, _form);
      }
      if (!mounted) return;
      Haptics.success();
      AppSnack.success(context, existing == null ? 'Habit created' : 'Changes saved');
      _leaving = true;
      _close();
    } on LimitReachedException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      await showHabitLimitSheet(context, message: e.userMessage, limit: e.limit);
    } on ValidationException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _serverErrors = {e.field: e.userMessage};
      });
      AppSnack.error(context, e.userMessage);
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      AppSnack.error(context, e.userMessage);
    }
  }

  void _close() {
    final router = GoRouter.maybeOf(context);
    if (router != null && router.canPop()) {
      router.pop();
    } else if (router != null) {
      router.go(Routes.habits);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _attemptExit() async {
    if (!_dirty || _leaving) {
      _leaving = true;
      _close();
      return;
    }
    final discard = await confirm(
      context,
      title: 'Discard changes?',
      message: _isEdit ? 'Your edits to this habit won\'t be saved.' : 'This habit hasn\'t been created yet.',
      confirmLabel: 'Discard',
      cancelLabel: 'Keep editing',
      destructive: true,
    );
    if (!discard || !mounted) return;
    _leaving = true;
    _close();
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.habitId;
    if (id == null) return _buildForm(null);

    final habitAsync = ref.watch(habitProvider(id));
    final habit = habitAsync.value;
    if (habit != null && _initial == null) _initFrom(habit);

    if (habit == null) {
      final Widget body;
      if (habitAsync.hasError) {
        body = Padding(
          padding: const EdgeInsets.all(Space.screen),
          child: HabitErrorCard(
            message: 'We couldn\'t load this habit.',
            onRetry: () => ref.invalidate(habitProvider(id)),
          ),
        );
      } else if (habitAsync.isLoading) {
        body = const Padding(padding: EdgeInsets.all(Space.screen), child: HabitListSkeleton(count: 4, height: 80));
      } else {
        body = EmptyState(
          icon: Icons.search_off_rounded,
          title: 'Habit not found',
          message: 'It may have been deleted on another device.',
          actionLabel: 'Back to habits',
          onAction: () => context.go(Routes.habits),
        );
      }
      return DaylightPage(title: 'Edit habit', body: body);
    }
    return _buildForm(habit);
  }

  Widget _buildForm(Habit? existing) {
    final errors = _errors;
    final color = Color(_form.color);
    final scheduleChanged = existing != null && existing.schedule != _form.schedule;

    return PopScope(
      canPop: !_dirty || _leaving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _attemptExit();
      },
      child: DaylightPage(
        title: existing == null ? 'New habit' : 'Edit habit',
        onBack: _attemptExit,
        backIcon: existing == null ? Icons.close_rounded : Icons.arrow_back_ios_new_rounded,
        bottom: DaylightButton(
          key: const ValueKey('habit-save'),
          label: existing == null ? 'Create habit' : 'Save changes',
          icon: existing == null ? Icons.add_rounded : Icons.check_rounded,
          loading: _saving,
          onPressed: () => _save(existing),
        ),
        body: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(Space.screen, Space.sm, Space.screen, Space.xxxl),
          children: [
            _Preview(form: _form),
            const SizedBox(height: Space.xl),
            DaylightTextField(
              key: const ValueKey('habit-name'),
              controller: _name,
              label: 'Name',
              hint: 'e.g. Read 10 pages',
              maxLength: TextLimits.name,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.next,
              errorText: errors['name'],
              onChanged: (v) => _edit((f) => f.copyWith(name: v)),
            ),
            const SizedBox(height: Space.md),
            DaylightTextField(
              key: const ValueKey('habit-description'),
              controller: _description,
              label: 'Description (optional)',
              hint: 'Why this matters to you',
              maxLength: TextLimits.description,
              minLines: 1,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              errorText: errors['description'],
              onChanged: (v) => _edit((f) => f.copyWith(description: v)),
            ),
            const SizedBox(height: Space.sm),
            const SectionHeader(title: 'Icon'),
            GlassCard(
              padding: const EdgeInsets.all(Space.md),
              child: HabitIconPicker(
                selectedKey: _form.icon,
                color: color,
                onChanged: (k) => _edit((f) => f.copyWith(icon: k)),
              ),
            ),
            const SectionHeader(title: 'Colour'),
            GlassCard(
              padding: const EdgeInsets.all(Space.md),
              child: HabitColorPicker(
                selected: _form.color,
                onChanged: (c) => _edit((f) => f.copyWith(color: c)),
              ),
            ),
            const SectionHeader(title: 'Schedule'),
            GlassCard(
              child: _ScheduleEditor(
                form: _form,
                error: errors['schedule'],
                onEdit: _edit,
              ),
            ),
            if (scheduleChanged) ...[
              const SizedBox(height: Space.sm),
              _InfoNote(
                key: const ValueKey('schedule-change-note'),
                icon: Icons.history_rounded,
                text: 'The new schedule starts today. Earlier days keep their original schedule, '
                    'so your history and streaks stay accurate.',
              ),
            ],
            const SectionHeader(title: 'Reminder'),
            _ReminderSection(
              form: _form,
              error: errors['reminder'],
              onToggle: (v) {
                Haptics.selection();
                _edit((f) => f.copyWith(reminderEnabled: v));
              },
              onPickTime: _pickTime,
            ),
            if (existing != null) ...[
              const SizedBox(height: Space.xl),
              DaylightListGroup(
                header: 'Manage',
                children: [
                  if (existing.isArchived)
                    DaylightListTile(
                      key: const ValueKey('editor-unarchive'),
                      title: 'Restore habit',
                      subtitle: 'Bring it back to your active list',
                      icon: Icons.unarchive_rounded,
                      onTap: () => unarchiveHabit(context, ref, existing),
                    )
                  else
                    DaylightListTile(
                      key: const ValueKey('editor-archive'),
                      title: 'Archive habit',
                      subtitle: 'Hide it and keep its history',
                      icon: Icons.archive_rounded,
                      onTap: () => archiveHabit(context, ref, existing),
                    ),
                  DaylightListTile(
                    key: const ValueKey('editor-delete'),
                    title: 'Delete habit',
                    subtitle: 'Removes it and all its history',
                    icon: Icons.delete_rounded,
                    destructive: true,
                    onTap: () async {
                      final deleted = await deleteHabit(context, ref, existing);
                      if (deleted && mounted) {
                        _leaving = true;
                        context.go(Routes.habits);
                      }
                    },
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Live preview of the habit being edited.
class _Preview extends StatelessWidget {
  const _Preview({required this.form});

  final HabitForm form;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final color = Color(form.color);
    final motion = Motion.of(context);
    final name = form.name.trim();
    return GlassCard(
      blur: true,
      tint: color,
      padding: const EdgeInsets.all(Space.lg),
      child: Row(
        children: [
          AnimatedContainer(
            duration: motion.medium,
            curve: Motion.standard,
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: 0.18),
              border: Border.all(color: color.withValues(alpha: 0.45)),
            ),
            child: AnimatedSwitcher(
              duration: motion.fast,
              child: Icon(iconFor(form.icon), key: ValueKey(form.icon), color: color, size: 28),
            ),
          ),
          const SizedBox(width: Space.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty ? 'Your new habit' : name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.headline.copyWith(color: name.isEmpty ? dl.textTertiary : dl.textPrimary),
                ),
                const SizedBox(height: Space.xxs),
                Text(
                  [
                    form.schedule.isValid ? form.schedule.label : 'Pick some days',
                    if (form.reminderEnabled) Formatting.minutesTo12h(form.reminderMinutes),
                  ].join(' · '),
                  style: AppText.caption.copyWith(color: dl.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ScheduleEditor extends StatelessWidget {
  const _ScheduleEditor({required this.form, required this.error, required this.onEdit});

  final HabitForm form;
  final String? error;
  final void Function(HabitForm Function(HabitForm form) edit) onEdit;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final motion = Motion.of(context);
    final color = Color(form.color);
    final Widget detail = switch (form.scheduleType) {
      ScheduleType.daily => Text(
          'Every day of the week. Missing a day resets the streak.',
          key: const ValueKey('schedule-daily'),
          style: AppText.caption.copyWith(color: dl.textSecondary),
        ),
      ScheduleType.weekdays => Column(
          key: const ValueKey('schedule-weekdays'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _WeekdayPills(
              selected: form.weekdays,
              color: color,
              onToggle: (d) {
                Haptics.selection();
                onEdit((f) => f.toggleWeekday(d));
              },
            ),
            const SizedBox(height: Space.sm),
            Text(
              'Other days are rest days and never break your streak.',
              style: AppText.caption.copyWith(color: dl.textSecondary),
            ),
          ],
        ),
      ScheduleType.weekly => Column(
          key: const ValueKey('schedule-weekly'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                DaylightIconButton(
                  key: const ValueKey('weekly-minus'),
                  icon: Icons.remove_rounded,
                  tooltip: 'Fewer times per week',
                  onPressed: form.weeklyTarget <= HabitForm.minWeeklyTarget
                      ? null
                      : () {
                          Haptics.selection();
                          onEdit((f) => f.stepWeeklyTarget(-1));
                        },
                ),
                Expanded(
                  child: Column(
                    children: [
                      AnimatedCount(
                        value: form.weeklyTarget,
                        style: AppText.numeric.copyWith(fontSize: 34, color: dl.textPrimary),
                      ),
                      Text(
                        form.weeklyTarget == 1 ? 'time per week' : 'times per week',
                        style: AppText.caption.copyWith(color: dl.textSecondary),
                      ),
                    ],
                  ),
                ),
                DaylightIconButton(
                  key: const ValueKey('weekly-plus'),
                  icon: Icons.add_rounded,
                  tooltip: 'More times per week',
                  onPressed: form.weeklyTarget >= HabitForm.maxWeeklyTarget
                      ? null
                      : () {
                          Haptics.selection();
                          onEdit((f) => f.stepWeeklyTarget(1));
                        },
                ),
              ],
            ),
            const SizedBox(height: Space.sm),
            Text(
              'Any days count. Your streak grows each week you reach the goal.',
              style: AppText.caption.copyWith(color: dl.textSecondary),
            ),
          ],
        ),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedPills<ScheduleType>(
          segments: const [
            PillSegment(value: ScheduleType.daily, label: 'Daily'),
            PillSegment(value: ScheduleType.weekdays, label: 'Specific days'),
            PillSegment(value: ScheduleType.weekly, label: 'Weekly goal'),
          ],
          selected: form.scheduleType,
          onChanged: (t) {
            Haptics.selection();
            onEdit((f) => f.copyWith(scheduleType: t));
          },
        ),
        const SizedBox(height: Space.lg),
        AnimatedSize(
          duration: motion.medium,
          curve: Motion.standard,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(duration: motion.fast, child: detail),
        ),
        if (error != null) ...[
          const SizedBox(height: Space.sm),
          Text(error!, key: const ValueKey('schedule-error'), style: AppText.caption.copyWith(color: dl.danger)),
        ],
      ],
    );
  }
}

/// Seven round toggles, Monday first.
class _WeekdayPills extends StatelessWidget {
  const _WeekdayPills({required this.selected, required this.color, required this.onToggle});

  static const List<String> _letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
  static const List<String> _names = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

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
        for (var d = 1; d <= 7; d++)
          Semantics(
            key: ValueKey('weekday-$d'),
            button: true,
            selected: selected.contains(d),
            label: _names[d - 1],
            excludeSemantics: true,
            child: PressableScale(
              onTap: () => onToggle(d),
              haptic: PressHaptic.none,
              child: AnimatedContainer(
                duration: motion.fast,
                curve: Motion.standard,
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected.contains(d) ? color : dl.glassFillStrong,
                  border: Border.all(color: selected.contains(d) ? color : dl.glassBorder),
                ),
                child: Text(
                  _letters[d - 1],
                  style: AppText.label.copyWith(
                    color: selected.contains(d) ? const Color(0xFFFFFFFF) : dl.textSecondary,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ReminderSection extends ConsumerWidget {
  const _ReminderSection({
    required this.form,
    required this.error,
    required this.onToggle,
    required this.onPickTime,
  });

  final HabitForm form;
  final String? error;
  final ValueChanged<bool> onToggle;
  final VoidCallback onPickTime;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dl = context.dl;
    final available = ref.watch(habitRemindersAvailableProvider).value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DaylightListGroup(
          children: [
            DaylightSwitchTile(
              key: const ValueKey('reminder-switch'),
              title: 'Remind me',
              subtitle: 'A gentle nudge on scheduled days',
              icon: Icons.notifications_rounded,
              value: form.reminderEnabled,
              onChanged: onToggle,
            ),
            if (form.reminderEnabled)
              DaylightListTile(
                key: const ValueKey('reminder-time'),
                title: 'Time',
                icon: Icons.schedule_rounded,
                value: Formatting.minutesTo12h(form.reminderMinutes),
                onTap: onPickTime,
              ),
          ],
        ),
        if (error != null) ...[
          const SizedBox(height: Space.sm),
          Text(error!, style: AppText.caption.copyWith(color: dl.danger)),
        ],
        if (form.reminderEnabled && available == false) ...[
          const SizedBox(height: Space.sm),
          _InfoNote(
            key: const ValueKey('reminder-notifications-off'),
            icon: Icons.notifications_off_rounded,
            text: 'Notifications are turned off, so this reminder won\'t arrive yet.',
            actionLabel: 'Notification settings',
            onAction: () => context.push(Routes.notificationSettings),
          ),
        ],
      ],
    );
  }
}

class _InfoNote extends StatelessWidget {
  const _InfoNote({super.key, required this.icon, required this.text, this.actionLabel, this.onAction});

  final IconData icon;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return GlassCard(
      padding: const EdgeInsets.all(Space.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 18, color: dl.accent),
              const SizedBox(width: Space.sm),
              Expanded(child: Text(text, style: AppText.caption.copyWith(color: dl.textSecondary))),
            ],
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: Space.sm),
            Align(
              alignment: Alignment.centerLeft,
              child: DaylightButton.ghost(
                label: actionLabel!,
                icon: Icons.arrow_forward_rounded,
                size: DaylightButtonSize.compact,
                onPressed: onAction,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
