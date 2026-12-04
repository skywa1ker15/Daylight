import '../../core/domain/dates.dart';
import 'copy_sentinel.dart';

/// Answers to the Daily Reset questions. A null/empty answer means skipped.
class ReflectionAnswers {
  const ReflectionAnswers({this.wentWell, this.improve, this.priorityTomorrow});

  static const ReflectionAnswers empty = ReflectionAnswers();

  factory ReflectionAnswers.fromJson(Map<String, String> json) => ReflectionAnswers(
        wentWell: _nonEmpty(json['wentWell']),
        improve: _nonEmpty(json['improve']),
        priorityTomorrow: _nonEmpty(json['priorityTomorrow']),
      );

  /// "What went well today?"
  final String? wentWell;

  /// "What could I improve?"
  final String? improve;

  /// "What is my main priority tomorrow?"
  final String? priorityTomorrow;

  bool get isEmpty => wentWell == null && improve == null && priorityTomorrow == null;
  int get answeredCount => [wentWell, improve, priorityTomorrow].where((a) => a != null).length;

  /// Skipped questions are omitted.
  Map<String, String> toJson() => {
        'wentWell': ?wentWell,
        'improve': ?improve,
        'priorityTomorrow': ?priorityTomorrow,
      };

  ReflectionAnswers copyWith({
    Object? wentWell = unset,
    Object? improve = unset,
    Object? priorityTomorrow = unset,
  }) =>
      ReflectionAnswers(
        wentWell: pick(wentWell, this.wentWell),
        improve: pick(improve, this.improve),
        priorityTomorrow: pick(priorityTomorrow, this.priorityTomorrow),
      );

  static String? _nonEmpty(String? v) => (v == null || v.trim().isEmpty) ? null : v;

  @override
  bool operator ==(Object other) =>
      other is ReflectionAnswers &&
      other.wentWell == wentWell &&
      other.improve == improve &&
      other.priorityTomorrow == priorityTomorrow;

  @override
  int get hashCode => Object.hash(wentWell, improve, priorityTomorrow);
}

/// A reviewed day: reflection answers plus a snapshot of the day's numbers.
class DailyReset {
  const DailyReset({
    required this.id,
    required this.userId,
    required this.localDate,
    required this.answers,
    required this.habitsCompleted,
    required this.habitsScheduled,
    required this.routinesCompleted,
    required this.routinesScheduled,
    required this.tasksCompleted,
    required this.tasksTotal,
    required this.completionPercent,
    required this.completedAt,
  });

  /// Draft for [date]; `id`/`userId` are assigned by the repository on save.
  factory DailyReset.draft({
    required LocalDate date,
    required ReflectionAnswers answers,
    required int habitsCompleted,
    required int habitsScheduled,
    required int routinesCompleted,
    required int routinesScheduled,
    required int tasksCompleted,
    required int tasksTotal,
    required int completionPercent,
    DateTime? completedAt,
  }) =>
      DailyReset(
        id: '',
        userId: '',
        localDate: date,
        answers: answers,
        habitsCompleted: habitsCompleted,
        habitsScheduled: habitsScheduled,
        routinesCompleted: routinesCompleted,
        routinesScheduled: routinesScheduled,
        tasksCompleted: tasksCompleted,
        tasksTotal: tasksTotal,
        completionPercent: completionPercent,
        completedAt: completedAt ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );

  final String id;
  final String userId;
  final LocalDate localDate;
  final ReflectionAnswers answers;
  final int habitsCompleted;
  final int habitsScheduled;
  final int routinesCompleted;
  final int routinesScheduled;
  final int tasksCompleted;
  final int tasksTotal;

  /// 0..100 snapshot of the day's completion when reviewed.
  final int completionPercent;
  final DateTime completedAt;

  int get tasksMissed => (tasksTotal - tasksCompleted).clamp(0, tasksTotal);

  DailyReset copyWith({
    ReflectionAnswers? answers,
    int? habitsCompleted,
    int? habitsScheduled,
    int? routinesCompleted,
    int? routinesScheduled,
    int? tasksCompleted,
    int? tasksTotal,
    int? completionPercent,
    DateTime? completedAt,
  }) =>
      DailyReset(
        id: id,
        userId: userId,
        localDate: localDate,
        answers: answers ?? this.answers,
        habitsCompleted: habitsCompleted ?? this.habitsCompleted,
        habitsScheduled: habitsScheduled ?? this.habitsScheduled,
        routinesCompleted: routinesCompleted ?? this.routinesCompleted,
        routinesScheduled: routinesScheduled ?? this.routinesScheduled,
        tasksCompleted: tasksCompleted ?? this.tasksCompleted,
        tasksTotal: tasksTotal ?? this.tasksTotal,
        completionPercent: completionPercent ?? this.completionPercent,
        completedAt: completedAt ?? this.completedAt,
      );

  @override
  String toString() => 'DailyReset($localDate, $completionPercent%)';
}
