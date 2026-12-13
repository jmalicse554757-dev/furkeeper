import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/pet/pet_firestore_mapping.dart';
import 'package:furkeeper/utils/pet_validators.dart';

const String _dog = '🐶'; // 2 UTF-16 units

void main() {
  group('name (BR-08)', () {
    test('required: empty or only spaces is an error', () {
      expect(PetValidators.name(''), 'Please enter a name.');
      expect(PetValidators.name('   '), 'Please enter a name.');
      expect(PetValidators.name('Kaido'), isNull);
    });

    test('saved trimmed and cut at 30 UTF-16 units', () {
      expect(PetValidators.nameValue('  Kaido '), 'Kaido');
      expect(PetValidators.nameValue('a' * 31), 'a' * 30);
    });

    test('emoji: 15 × 🐶 (30 units) fits; one more is cut whole', () {
      expect(PetValidators.nameValue(_dog * 15), _dog * 15);
      expect(PetValidators.nameValue(_dog * 16), _dog * 15);
      expect(PetValidators.nameValue('a${_dog * 15}'), 'a${_dog * 14}');
    });
  });

  group('optional texts', () {
    test('empty → null (removed, never "")', () {
      expect(PetValidators.optionalText('', PetLimits.breed), isNull);
      expect(PetValidators.optionalText('   ', PetLimits.breed), isNull);
    });

    test('breed: 50 units, 25 × 🐶 fits, emoji never split', () {
      expect(PetValidators.optionalText('b' * 51, PetLimits.breed), 'b' * 50);
      expect(PetValidators.optionalText(_dog * 25, PetLimits.breed), _dog * 25);
      expect(
        PetValidators.optionalText('b${_dog * 25}', PetLimits.breed),
        'b${_dog * 24}',
      );
    });

    test('allergies: 500 units', () {
      expect(
        PetValidators.optionalText('c' * 501, PetLimits.allergies),
        'c' * 500,
      );
      expect(
        PetValidators.optionalText(_dog * 250, PetLimits.allergies),
        _dog * 250,
      );
    });

    test('otherSpecies: 40 units, cut at whole characters', () {
      expect(
        PetValidators.optionalText('  Guinea pig ', PetLimits.otherSpecies),
        'Guinea pig',
      );
      expect(
        PetValidators.optionalText('g' * 41, PetLimits.otherSpecies),
        'g' * 40,
      );
      expect(
        PetValidators.optionalText(_dog * 21, PetLimits.otherSpecies),
        _dog * 20,
      );
    });
  });

  group('otherSpecies required for "Other" (BR-08)', () {
    test('required only when the species is Other', () {
      expect(PetValidators.otherSpecies(Species.dog, ''), isNull);
      expect(PetValidators.otherSpecies(null, ''), isNull);
      expect(
        PetValidators.otherSpecies(Species.other, ''),
        'Please say what kind of pet.',
      );
      expect(
        PetValidators.otherSpecies(Species.other, '   '),
        'Please say what kind of pet.',
      );
      expect(PetValidators.otherSpecies(Species.other, 'Guinea pig'), isNull);
    });
  });

  group('weight (BR-08)', () {
    test('parses dots, commas and whole numbers', () {
      expect(PetValidators.parseWeight('12.5'), 12.5);
      expect(PetValidators.parseWeight(' 12,5 '), 12.5);
      expect(PetValidators.parseWeight('12'), 12);
      expect(PetValidators.parseWeight(''), isNull);
      expect(PetValidators.parseWeight('12kg'), isNull);
      expect(PetValidators.parseWeight('-1'), isNull);
      expect(PetValidators.parseWeight('1.2.3'), isNull);
    });

    test('0.05 and 150 ok; 0.04 and 150.1 not; empty is fine', () {
      expect(PetValidators.weight('0.05'), isNull);
      expect(PetValidators.weight('150'), isNull);
      expect(PetValidators.weight('0.04'), PetValidators.weightMessage);
      expect(PetValidators.weight('150.1'), PetValidators.weightMessage);
      expect(PetValidators.weight('abc'), PetValidators.weightMessage);
      expect(PetValidators.weight(''), isNull);
    });
  });

  group('birthday (BR-08)', () {
    final DateTime now = DateTime(2026, 11, 16, 9);

    test('optional; past and today ok; tomorrow is an error', () {
      expect(PetValidators.birthday(null, now), isNull);
      expect(PetValidators.birthday(DateTime(2023, 3, 14), now), isNull);
      expect(PetValidators.birthday(DateTime(2026, 11, 16), now), isNull);
      expect(
        PetValidators.birthday(DateTime(2026, 11, 17), now),
        "Birthday can't be in the future.",
      );
    });

    test('exactly 40 years ago is fine; one day older is refused', () {
      expect(PetValidators.birthday(DateTime(1986, 11, 16), now), isNull);
      expect(
        PetValidators.birthday(DateTime(1986, 11, 15), now),
        "Birthday can't be more than 40 years ago.",
      );
    });

    test('leap day: Feb 29 40 years back is fine, Feb 28 is not', () {
      final DateTime leapDay = DateTime(2028, 2, 29, 9);

      expect(PetValidators.birthday(DateTime(1988, 2, 29), leapDay), isNull);
      expect(
        PetValidators.birthday(DateTime(1988, 2, 28), leapDay),
        "Birthday can't be more than 40 years ago.",
      );
    });

    test('"today" picked at 7 AM in the Philippines is saved at local '
        'midnight, so it is not after the server time', () {
      // 7 AM on Nov 16 in UTC+8 is still Nov 15 in UTC: UTC midnight of
      // Nov 16 would be in the future and the Rules would deny it.
      final DateTime sevenAm = DateTime(2026, 11, 16, 7);
      final DateTime today = DateTime(2026, 11, 16);

      expect(PetValidators.birthday(today, sevenAm), isNull);
      final DateTime saved = dateOnly(today);
      expect(saved.isUtc, isFalse);
      expect(saved.isAfter(sevenAm), isFalse);

      // The bug this avoids, in instants: PH 7 AM vs UTC midnight.
      final DateTime phSevenAm = DateTime.utc(2026, 11, 15, 23);
      final DateTime phMidnight = DateTime.utc(2026, 11, 15, 16);
      expect(DateTime.utc(2026, 11, 16).isAfter(phSevenAm), isTrue);
      expect(phMidnight.isAfter(phSevenAm), isFalse);
    });
  });
}
