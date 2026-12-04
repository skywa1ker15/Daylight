import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/shared/providers.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/habit_calendar.dart';

/// Month heatmap of a habit's history with month navigation and a legend.
class HabitCalendarView extends StatefulWidget {
  const HabitCalendarView({super.key, required this.stats, required this.today, required this.onDayTap});

  final HabitStats stats;
  final LocalDate today;
  final ValueChanged<LocalDate> onDayTap;

  @override
  State<HabitCalendarView> createState() => _HabitCalendarViewState();
}

class _HabitCalendarViewState extends State<HabitCalendarView> {
  late LocalDate _month = widget.today.startOfMonth();
  int _direction = 0;

  LocalDate get _firstMonth => LocalDate.min(widget.stats.createdOn, widget.today).startOfMonth();

  bool get _canGoBack => _month > _firstMonth;
  bool get _canGoForward => _month < widget.today.startOfMonth();

  void _shift(int delta) {
    Haptics.selection();
    setState(() {
      _direction = delta;
      _month = HabitCalendar.shiftMonth(_month, delta);
    });
  }

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final motion = Motion.of(context);
    final cells = HabitCalendar.monthGrid(_month);
    final color = Color(widget.stats.habit.color);

    return GlassCard(
      key: const ValueKey('habit-calendar'),
      padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              DaylightIconButton(
                key: const ValueKey('calendar-prev'),
                icon: Icons.chevron_left_rounded,
                tooltip: 'Previous month',
                size: 36,
                onPressed: _canGoBack ? () => _shift(-1) : null,
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: motion.fast,
                  child: Text(
                    HabitText.monthTitle(_month),
                    key: ValueKey('calendar-title-${_month.toIsoString()}'),
                    textAlign: TextAlign.center,
                    style: AppText.headline.copyWith(color: dl.textPrimary),
                  ),
                ),
              ),
              DaylightIconButton(
                key: const ValueKey('calendar-next'),
                icon: Icons.chevron_right_rounded,
                tooltip: 'Next month',
                size: 36,
                onPressed: _canGoForward ? () => _shift(1) : null,
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          Row(
            children: [
              for (final l in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
                Expanded(
                  child: ExcludeSemantics(
                    child: Text(
                      l,
                      textAlign: TextAlign.center,
                      style: AppText.overline.copyWith(color: dl.textTertiary),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: Space.sm),
          AnimatedSwitcher(
            duration: motion.medium,
            switchInCurve: Motion.standard,
            transitionBuilder: (child, animation) {
              final dx = 0.06 * _direction;
              return FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(begin: Offset(dx, 0), end: Offset.zero).animate(animation),
                  child: child,
                ),
              );
            },
            child: Column(
              key: ValueKey(_month),
              children: [
                for (var row = 0; row < cells.length ~/ 7; row++)
                  Row(
                    children: [
                      for (var col = 0; col < 7; col++)
                        Expanded(
                          child: AspectRatio(
                            aspectRatio: 1,
                            child: cells[row * 7 + col] == null
                                ? const SizedBox.shrink()
                                : HabitCalendarDay(
                                    key: ValueKey('cal-${cells[row * 7 + col]!.toIsoString()}'),
                                    date: cells[row * 7 + col]!,
                                    state: HabitCalendar.stateOf(widget.stats, cells[row * 7 + col]!, widget.today),
                                    isToday: cells[row * 7 + col] == widget.today,
                                    color: color,
                                    onTap: () => widget.onDayTap(cells[row * 7 + col]!),
                                  ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: Space.md),
          Wrap(
            spacing: Space.md,
            runSpacing: Space.sm,
            children: [
              for (final s in HabitCalendar.legendFor(widget.stats))
                _LegendItem(state: s, color: color),
            ],
          ),
          const SizedBox(height: Space.md),
          Text(
            widget.stats.habit.isArchived
                ? 'This habit is archived, so its history is read-only.'
                : 'Tap a day from the last $kHabitEditableDays days to fix a missed check-in. '
                    'Older days are locked so your history stays honest.',
            style: AppText.caption.copyWith(color: dl.textTertiary),
          ),
        ],
      ),
    );
  }
}

/// One day cell of the calendar.
class HabitCalendarDay extends StatelessWidget {
  const HabitCalendarDay({
    super.key,
    required this.date,
    required this.state,
    required this.isToday,
    required this.color,
    required this.onTap,
  });

  final LocalDate date;
  final HabitDayState state;
  final bool isToday;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final motion = Motion.of(context);
    final style = _CellStyle.of(state, color, dl);
    final label = '${date.day} ${HabitText.months[date.month - 1]}, '
        '${isToday ? 'today, ' : ''}${HabitCalendar.legendLabel(state).toLowerCase()}';
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: AnimatedContainer(
            duration: motion.medium,
            curve: Motion.standard,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: style.fill,
              border: isToday
                  ? Border.all(color: dl.accent, width: 2)
                  : (style.border == null ? null : Border.all(color: style.border!, width: 1.2)),
            ),
            child: Text(
              '${date.day}',
              style: AppText.label.copyWith(
                color: style.text,
                fontWeight: state == HabitDayState.completed || isToday ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CellStyle {
  const _CellStyle({this.fill, this.border, required this.text});

  final Color? fill;
  final Color? border;
  final Color text;

  static _CellStyle of(HabitDayState state, Color color, DaylightTheme dl) => switch (state) {
        HabitDayState.completed => _CellStyle(fill: color, text: const Color(0xFFFFFFFF)),
        HabitDayState.missed => _CellStyle(
            fill: dl.danger.withValues(alpha: 0.10),
            border: dl.danger.withValues(alpha: 0.45),
            text: dl.textSecondary,
          ),
        HabitDayState.rest => _CellStyle(text: dl.textTertiary),
        HabitDayState.open => _CellStyle(fill: dl.glassFillStrong, border: dl.glassBorder, text: dl.textSecondary),
        HabitDayState.today => _CellStyle(fill: color.withValues(alpha: 0.12), text: dl.textPrimary),
        HabitDayState.future => _CellStyle(border: dl.divider, text: dl.textTertiary),
        HabitDayState.inactive => _CellStyle(text: dl.textTertiary.withValues(alpha: 0.45)),
      };
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.state, required this.color});

  final HabitDayState state;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final style = _CellStyle.of(state, color, dl);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: style.fill,
            border: Border.all(color: style.border ?? (style.fill ?? dl.textTertiary.withValues(alpha: 0.5))),
          ),
        ),
        const SizedBox(width: Space.xs + 2),
        Text(HabitCalendar.legendLabel(state), style: AppText.caption.copyWith(color: dl.textSecondary)),
      ],
    );
  }
}
