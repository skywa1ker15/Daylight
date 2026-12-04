import 'package:daylight/core/domain/limit_policy.dart';
import 'package:daylight/core/errors/app_exception.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('free users can have up to 5 active habits', () {
    expect(LimitPolicy.canAddActiveHabit(activeCount: 4, isPremium: false).allowed, isTrue);
    final blocked = LimitPolicy.canAddActiveHabit(activeCount: 5, isPremium: false);
    expect(blocked.allowed, isFalse);
    expect(blocked.limit, 5);
    expect(blocked.message, contains('Daylight Plus'));
    expect(blocked.throwIfBlocked, throwsA(isA<LimitReachedException>()));
  });

  test('premium is unlimited', () {
    expect(LimitPolicy.canAddActiveHabit(activeCount: 500, isPremium: true).allowed, isTrue);
    expect(LimitPolicy.canAddCustomRoutine(customCount: 500, isPremium: true).allowed, isTrue);
    expect(LimitPolicy.canUseAccent(key: 'violet', isPremium: true).allowed, isTrue);
  });

  test('free users can have up to 2 custom routines', () {
    expect(LimitPolicy.canAddCustomRoutine(customCount: 1, isPremium: false).allowed, isTrue);
    final d = LimitPolicy.canAddCustomRoutine(customCount: 2, isPremium: false);
    expect(d.blocked, isTrue);
    expect(d.kind, LimitKind.customRoutines);
    expect(d.message, isNotEmpty);
  });

  test('over-limit counts (after expiry) still block only new creation', () {
    final d = LimitPolicy.canAddActiveHabit(activeCount: 9, isPremium: false);
    expect(d.blocked, isTrue);
    expect(d.current, 9);
  });

  test('accent colours', () {
    expect(LimitPolicy.canUseAccent(key: 'amber', isPremium: false).allowed, isTrue);
    expect(LimitPolicy.canUseAccent(key: 'ocean', isPremium: false).allowed, isFalse);
  });

  test('allowed decision does not throw', () {
    LimitPolicy.canAddActiveHabit(activeCount: 0, isPremium: false).throwIfBlocked();
  });
}
