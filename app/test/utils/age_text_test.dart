import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/utils/age_text.dart';

void main() {
  final DateTime now = DateTime(2026, 11, 16, 9, 30);

  final Map<DateTime, String> table = {
    DateTime(2024, 9, 16): '2 yrs 2 mos',
    DateTime(2024, 9, 17): '2 yrs 1 mo',
    DateTime(2025, 11, 16): '1 yr',
    DateTime(2025, 10, 16): '1 yr 1 mo',
    DateTime(2025, 11, 17): '11 mos',
    DateTime(2026, 6, 16): '5 mos',
    DateTime(2026, 10, 16): '1 mo',
    DateTime(2026, 10, 17): '4 wks',
    DateTime(2026, 10, 26): '3 wks',
    DateTime(2026, 11, 9): '1 wk',
    DateTime(2026, 11, 10): 'Under 1 wk',
    DateTime(2026, 11, 16): 'Under 1 wk',
  };

  for (final MapEntry<DateTime, String> row in table.entries) {
    test('born ${row.key.toIso8601String().substring(0, 10)} → '
        '"${row.value}"', () {
      expect(ageText(row.key, now), row.value);
    });
  }

  test('the time of day does not matter', () {
    expect(ageText(DateTime(2026, 6, 16, 23, 59), now), '5 mos');
    expect(ageText(DateTime(2026, 6, 16), DateTime(2026, 11, 16)), '5 mos');
  });

  test('a leap-day birthday counts its year on Mar 1 in other years', () {
    expect(ageText(DateTime(2024, 2, 29), DateTime(2025, 2, 28)), '11 mos');
    expect(ageText(DateTime(2024, 2, 29), DateTime(2025, 3, 1)), '1 yr');
  });

  test('no birthday or a future one → null (age hidden)', () {
    expect(ageText(null, now), isNull);
    expect(ageText(DateTime(2026, 11, 17), now), isNull);
  });
}
