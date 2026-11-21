import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/sex.dart';
import 'package:furkeeper/data/models/species.dart';

import 'package:furkeeper/ui/pets/widgets/memorial.dart';

final Pet _bantay = Pet(
  id: 'Pet1aaaaaaaaaaaaaaaa',
  name: 'Bantay',
  species: Species.dog,
  breed: 'Aspin',
  sex: Sex.male,
  weightKg: 12,
  birthday: DateTime(2024, 8, 12),
  createdAt: DateTime(2026, 1, 1),
);

void main() {
  group('memorial banner years', () {
    test('born – memorial year (from passedAwayAt)', () {
      expect(
        MemorialBanner.years(
          _bantay.copyWith(passedAway: true, passedAwayAt: DateTime(2026, 3)),
        ),
        '2024 – 2026',
      );
    });

    test('no birthday: no years line', () {
      expect(
        MemorialBanner.years(
          _bantay.copyWith(
            birthday: null,
            passedAway: true,
            passedAwayAt: DateTime(2026),
          ),
        ),
        isNull,
      );
    });
  });
}
