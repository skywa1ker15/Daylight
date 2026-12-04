import '../../core/domain/dates.dart';
import 'copy_sentinel.dart';

class DayTask {
  const DayTask({
    required this.id,
    required this.userId,
    required this.title,
    required this.localDate,
    required this.createdAt,
    this.completedAt,
    this.sortOrder = 0,
  });

  final String id;
  final String userId;
  final String title;
  final LocalDate localDate;
  final DateTime? completedAt;
  final int sortOrder;
  final DateTime createdAt;

  bool get isDone => completedAt != null;

  DayTask copyWith({String? title, LocalDate? localDate, Object? completedAt = unset, int? sortOrder}) => DayTask(
        id: id,
        userId: userId,
        title: title ?? this.title,
        localDate: localDate ?? this.localDate,
        completedAt: pick(completedAt, this.completedAt),
        sortOrder: sortOrder ?? this.sortOrder,
        createdAt: createdAt,
      );

  @override
  bool operator ==(Object other) =>
      other is DayTask &&
      other.id == id &&
      other.title == title &&
      other.localDate == localDate &&
      other.completedAt == completedAt &&
      other.sortOrder == sortOrder;

  @override
  int get hashCode => Object.hash(id, title, localDate, completedAt, sortOrder);

  @override
  String toString() => 'DayTask($title, done: $isDone)';
}
