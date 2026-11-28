import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/utils/manila_day.dart';

// Edge cases for the Manila (UTC+8) day key and the daily counter id
// `counters/{uid}_{yyyy-mm-dd}` (BR-32).
//
// Already covered in test/utils/manila_day_test.dart, so skipped here:
//   - 'Manila day = UTC + 8 h; resets at local midnight'
//     (15:59 UTC same day, 16:00 UTC next day, Nov 2026)
//   - 'crosses month and year ends; pads month and day'
//     (2026-12-31 16:00Z, 2026-02-28 16:00Z, 2028-02-28 16:00Z, padding)
//   - 'a local DateTime is converted to UTC first'
//   - 'counter id is {uid}_{yyyy-mm-dd}'
//
// Fixed instants only: no DateTime.now(), so the result never depends on the
// day the tests run.
//
// manila_day.dart has no "today's limit reached" helper (the cap of 5 lives
// only in the Rules), so there is nothing to test at 4 / 5 / 6 here.

void main() {
  group('Manila midnight boundary', () {
    test('15:59:59.999Z is still the same Manila day', () {
      expect(
        manilaDayKey(DateTime.utc(2026, 7, 14, 15, 59, 59, 999)),
        '2026-07-14',
      );
    });

    test('16:00:00.000Z is the next Manila day', () {
      expect(manilaDayKey(DateTime.utc(2026, 7, 14, 16)), '2026-07-15');
    });

    test('one millisecond before and at the boundary are different days', () {
      final String before =
          manilaDayKey(DateTime.utc(2026, 7, 14, 15, 59, 59, 999));
      final String at = manilaDayKey(DateTime.utc(2026, 7, 14, 16));
      expect(before, isNot(at));
    });

    test('instants in the same Manila day share one key across UTC days', () {
      // 17:00Z on the 27th and 15:59:59.999Z on the 28th are both Nov 28
      // in Manila, though they are different UTC dates.
      const String first = '2026-11-28';
      expect(manilaDayKey(DateTime.utc(2026, 11, 27, 17)), first);
      expect(
        manilaDayKey(DateTime.utc(2026, 11, 28, 15, 59, 59, 999)),
        first,
      );
    });
  });

  group('the machine time zone does not matter', () {
    test('the same instant as UTC and as local gives the same id', () {
      for (final DateTime instant in <DateTime>[
        DateTime.utc(2026, 3, 1, 15, 59, 59), // 23:59 Manila, Mar 1.
        DateTime.utc(2026, 3, 1, 16), // 00:00 Manila, Mar 2.
        DateTime.utc(2026, 12, 31, 16), // year end.
      ]) {
        final DateTime local = instant.toLocal();
        expect(local.isUtc, isFalse);
        expect(
          local.millisecondsSinceEpoch,
          instant.millisecondsSinceEpoch,
          reason: 'same instant',
        );
        expect(
          dailyCounterId('uid42', local),
          dailyCounterId('uid42', instant),
        );
        expect(manilaDayKey(local), manilaDayKey(instant));
      }
    });

    test('a local DateTime is not read as its own calendar date', () {
      // 20:00Z is already the next day in Manila, whatever zone the host is
      // in, because the key converts to UTC first.
      final DateTime local = DateTime.utc(2026, 6, 1, 20).toLocal();
      expect(dailyCounterId('u', local), 'u_2026-06-02');
    });
  });

  group('year end, month end and leap day', () {
    test('Dec 31 15:59:59.999Z stays in the old year', () {
      expect(
        manilaDayKey(DateTime.utc(2026, 12, 31, 15, 59, 59, 999)),
        '2026-12-31',
      );
    });

    test('Dec 31 16:00Z becomes Jan 1 of the next year', () {
      expect(manilaDayKey(DateTime.utc(2026, 12, 31, 16)), '2027-01-01');
      expect(manilaDayKey(DateTime.utc(2027, 12, 31, 16)), '2028-01-01');
    });

    test('Feb 28 and Feb 29 in 2028 (leap year)', () {
      expect(
        manilaDayKey(DateTime.utc(2028, 2, 28, 15, 59, 59, 999)),
        '2028-02-28',
      );
      expect(
        manilaDayKey(DateTime.utc(2028, 2, 29, 15, 59, 59, 999)),
        '2028-02-29',
      );
      expect(manilaDayKey(DateTime.utc(2028, 2, 29, 16)), '2028-03-01');
    });

    test('Feb 28 to Mar 1 in 2027 (no Feb 29)', () {
      expect(
        manilaDayKey(DateTime.utc(2027, 2, 28, 15, 59, 59, 999)),
        '2027-02-28',
      );
      expect(manilaDayKey(DateTime.utc(2027, 2, 28, 16)), '2027-03-01');
    });
  });

  group('zero padding and four-digit year', () {
    test('single-digit month and day are padded', () {
      // 01:00Z on Sep 7 is 09:00 Manila, same day.
      expect(manilaDayKey(DateTime.utc(2026, 9, 7, 1)), '2026-09-07');
      expect(manilaDayKey(DateTime.utc(2027, 2, 3, 1)), '2027-02-03');
    });

    test('padding still holds when the day rolls over', () {
      // Jan 4 16:00Z is Jan 5 in Manila.
      expect(manilaDayKey(DateTime.utc(2026, 1, 4, 16)), '2026-01-05');
    });

    test('the year is always four digits', () {
      expect(manilaDayKey(DateTime.utc(2026, 11, 28)).length, 10);
      expect(
        manilaDayKey(DateTime.utc(2026, 11, 28)).startsWith('2026-'),
        isTrue,
      );
    });
  });

  group('counter id shape against the Rules', () {
    // Copied from firebase/firestore.rules, match /counters/{counterId}:
    //   counterId.matches('^' + request.auth.uid + '_[0-9]{4}-[0-9]{2}-[0-9]{2}$')
    // Keep in sync with the Rules: if that line changes, this must too.
    RegExp rulesCounterId(String uid) => RegExp(
          '^${uid}_[0-9]{4}-[0-9]{2}-[0-9]{2}\$',
        );

    test('the id matches the Rules regex for a plain uid', () {
      final String id = dailyCounterId('abc123', DateTime.utc(2026, 11, 28, 1));
      expect(id, 'abc123_2026-11-28');
      expect(rulesCounterId('abc123').hasMatch(id), isTrue);
    });

    test('a uid with "_" and digits gets exactly one trailing date', () {
      const String uid = 'josh_12_aa';
      final String id = dailyCounterId(uid, DateTime.utc(2026, 11, 27, 16));
      expect(id, 'josh_12_aa_2026-11-28');
      expect(rulesCounterId(uid).hasMatch(id), isTrue);
      // One more "_" than the uid has, so the date is the only suffix.
      expect('_'.allMatches(id).length, '_'.allMatches(uid).length + 1);
      expect(id.split('_').last, '2026-11-28');
    });

    test('a Firebase-style uid and a digits-only uid still match', () {
      const String firebaseUid = 'Xk9Lm2NoPqR3sTu4VwXyZ5a6b7c8';
      final String firebaseId =
          dailyCounterId(firebaseUid, DateTime.utc(2028, 2, 29, 16));
      expect(firebaseId, '${firebaseUid}_2028-03-01');
      expect(rulesCounterId(firebaseUid).hasMatch(firebaseId), isTrue);

      final String digitsId =
          dailyCounterId('1234567890', DateTime.utc(2026, 1, 4, 16));
      expect(digitsId, '1234567890_2026-01-05');
      expect(rulesCounterId('1234567890').hasMatch(digitsId), isTrue);
    });

    test('the id is not accepted without a full yyyy-mm-dd date', () {
      expect(rulesCounterId('abc123').hasMatch('abc123_2026-11-8'), isFalse);
      expect(rulesCounterId('abc123').hasMatch('abc123_26-11-28'), isFalse);
      expect(rulesCounterId('abc123').hasMatch('abc123'), isFalse);
    });

    test('a new Manila day is a new document', () {
      const String uid = 'abc123';
      final String today =
          dailyCounterId(uid, DateTime.utc(2026, 11, 28, 15, 59, 59, 999));
      final String tomorrow =
          dailyCounterId(uid, DateTime.utc(2026, 11, 28, 16));
      expect(today, 'abc123_2026-11-28');
      expect(tomorrow, 'abc123_2026-11-29');
      expect(today, isNot(tomorrow));
    });

    test('the id is the uid, "_" and the day key, nothing else', () {
      const String uid = 'uid_7';
      final DateTime now = DateTime.utc(2026, 5, 9, 16);
      expect(dailyCounterId(uid, now), '${uid}_${manilaDayKey(now)}');
    });
  });
}
