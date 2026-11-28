import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/utils/manila_day.dart';

void main() {
  test('Manila day = UTC + 8 h; resets at local midnight', () {
    // 15:59 UTC = 23:59 Manila, same day.
    expect(manilaDayKey(DateTime.utc(2026, 11, 27, 15, 59)), '2026-11-27');
    // 16:00 UTC = 00:00 Manila, next day.
    expect(manilaDayKey(DateTime.utc(2026, 11, 27, 16)), '2026-11-28');
  });

  test('crosses month and year ends; pads month and day', () {
    expect(manilaDayKey(DateTime.utc(2026, 12, 31, 16)), '2027-01-01');
    expect(manilaDayKey(DateTime.utc(2026, 2, 28, 16)), '2026-03-01');
    expect(manilaDayKey(DateTime.utc(2028, 2, 28, 16)), '2028-02-29');
    expect(manilaDayKey(DateTime.utc(2026, 1, 5, 1)), '2026-01-05');
  });

  test('a local DateTime is converted to UTC first', () {
    final DateTime local = DateTime.utc(2026, 6, 1, 20).toLocal();
    expect(manilaDayKey(local), '2026-06-02');
  });

  test('counter id is {uid}_{yyyy-mm-dd}', () {
    expect(
      dailyCounterId('abc123', DateTime.utc(2026, 11, 28, 1)),
      'abc123_2026-11-28',
    );
  });
}
