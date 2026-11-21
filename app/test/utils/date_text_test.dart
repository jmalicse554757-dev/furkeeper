import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/utils/date_text.dart';

void main() {
  test('shortDate: "Aug 12, 2024"', () {
    expect(shortDate(DateTime(2024, 8, 12)), 'Aug 12, 2024');
    expect(shortDate(DateTime(2026, 1, 1)), 'Jan 1, 2026');
    expect(shortDate(DateTime(2025, 12, 31)), 'Dec 31, 2025');
  });
}
