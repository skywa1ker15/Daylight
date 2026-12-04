import '../errors/app_exception.dart';

/// Outcome of a free-plan limit check.
class LimitDecision {
  const LimitDecision._({
    required this.allowed,
    required this.kind,
    required this.limit,
    required this.current,
    this.message,
  });

  const LimitDecision.allowed(LimitKind kind, {int current = 0})
      : this._(allowed: true, kind: kind, limit: -1, current: current);

  final bool allowed;
  final LimitKind kind;

  /// The free limit (-1 when unlimited / not applicable).
  final int limit;
  final int current;

  /// User-facing explanation with an upgrade hint. Null when allowed.
  final String? message;

  bool get blocked => !allowed;

  /// Throws [LimitReachedException] when blocked.
  void throwIfBlocked() {
    if (allowed) return;
    throw LimitReachedException(kind: kind, limit: limit, current: current, userMessage: message!);
  }

  @override
  String toString() => 'LimitDecision(${allowed ? 'allowed' : 'blocked'} ${kind.name} $current/$limit)';
}

/// Free vs. Daylight Plus limits (ARCHITECTURE §12). Enforced by repositories,
/// never only in the UI. Limits only block *new* creation: existing items over
/// the limit (e.g. after a subscription lapses) stay visible and editable.
abstract final class LimitPolicy {
  static const int freeActiveHabits = 5;
  static const int freeCustomRoutines = 2;
  static const String freeAccentKey = 'amber';

  /// Whether one more active habit may be created (or unarchived).
  static LimitDecision canAddActiveHabit({required int activeCount, required bool isPremium}) {
    if (isPremium || activeCount < freeActiveHabits) {
      return LimitDecision.allowed(LimitKind.activeHabits, current: activeCount);
    }
    return LimitDecision._(
      allowed: false,
      kind: LimitKind.activeHabits,
      limit: freeActiveHabits,
      current: activeCount,
      message: 'The free plan includes up to $freeActiveHabits active habits. '
          'Archive a habit or upgrade to Daylight Plus for unlimited habits.',
    );
  }

  /// Whether one more custom (non-template) routine may be created.
  static LimitDecision canAddCustomRoutine({required int customCount, required bool isPremium}) {
    if (isPremium || customCount < freeCustomRoutines) {
      return LimitDecision.allowed(LimitKind.customRoutines, current: customCount);
    }
    return LimitDecision._(
      allowed: false,
      kind: LimitKind.customRoutines,
      limit: freeCustomRoutines,
      current: customCount,
      message: 'The free plan includes up to $freeCustomRoutines custom routines. '
          'Templates are always free — or upgrade to Daylight Plus for unlimited routines.',
    );
  }

  /// Whether the accent colour [key] may be selected.
  static LimitDecision canUseAccent({required String key, required bool isPremium}) {
    if (isPremium || key == freeAccentKey) {
      return const LimitDecision.allowed(LimitKind.accentColor);
    }
    return const LimitDecision._(
      allowed: false,
      kind: LimitKind.accentColor,
      limit: 1,
      current: 1,
      message: 'Extra accent colours are part of Daylight Plus.',
    );
  }
}
