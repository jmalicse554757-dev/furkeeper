import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/utils/birthday.dart';

// Pinned dates, far from the real today.
Pet _pet({DateTime? birthday, bool passedAway = false, String id = 'p1'}) =>
    Pet(
      id: id,
      name: 'Mochi',
      species: Species.dog,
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
  DateTime? doneAt,
  bool suggested = false,
  String title = 'Anti-rabies',
}) => PetRecord(
  id: id,
  petId: 'p1',
  type: type,
  title: title,
  dateGiven: given,
  weightKg: kg,
  nextDue: due,
  doneAt: doneAt,
  suggested: suggested,
);

void main() {
  group('date logic (local dates, pinned clock)', () {
    final Pet pet = _pet(birthday: DateTime(2030, 6, 15));

    test('today: line, days 0, turns N', () {
      final DateTime now = DateTime(2033, 6, 15, 23, 59);
      expect(isBirthdayToday(pet, now), isTrue);
      expect(daysToBirthday(pet, now), 0);
      expect(birthdayLine(pet, now), 'Birthday today 🎉');
      expect(turnsAge(pet, now.year), 3);
    });

    test('tomorrow and later', () {
      expect(
        birthdayLine(pet, DateTime(2033, 6, 14, 0, 1)),
        'Birthday in 1 day',
      );
      expect(birthdayLine(pet, DateTime(2033, 6, 5)), 'Birthday in 10 days');
      expect(isBirthdayToday(pet, DateTime(2033, 6, 14, 23, 59)), isFalse);
    });

    test('the day after: next year (364 days away)', () {
      expect(daysToBirthday(pet, DateTime(2033, 6, 16)), 364);
      expect(nextBirthday(pet, DateTime(2033, 6, 16)), DateTime(2034, 6, 15));
    });

    test('year boundary: Dec 31 and Jan 1 birthdays', () {
      final Pet dec31 = _pet(birthday: DateTime(2029, 12, 31));
      final Pet jan1 = _pet(birthday: DateTime(2030, 1, 1));
      final DateTime newYearsEve = DateTime(2032, 12, 31, 20);
      expect(isBirthdayToday(dec31, newYearsEve), isTrue);
      expect(birthdayLine(jan1, newYearsEve), 'Birthday in 1 day');
      expect(nextBirthday(jan1, newYearsEve), DateTime(2033, 1, 1));
      final DateTime newYear = DateTime(2033, 1, 1, 0, 30);
      expect(isBirthdayToday(jan1, newYear), isTrue);
      expect(turnsAge(jan1, newYear.year), 3);
      expect(nextBirthday(dec31, newYear), DateTime(2033, 12, 31));
    });

    test('Feb 29: on Feb 29 in leap years, Feb 28 otherwise', () {
      final Pet leap = _pet(birthday: DateTime(2028, 2, 29));
      // 2031: not a leap year.
      expect(isBirthdayToday(leap, DateTime(2031, 2, 28, 9)), isTrue);
      expect(isBirthdayToday(leap, DateTime(2031, 3, 1, 9)), isFalse);
      // 2032: a leap year.
      expect(isBirthdayToday(leap, DateTime(2032, 2, 28, 9)), isFalse);
      expect(isBirthdayToday(leap, DateTime(2032, 2, 29, 9)), isTrue);
      expect(birthdayLine(leap, DateTime(2032, 2, 28)), 'Birthday in 1 day');
      expect(birthdayIn(DateTime(2028, 2, 29), 2029), DateTime(2029, 2, 28));
    });

    test('a pet born today has its 1st birthday next year', () {
      final Pet baby = _pet(birthday: DateTime(2033, 6, 15));
      final DateTime now = DateTime(2033, 6, 15, 10);
      expect(isBirthdayToday(baby, now), isFalse);
      expect(nextBirthday(baby, now), DateTime(2034, 6, 15));
    });

    test('memorial, no birthday or born after today: nothing', () {
      final DateTime now = DateTime(2033, 6, 15, 9);
      for (final Pet p in [
        _pet(birthday: DateTime(2030, 6, 15), passedAway: true),
        _pet(),
        _pet(birthday: DateTime(2033, 7, 1)),
      ]) {
        expect(nextBirthday(p, now), isNull);
        expect(birthdayLine(p, now), isNull);
        expect(isBirthdayToday(p, now), isFalse);
      }
      expect(
        birthdayPets([
          _pet(id: 'a', birthday: DateTime(2030, 6, 15)),
          _pet(id: 'b', birthday: DateTime(2031, 6, 15)),
          _pet(id: 'c', birthday: DateTime(2030, 6, 15), passedAway: true),
          _pet(id: 'd'),
        ], now).map((p) => p.id),
        ['a', 'b'],
      );
    });
  });

  group('BirthdayStats', () {
    final Pet pet = _pet(birthday: DateTime(2030, 6, 15));
    final DateTime now = DateTime(2033, 6, 15, 9);

    test('vaccine count: given vaccines only (no suggestions, no other types,'
        ' none in the future)', () {
      final BirthdayStats s = BirthdayStats.of(pet, [
        _record('v1', RecordType.vaccine, DateTime(2031, 1, 1)),
        _record('v2', RecordType.vaccine, DateTime(2032, 1, 1)),
        _record('v3', RecordType.vaccine, DateTime(2033, 6, 15)),
        _record(
          's1',
          RecordType.vaccine,
          DateTime(2033, 1, 1),
          suggested: true,
        ),
        _record('f1', RecordType.vaccine, DateTime(2033, 7, 1)),
        _record('d1', RecordType.deworming, DateTime(2033, 1, 1)),
      ], now);
      expect(s.vaccines, 3);
      expect(s.age, 3);
    });

    test('weight change from records near both birthdays', () {
      final BirthdayStats s = BirthdayStats.of(pet, [
        _record('w1', RecordType.weight, DateTime(2032, 6, 1), kg: 10.3),
        _record('w2', RecordType.weight, DateTime(2033, 6, 20), kg: 11.5),
        _record('w3', RecordType.weight, DateTime(2033, 1, 1), kg: 20),
      ], now);
      expect(s.weightText, '+1.2 kg');
    });

    test('weight loss and no change are neutral', () {
      String? text(double before, double after) => BirthdayStats.of(pet, [
        _record('w1', RecordType.weight, DateTime(2032, 6, 15), kg: before),
        _record('w2', RecordType.weight, DateTime(2033, 6, 15), kg: after),
      ], now).weightText;
      expect(text(12, 11.5), '-0.5 kg');
      expect(text(12, 12.02), 'No change');
    });

    test('weight row hides when data is missing near either date', () {
      expect(BirthdayStats.of(pet, const [], now).weightText, isNull);
      // Only near today.
      expect(
        BirthdayStats.of(pet, [
          _record('w2', RecordType.weight, DateTime(2033, 6, 10), kg: 11),
        ], now).weightText,
        isNull,
      );
      // Last year's is 31+ days from the birthday.
      expect(
        BirthdayStats.of(pet, [
          _record('w1', RecordType.weight, DateTime(2032, 5, 14), kg: 9),
          _record('w2', RecordType.weight, DateTime(2033, 6, 10), kg: 11),
        ], now).weightText,
        isNull,
      );
    });

    test('next vaccine due: the earliest open one, or none', () {
      final BirthdayStats s = BirthdayStats.of(pet, [
        _record(
          'v1',
          RecordType.vaccine,
          DateTime(2032, 9, 1),
          due: DateTime(2033, 9, 1),
          title: '5-in-1',
        ),
        _record(
          'v2',
          RecordType.vaccine,
          DateTime(2032, 7, 1),
          due: DateTime(2033, 7, 1),
        ),
        _record(
          'd1',
          RecordType.deworming,
          DateTime(2033, 6, 1),
          due: DateTime(2033, 6, 20),
          title: 'Deworming',
        ),
      ], now);
      expect(s.nextVaccineText, 'Anti-rabies · Jul 1, 2033');
      final BirthdayStats done = BirthdayStats.of(pet, [
        _record(
          'v1',
          RecordType.vaccine,
          DateTime(2032, 7, 1),
          due: DateTime(2033, 7, 1),
          doneAt: DateTime(2033, 6, 1),
        ),
      ], now);
      expect(done.nextVaccineText, isNull);
    });
  });
}
