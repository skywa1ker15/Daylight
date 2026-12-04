import 'package:daylight/core/domain/routine_templates.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  List<String> titles(String key) => routineTemplateByKey(key)!.steps.map((s) => s.title).toList();

  test('four templates with the exact spec steps', () {
    expect(kRoutineTemplates.map((t) => t.key), ['morning', 'evening', 'study', 'workout']);
    expect(titles('morning'), ['Wake up', 'Drink water', 'Stretch', 'Make the bed', 'Read', 'Plan the day']);
    expect(titles('evening'), ['Prepare for tomorrow', 'Tidy the room', 'Journal', 'Read', 'Prepare for sleep']);
    expect(titles('study'), ['Set a goal', 'Prepare workspace', 'Focus session', 'Short break', 'Review progress']);
    expect(titles('workout'), ['Warm up', 'Main workout', 'Cool down', 'Record progress']);
  });

  test('icons are valid keys and colours are opaque', () {
    for (final t in kRoutineTemplates) {
      expect(kIconKeys, contains(t.icon));
      expect(t.color >> 24, 0xFF);
      expect(t.schedule.isValid, isTrue);
      expect(t.totalMinutes, greaterThan(0));
    }
    expect(routineTemplateByKey('nope'), isNull);
  });
}
