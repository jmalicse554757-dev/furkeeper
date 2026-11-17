import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/sex.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/utils/pet_summary.dart';

void main() {
  final DateTime now = DateTime(2026, 11, 17);
  final Pet full = Pet(
    id: 'p1',
    name: 'Mingming',
    species: Species.cat,
    breed: 'Persian',
    sex: Sex.female,
    birthday: DateTime(2024, 9, 17),
    weightKg: 3.5,
  );
  const Pet bare = Pet(id: 'p2', name: 'Muning', species: Species.cat);

  test('weightText: no trailing .0', () {
    expect(weightText(12), '12 kg');
    expect(weightText(3.5), '3.5 kg');
    expect(weightText(0.05), '0.05 kg');
  });

  test('species · breed', () {
    expect(speciesBreedLine(full), 'Cat · Persian');
    expect(speciesBreedLine(bare), 'Cat');
  });

  test('age · weight, skipping missing parts', () {
    expect(ageWeightLine(full, now), '2 yrs 2 mos · 3.5 kg');
    expect(ageWeightLine(full.copyWith(weightKg: null), now), '2 yrs 2 mos');
    expect(ageWeightLine(full.copyWith(birthday: null), now), '3.5 kg');
    expect(ageWeightLine(bare, now), isNull);
  });

  test('details line: breed (or species) · sex · age', () {
    expect(detailsLine(full, now), 'Persian · Female · 2 yrs 2 mos');
    expect(detailsLine(bare, now), 'Cat');
    expect(detailsLine(bare.copyWith(sex: Sex.male), now), 'Cat · Male');
  });

  test('card label for TalkBack', () {
    expect(petCardLabel(full), 'Mingming, Cat, view details');
    expect(
      petCardLabel(bare.copyWith(passedAway: true)),
      'Muning, Cat, in loving memory, view details',
    );
  });
}
