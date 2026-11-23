import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/utils/care_schedule.dart';

DateTime? _next(
  RecordType type, {
  required DateTime given,
  DateTime? birthday,
  String title = '',
}) => CareSchedule.suggest(
  type: type,
  species: Species.dog,
  birthday: birthday,
  dateGiven: given,
  title: title,
)?.nextDue(given);

void main() {
  // 8-week puppy, adult yearly and no birthday are already in
  // care_schedule_test.dart; these are the age boundaries around them.
  group('core vaccine age boundary', () {
    final DateTime birthday = DateTime(2026, 1, 1);

    test('at 15 weeks, the next suggestion is in 3 weeks', () {
      final DateTime given = DateTime(2026, 4, 16);
      expect(
        _next(
          RecordType.vaccine,
          given: given,
          birthday: birthday,
          title: '5-in-1',
        ),
        DateTime(2026, 5, 7),
      );
    });

    test('at 16 weeks, the next suggestion is the 6-month booster', () {
      final DateTime given = DateTime(2026, 4, 23);
      expect(
        _next(
          RecordType.vaccine,
          given: given,
          birthday: birthday,
          title: '5-in-1',
        ),
        DateTime(2026, 7, 1),
      );
    });
  });

  test('core vaccine booster is scheduled at 6 months old', () {
    expect(
      _next(
        RecordType.vaccine,
        given: DateTime(2026, 5, 1),
        birthday: DateTime(2026, 1, 1),
        title: '5-in-1',
      ),
      DateTime(2026, 7, 1),
    );
  });

  group('deworming age boundaries', () {
    final DateTime birthday = DateTime(2026, 1, 1);

    test('at 2.9 months, next due is in 2 weeks', () {
      final DateTime given = DateTime(2026, 3, 29);
      expect(
        _next(RecordType.deworming, given: given, birthday: birthday),
        DateTime(2026, 4, 12),
      );
    });

    test('at 3 months, next due is in 1 month', () {
      final DateTime given = DateTime(2026, 4, 1);
      expect(
        _next(RecordType.deworming, given: given, birthday: birthday),
        DateTime(2026, 5, 1),
      );
    });

    test('at 5.9 months, next due is in 1 month', () {
      final DateTime given = DateTime(2026, 6, 29);
      expect(
        _next(RecordType.deworming, given: given, birthday: birthday),
        DateTime(2026, 7, 29),
      );
    });

    test('at 6 months, next due is in 3 months', () {
      final DateTime given = DateTime(2026, 7, 1);
      expect(
        _next(RecordType.deworming, given: given, birthday: birthday),
        DateTime(2026, 10, 1),
      );
    });
  });
}
