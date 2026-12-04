import 'package:daylight/core/domain/dates.dart';
import 'package:daylight/core/domain/schedule.dart';
import 'package:daylight/core/services/notification_service.dart';
import 'package:daylight/shared/models/habit.dart';
import 'package:daylight/shared/models/routine.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart' show DateTimeComponents;
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'fakes.dart';

Habit _habit(String id, {int? reminder, HabitSchedule? schedule, DateTime? archivedAt}) => Habit(
      id: id,
      userId: 'local',
      name: 'Habit $id',
      icon: 'water',
      color: 0xFFFFA000,
      schedule: schedule ?? HabitSchedule.daily(),
      reminderMinutes: reminder,
      sortOrder: 0,
      createdAt: DateTime.utc(2026),
      archivedAt: archivedAt,
      updatedAt: DateTime.utc(2026),
    );

Routine _routine(String id, {int? reminder, HabitSchedule? schedule}) => Routine(
      id: id,
      userId: 'local',
      name: 'Routine $id',
      icon: 'sun',
      color: 0xFFFFA000,
      timeOfDay: RoutineTimeOfDay.morning,
      schedule: schedule ?? HabitSchedule.daily(),
      reminderMinutes: reminder,
      sortOrder: 0,
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );

ReminderInputs _inputs({
  bool enabled = true,
  bool morning = true,
  bool evening = true,
  bool habits = true,
  bool routines = true,
  bool streakGuard = false,
  bool premium = false,
  List<Habit> habitList = const [],
  List<Routine> routineList = const [],
  int open = 0,
  int nowMinutes = 600,
}) =>
    ReminderInputs(
      notificationsEnabled: enabled,
      morningEnabled: morning,
      eveningEnabled: evening,
      habitRemindersEnabled: habits,
      routineRemindersEnabled: routines,
      streakGuardEnabled: streakGuard,
      isPremium: premium,
      morningMinutes: 420,
      eveningMinutes: 1260,
      habits: habitList,
      routines: routineList,
      today: LocalDate(2026, 3, 10),
      nowMinutes: nowMinutes,
      openHabitsToday: open,
    );

void main() {
  setUpAll(tz_data.initializeTimeZones);

  group('NotificationIds', () {
    test('deterministic FNV-1a values, stable across runs', () {
      // Golden values: changing them would orphan already-scheduled alarms.
      expect(NotificationIds.forKey('daily:morning'), NotificationIds.forKey('daily:morning'));
      expect(NotificationIds.forKey('a'), 0xe40c292c & 0x7FFFFFFF);
      expect(NotificationIds.forKey('habit:123', weekday: 1), isNot(NotificationIds.forKey('habit:123')));
    });

    test('ids are positive 31-bit ints and distinct for weekday variants', () {
      final ids = NotificationIds.allForKey('routine:abc');
      expect(ids, hasLength(8));
      for (final id in ids) {
        expect(id, inInclusiveRange(0, 0x7FFFFFFF));
      }
    });

    test('no collisions across a realistic key set', () {
      final keys = [
        for (var i = 0; i < 500; i++) 'habit:00000000-0000-4000-8000-${i.toString().padLeft(12, '0')}',
        for (var i = 0; i < 200; i++) 'routine:r$i',
      ];
      final ids = {for (final k in keys) ...NotificationIds.allForKey(k)};
      expect(ids.length, keys.length * 8);
    });
  });

  group('ReminderPlanBuilder', () {
    test('notifications disabled → disabled empty plan', () {
      final plan = ReminderPlanBuilder.build(_inputs(enabled: false, habitList: [_habit('h', reminder: 480)]));
      expect(plan.enabled, isFalse);
      expect(plan.reminders, isEmpty);
    });

    test('morning + evening + habit/routine reminders with weekdays', () {
      final plan = ReminderPlanBuilder.build(_inputs(
        habitList: [
          _habit('h1', reminder: 480),
          _habit('h2'), // no reminder time
          _habit('h3', reminder: 1200, schedule: HabitSchedule.weekdays({1, 3, 5})),
        ],
        routineList: [_routine('r1', reminder: 390)],
      ));
      final keys = plan.reminders.map((r) => r.stableKey).toList();
      expect(keys, ['daily:morning', 'daily:evening', 'habit:h1', 'habit:h3', 'routine:r1']);
      final h3 = plan.reminders.firstWhere((r) => r.stableKey == 'habit:h3');
      expect(h3.weekdays, {1, 3, 5});
      expect(h3.expand(), hasLength(3));
      expect(plan.reminders.first.channel, ReminderChannel.daily);
      expect(plan.reminders.firstWhere((r) => r.stableKey == 'habit:h1').channel, ReminderChannel.reminders);
      expect(plan.reminders[1].payload, '/daily-reset');
    });

    test('individual toggles and archived habits are respected', () {
      final plan = ReminderPlanBuilder.build(_inputs(
        morning: false,
        routines: false,
        habitList: [_habit('h1', reminder: 480, archivedAt: DateTime.utc(2026, 2))],
        routineList: [_routine('r1', reminder: 390)],
      ));
      expect(plan.reminders.map((r) => r.stableKey), ['daily:evening']);
    });

    test('streak guard: premium only, only with open habits and before its time', () {
      expect(
          ReminderPlanBuilder.build(_inputs(streakGuard: true, premium: false, open: 2))
              .reminders
              .any((r) => r.stableKey == ReminderPlanBuilder.streakGuardKey),
          isFalse);
      expect(
          ReminderPlanBuilder.build(_inputs(streakGuard: true, premium: true, open: 0))
              .reminders
              .any((r) => r.stableKey == ReminderPlanBuilder.streakGuardKey),
          isFalse);
      expect(
          ReminderPlanBuilder.build(_inputs(streakGuard: true, premium: true, open: 2, nowMinutes: 1300))
              .reminders
              .any((r) => r.stableKey == ReminderPlanBuilder.streakGuardKey),
          isFalse);
      final guard = ReminderPlanBuilder.build(_inputs(streakGuard: true, premium: true, open: 2))
          .reminders
          .firstWhere((r) => r.stableKey == ReminderPlanBuilder.streakGuardKey);
      expect(guard.isOneShot, isTrue);
      expect(guard.body, '2 habits are still open today.');
    });
  });

  group('nextInstanceOf', () {
    test('later today, else tomorrow', () {
      final loc = tz.getLocation('Africa/Johannesburg');
      final now = tz.TZDateTime(loc, 2026, 3, 10, 9, 0);
      expect(nextInstanceOf(now, 600), tz.TZDateTime(loc, 2026, 3, 10, 10, 0));
      expect(nextInstanceOf(now, 540), tz.TZDateTime(loc, 2026, 3, 11, 9, 0));
      expect(nextInstanceOf(now, 480), tz.TZDateTime(loc, 2026, 3, 11, 8, 0));
    });

    test('specific weekday (2026-03-10 is a Tuesday)', () {
      final loc = tz.getLocation('Africa/Johannesburg');
      final now = tz.TZDateTime(loc, 2026, 3, 10, 9, 0);
      expect(nextInstanceOf(now, 480, weekday: DateTime.monday), tz.TZDateTime(loc, 2026, 3, 16, 8, 0));
      expect(nextInstanceOf(now, 600, weekday: DateTime.tuesday), tz.TZDateTime(loc, 2026, 3, 10, 10, 0));
      expect(nextInstanceOf(now, 480, weekday: DateTime.tuesday), tz.TZDateTime(loc, 2026, 3, 17, 8, 0));
    });

    test('keeps wall-clock time across a DST change', () {
      final loc = tz.getLocation('Europe/London'); // clocks go forward 2026-03-29
      final now = tz.TZDateTime(loc, 2026, 3, 28, 22, 0);
      final next = nextInstanceOf(now, 7 * 60 + 30);
      expect(next.day, 29);
      expect(next.hour, 7);
      expect(next.minute, 30);
      expect(next.timeZoneOffset, const Duration(hours: 1));
    });
  });

  group('LocalNotificationService', () {
    late FakeLocalNotificationsClient client;
    late LocalNotificationService service;
    late tz.Location loc;

    setUp(() {
      loc = tz.getLocation('Africa/Johannesburg');
      client = FakeLocalNotificationsClient();
      service = LocalNotificationService(
        client: client,
        timeZoneResolver: () async => 'Africa/Johannesburg',
        now: () => tz.TZDateTime(loc, 2026, 3, 10, 9, 0),
      );
    });

    test('initialize sets up channels once', () async {
      await service.initialize();
      await service.initialize();
      expect(client.initializeCalls, 1);
      expect(client.channels, ReminderChannel.values);
    });

    test('plan scheduling uses deterministic ids and the right match components', () async {
      final plan = ReminderPlanBuilder.build(_inputs(
        habitList: [_habit('h3', reminder: 1200, schedule: HabitSchedule.weekdays({1, 3}))],
      ));
      await service.rescheduleFromPlan(plan);
      expect(client.pending.keys.toSet(), plan.ids);
      final morning = client.pending[NotificationIds.forKey('daily:morning')]!;
      expect(morning.match, DateTimeComponents.time);
      expect(morning.when, tz.TZDateTime(loc, 2026, 3, 11, 7, 0));
      final monday = client.pending[NotificationIds.forKey('habit:h3', weekday: 1)]!;
      expect(monday.match, DateTimeComponents.dayOfWeekAndTime);
      expect(monday.when.weekday, DateTime.monday);
      expect(monday.when.hour, 20);
      expect(monday.payload, '/habits/h3');
    });

    test('reschedule cancels reminders that are no longer in the plan', () async {
      await service.rescheduleFromPlan(ReminderPlanBuilder.build(_inputs(
        habitList: [_habit('h1', reminder: 480), _habit('h2', reminder: 500)],
      )));
      final h2 = NotificationIds.forKey('habit:h2');
      expect(client.pending.containsKey(h2), isTrue);

      await service.rescheduleFromPlan(ReminderPlanBuilder.build(_inputs(habitList: [_habit('h1', reminder: 480)])));
      expect(client.pending.containsKey(h2), isFalse);
      expect(client.cancelled, contains(h2));
      expect(client.pending.containsKey(NotificationIds.forKey('habit:h1')), isTrue);
    });

    test('changing a habit from daily to weekdays removes the daily alarm', () async {
      await service.rescheduleFromPlan(ReminderPlanBuilder.build(_inputs(habitList: [_habit('h1', reminder: 480)])));
      await service.rescheduleFromPlan(ReminderPlanBuilder.build(
          _inputs(habitList: [_habit('h1', reminder: 480, schedule: HabitSchedule.weekdays({2}))])));
      expect(client.pending.containsKey(NotificationIds.forKey('habit:h1')), isFalse);
      expect(client.pending.containsKey(NotificationIds.forKey('habit:h1', weekday: 2)), isTrue);
    });

    test('disabled plan cancels everything and schedules nothing', () async {
      await service.rescheduleFromPlan(ReminderPlanBuilder.build(_inputs(habitList: [_habit('h1', reminder: 480)])));
      expect(client.pending, isNotEmpty);
      await service.rescheduleFromPlan(ReminderPlanBuilder.build(_inputs(enabled: false)));
      expect(client.pending, isEmpty);
      expect(client.cancelAllCalls, 1);
    });

    test('one-shot reminders in the past are not scheduled', () async {
      final plan = ReminderPlan(enabled: true, reminders: [
        ReminderSpec(stableKey: 'x', title: 't', body: 'b', minutes: 8 * 60, onDate: LocalDate(2026, 3, 10)),
        ReminderSpec(stableKey: 'y', title: 't', body: 'b', minutes: 20 * 60, onDate: LocalDate(2026, 3, 10)),
      ]);
      await service.rescheduleFromPlan(plan);
      expect(client.pending.containsKey(NotificationIds.forKey('x')), isFalse);
      final y = client.pending[NotificationIds.forKey('y')]!;
      expect(y.match, isNull);
      expect(y.when, tz.TZDateTime(loc, 2026, 3, 10, 20, 0));
    });

    test('scheduleDaily + cancel(key) remove every variant', () async {
      await service.scheduleDaily('custom', 'Title', 'Body', 600, weekdays: {1, 2});
      expect(client.pending.length, 2);
      await service.scheduleDaily('custom', 'Title', 'Body', 600);
      expect(client.pending.keys, [NotificationIds.forKey('custom')]);
      await service.cancel('custom');
      expect(client.pending, isEmpty);
    });

    test('rescheduleAll uses the plan source', () async {
      service.planSource = () async => ReminderPlanBuilder.build(_inputs(morning: false, evening: false));
      await service.rescheduleAll();
      expect(client.pending, isEmpty);
      service.planSource = () async => ReminderPlanBuilder.build(_inputs());
      await service.rescheduleAll();
      expect(client.pending, hasLength(2));
    });

    test('permission status maps the platform answer', () async {
      client.permission = false;
      expect(await service.permissionStatus(), NotificationPermission.denied);
      client.permission = null;
      expect(await service.permissionStatus(), NotificationPermission.unknown);
      client.permission = true;
      expect(await service.requestPermission(), isTrue);
    });

    test('taps with a route payload are forwarded', () async {
      await service.initialize();
      final taps = <String>[];
      final sub = service.taps.listen(taps.add);
      client.onTap!('/daily-reset');
      client.onTap!('not-a-route');
      client.onTap!(null);
      await Future<void>.delayed(Duration.zero);
      expect(taps, ['/daily-reset']);
      await sub.cancel();
    });
  });
}
