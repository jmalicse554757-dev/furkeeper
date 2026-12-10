import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/utils/birthday.dart';

// Monthly milestones (months 1-11). Pinned dates, far from the real today.
Pet _pet({DateTime? birthday, bool passedAway = false}) => Pet(
  id: 'p1',
  name: 'Mochi',
  species: Species.cat,
  birthday: birthday,
  passedAway: passedAway,
  createdAt: DateTime(2028, 1, 1),
);

PetRecord _record(
  String id,
  RecordType type,
  DateTime given, {
  double? kg,
  DateTime? due,
  bool suggested = false,
}) => PetRecord(
  id: id,
  petId: 'p1',
  type: type,
  title: 'Anti-rabies',
  dateGiven: given,
  weightKg: kg,
  nextDue: due,
  suggested: suggested,
);

/// The months a pet born on [born] turns on [day] (9 AM), or null.
int? _months(DateTime born, DateTime day) => monthsOldToday(
  _pet(birthday: born),
  DateTime(day.year, day.month, day.day, 9),
);

void main() {
  group('which day, which N', () {
    test('each month 1-11 shows the right N (born Jan 31: last days)', () {
      final DateTime born = DateTime(2033, 1, 31);
      final List<DateTime> days = [
        DateTime(2033, 2, 28), // 2033: not a leap year
        DateTime(2033, 3, 31),
        DateTime(2033, 4, 30),
        DateTime(2033, 5, 31),
        DateTime(2033, 6, 30),
        DateTime(2033, 7, 31),
        DateTime(2033, 8, 31),
        DateTime(2033, 9, 30),
        DateTime(2033, 10, 31),
        DateTime(2033, 11, 30),
        DateTime(2033, 12, 31),
      ];
      for (int n = 1; n <= 11; n++) {
        final DateTime day = days[n - 1];
        expect(_months(born, day), n, reason: '$day');
        expect(milestoneToday(_pet(birthday: born), day), Milestone.month(n));
        // The day before is not the milestone.
        expect(_months(born, day.subtract(const Duration(days: 1))), isNull);
      }
      expect(_months(born, DateTime(2033, 3, 1)), isNull);
    });

    test('a mid-month birth day: same day each month', () {
      final DateTime born = DateTime(2033, 3, 15);
      expect(_months(born, DateTime(2033, 4, 15)), 1);
      expect(_months(born, DateTime(2033, 9, 15)), 6);
      expect(_months(born, DateTime(2034, 2, 15)), 11);
      expect(_months(born, DateTime(2033, 4, 14)), isNull);
      expect(_months(born, DateTime(2033, 4, 16)), isNull);
    });

    test('Feb in a non-leap year: 29, 30, 31 births → Feb 28', () {
      for (final int day in [29, 30, 31]) {
        final DateTime born = DateTime(2033, 1, day);
        expect(_months(born, DateTime(2033, 2, 28)), 1, reason: 'Jan $day');
        expect(_months(born, DateTime(2033, 2, 27)), isNull);
        expect(_months(born, DateTime(2033, 3, 1)), isNull);
      }
    });

    test('Feb in a leap year: 29, 30, 31 births → Feb 29', () {
      for (final int day in [29, 30, 31]) {
        final DateTime born = DateTime(2031, 12, day);
        expect(_months(born, DateTime(2032, 2, 29)), 2, reason: 'Dec $day');
        expect(_months(born, DateTime(2032, 2, 28)), isNull);
      }
      // A 28th birth stays on the 28th.
      expect(_months(DateTime(2031, 12, 28), DateTime(2032, 2, 28)), 2);
      expect(_months(DateTime(2031, 12, 28), DateTime(2032, 2, 29)), isNull);
    });

    test('30-day months: a 31st birth falls on the 30th', () {
      final DateTime born = DateTime(2033, 3, 31);
      expect(_months(born, DateTime(2033, 4, 30)), 1);
      expect(_months(born, DateTime(2033, 4, 29)), isNull);
      expect(_months(born, DateTime(2033, 6, 30)), 3);
      expect(_months(born, DateTime(2033, 9, 30)), 6);
      expect(_months(born, DateTime(2033, 11, 30)), 8);
      // 30 births in a 30-day month: the 30th, of course.
      expect(_months(DateTime(2033, 5, 30), DateTime(2033, 6, 30)), 1);
    });

    test('year boundary: born Dec 31 → Jan 31 is month 1', () {
      expect(_months(DateTime(2032, 12, 31), DateTime(2033, 1, 31)), 1);
      expect(_months(DateTime(2032, 12, 31), DateTime(2033, 2, 28)), 2);
    });

    test('month 12 = the birthday card only; 13+ = nothing', () {
      final Pet pet = _pet(birthday: DateTime(2033, 1, 31));
      final DateTime first = DateTime(2034, 1, 31, 9);
      expect(monthsOldToday(pet, first), isNull);
      expect(milestoneToday(pet, first), const Milestone.birthday(1));
      expect(milestoneToday(pet, DateTime(2034, 2, 28, 9)), isNull);
      expect(milestoneToday(pet, DateTime(2035, 5, 31, 9)), isNull);
      // Yearly birthdays are unchanged.
      expect(
        milestoneToday(pet, DateTime(2036, 1, 31, 9)),
        const Milestone.birthday(3),
      );
    });

    test('born today (month 0), memorial or no birthday: nothing', () {
      final DateTime day = DateTime(2033, 6, 15, 9);
      for (final Pet p in [
        _pet(birthday: DateTime(2033, 6, 15)),
        _pet(birthday: DateTime(2033, 5, 15), passedAway: true),
        _pet(),
      ]) {
        expect(monthsOldToday(p, day), isNull);
        expect(milestoneToday(p, day), isNull);
      }
    });

    test('Pet details line stays the birthday countdown', () {
      final Pet pet = _pet(birthday: DateTime(2033, 1, 15));
      expect(
        birthdayLine(pet, DateTime(2033, 5, 15, 9)),
        'Birthday in 245 days',
      );
    });
  });

  group('monthly card rows', () {
    final Pet pet = _pet(birthday: DateTime(2033, 1, 15));
    final DateTime now = DateTime(2033, 5, 15, 9); // 4 months old

    BirthdayStats stats(List<PetRecord> records) =>
        BirthdayStats.of(pet, records, now, monthly: true);

    test('age = months; since last month = records near Apr 15 and today', () {
      final BirthdayStats s = stats([
        _record('w0', RecordType.weight, DateTime(2033, 1, 15), kg: 0.5),
        _record('w1', RecordType.weight, DateTime(2033, 4, 12), kg: 2.1),
        _record('w2', RecordType.weight, DateTime(2033, 5, 15), kg: 2.5),
      ]);
      expect(s.age, 4);
      expect(s.weightText, '+0.4 kg');
    });

    test('loss and <0.05 kg are neutral', () {
      String? text(double before, double after) => stats([
        _record('w1', RecordType.weight, DateTime(2033, 4, 15), kg: before),
        _record('w2', RecordType.weight, DateTime(2033, 5, 15), kg: after),
      ]).weightText;
      expect(text(3, 2.6), '-0.4 kg');
      expect(text(3, 3.04), 'No change');
    });

    test('month 1 compares with the birth date', () {
      final BirthdayStats s = BirthdayStats.of(
        pet,
        [
          _record('w0', RecordType.weight, DateTime(2033, 1, 16), kg: 0.4),
          _record('w1', RecordType.weight, DateTime(2033, 2, 15), kg: 1.1),
        ],
        DateTime(2033, 2, 15, 9),
        monthly: true,
      );
      expect(s.weightText, '+0.7 kg');
    });

    test('"Since last month" hides without a weight near both dates', () {
      expect(stats(const []).weightText, isNull);
      // Only near today.
      expect(
        stats([
          _record('w2', RecordType.weight, DateTime(2033, 5, 14), kg: 2.5),
        ]).weightText,
        isNull,
      );
      // Last month's is 8+ days from Apr 15.
      expect(
        stats([
          _record('w1', RecordType.weight, DateTime(2033, 4, 7), kg: 2),
          _record('w2', RecordType.weight, DateTime(2033, 5, 15), kg: 2.5),
        ]).weightText,
        isNull,
      );
      // A week either side still counts.
      expect(
        stats([
          _record('w1', RecordType.weight, DateTime(2033, 4, 22), kg: 2),
          _record('w2', RecordType.weight, DateTime(2033, 5, 8), kg: 2.5),
        ]).weightText,
        '+0.5 kg',
      );
      // Two weights 2 days apart are not "a month".
      expect(
        stats([
          _record('w1', RecordType.weight, DateTime(2033, 4, 29), kg: 2),
          _record('w2', RecordType.weight, DateTime(2033, 5, 1), kg: 2.1),
        ]).weightText,
        isNull,
      );
    });

    test('vaccines so far: given ones only', () {
      final BirthdayStats s = stats([
        _record('v1', RecordType.vaccine, DateTime(2033, 3, 1)),
        _record('v2', RecordType.vaccine, DateTime(2033, 4, 1)),
        _record(
          's1',
          RecordType.vaccine,
          DateTime(2033, 4, 2),
          suggested: true,
        ),
        _record('f1', RecordType.vaccine, DateTime(2033, 6, 1)),
      ]);
      expect(s.vaccines, 2);
    });
  });

  group('"Next vaccine due" row text (both cards)', () {
    final Pet pet = _pet(birthday: DateTime(2033, 1, 15));
    final DateTime now = DateTime(2033, 5, 15, 9);

    String? next(PetRecord r, {bool monthly = true}) =>
        BirthdayStats.of(pet, [r], now, monthly: monthly).nextVaccineText;

    test('upcoming: "<name> · <date>"; due today is not past', () {
      expect(
        next(
          _record(
            'v',
            RecordType.vaccine,
            DateTime(2033, 4, 1),
            due: DateTime(2033, 6, 1),
          ),
        ),
        'Anti-rabies · Jun 1, 2033',
      );
      expect(
        next(
          _record(
            'v',
            RecordType.vaccine,
            DateTime(2033, 4, 1),
            due: DateTime(2033, 5, 15),
          ),
        ),
        'Anti-rabies · May 15, 2033',
      );
    });

    test('suggested keeps the label', () {
      expect(
        next(
          _record(
            'v',
            RecordType.vaccine,
            DateTime(2033, 4, 1),
            due: DateTime(2033, 6, 1),
            suggested: true,
          ),
        ),
        'Anti-rabies · Suggested · Jun 1, 2033',
      );
    });

    test('past due is neutral: "was due", never late/missed/overdue', () {
      for (final bool monthly in [true, false]) {
        final String? text = next(
          _record(
            'v',
            RecordType.vaccine,
            DateTime(2033, 3, 1),
            due: DateTime(2033, 5, 1),
          ),
          monthly: monthly,
        );
        expect(text, 'Anti-rabies · was due May 1, 2033');
        for (final String word in ['late', 'missed', 'behind', 'overdue']) {
          expect(text!.toLowerCase(), isNot(contains(word)));
        }
      }
      expect(
        next(
          _record(
            'v',
            RecordType.vaccine,
            DateTime(2033, 3, 1),
            due: DateTime(2033, 5, 1),
            suggested: true,
          ),
        ),
        'Anti-rabies · Suggested · was due May 1, 2033',
      );
    });
  });
}
