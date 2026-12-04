import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/core/errors/result.dart';
import 'package:daylight/core/utilities/formatting.dart';
import 'package:daylight/core/utilities/ids.dart';
import 'package:daylight/core/utilities/json_lists.dart';
import 'package:daylight/core/utilities/validation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Validate', () {
    test('requiredText trims and rejects empty / too long', () {
      expect(Validate.requiredText('  Read  ', field: 'name', max: 60), 'Read');
      expect(() => Validate.requiredText('   ', field: 'name', max: 60),
          throwsA(isA<ValidationException>().having((e) => e.field, 'field', 'name')));
      expect(() => Validate.requiredText('x' * 61, field: 'name', max: 60), throwsA(isA<ValidationException>()));
      expect(Validate.requiredText('x' * 60, field: 'name', max: 60), hasLength(60));
    });

    test('emoji count as one character', () {
      expect(Validate.requiredText('🌞' * 60, field: 'name', max: 60), isNotEmpty);
    });

    test('optionalText maps blank to null', () {
      expect(Validate.optionalText('  ', field: 'description', max: 280), isNull);
      expect(Validate.optionalText(null, field: 'description', max: 280), isNull);
      expect(() => Validate.optionalText('x' * 281, field: 'description', max: 280),
          throwsA(isA<ValidationException>()));
    });

    test('minutesOfDay', () {
      expect(Validate.minutesOfDay(0, field: 'r'), 0);
      expect(Validate.minutesOfDay(1439, field: 'r'), 1439);
      expect(() => Validate.minutesOfDay(1440, field: 'r'), throwsA(isA<ValidationException>()));
    });
  });

  test('ids are unique uuid v4', () {
    final ids = {for (var i = 0; i < 1000; i++) newId()};
    expect(ids, hasLength(1000));
    expect(ids.first, matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
  });

  test('formatting', () {
    expect(Formatting.percent(0.756), '76%');
    expect(Formatting.percent(null), '–');
    expect(Formatting.minutesToHhMm(425), '07:05');
    expect(Formatting.minutesTo12h(0), '12:00 AM');
    expect(Formatting.minutesTo12h(1260), '9:00 PM');
    expect(Formatting.durationMinutes(75), '1 h 15 min');
    expect(Formatting.plural(1, 'day'), '1 day');
    expect(Formatting.plural(3, 'day'), '3 days');
    expect(Formatting.greetingForHour(8), 'Good morning');
  });

  test('json columns are tolerant of corrupt values', () {
    expect(JsonColumns.decodeStringList('["a","b"]'), ['a', 'b']);
    expect(JsonColumns.decodeStringList('not json'), isEmpty);
    expect(JsonColumns.decodeStringMap('{"a":"1","b":2}'), {'a': '1'});
    expect(JsonColumns.decodeStringMap(JsonColumns.encodeStringMap({'x': 'y'})), {'x': 'y'});
  });

  test('Result.guard captures AppExceptions', () async {
    final ok = await Result.guard(() async => 1);
    expect(ok.valueOrNull, 1);
    final err = await Result.guard<int>(() async => throw const InvalidStateException('nope'));
    expect(err.isErr, isTrue);
    expect(err.errorOrNull?.userMessage, 'nope');
    expect(err.fold((v) => 'ok', (e) => e.userMessage), 'nope');
  });
}
