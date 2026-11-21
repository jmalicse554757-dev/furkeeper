import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/sex.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/pet/pet_firestore_mapping.dart';

void main() {
  final DateTime birthday = DateTime(2023, 3, 14);

  final PetDraft full = PetDraft(
    name: '  Kaido ',
    species: Species.dog,
    breed: ' Aspin ',
    motherBreed: 'Shih Tzu',
    fatherBreed: 'Aspin',
    sex: Sex.male,
    birthday: DateTime(2023, 3, 14, 15, 30),
    weightKg: 12.5,
    allergies: 'Chicken',
  );

  group('newPetToMap', () {
    test(
      'a full pet: trimmed text, wire values, birthday at local midnight',
      () {
        expect(newPetToMap(full), {
          'name': 'Kaido',
          'species': 'dog',
          'breed': 'Aspin',
          'motherBreed': 'Shih Tzu',
          'fatherBreed': 'Aspin',
          'sex': 'male',
          'birthday': birthday,
          'weightKg': 12.5,
          'allergies': 'Chicken',
          'passedAway': false,
        });
      },
    );

    test('missing and blank optional fields are left out, never ""', () {
      expect(
        newPetToMap(
          const PetDraft(
            name: 'Muning',
            species: Species.cat,
            breed: '   ',
            allergies: '',
          ),
        ),
        {'name': 'Muning', 'species': 'cat', 'passedAway': false},
      );
    });
  });

  group('dateOnly', () {
    test('is local midnight, not UTC midnight', () {
      final DateTime date = dateOnly(DateTime(2026, 11, 16, 7));
      expect(date, DateTime(2026, 11, 16));
      expect(date.isUtc, isFalse);
    });

    test('a UTC instant becomes its local calendar date', () {
      final DateTime instant = DateTime.utc(2026, 11, 15, 23);
      final DateTime local = instant.toLocal();
      expect(dateOnly(instant), DateTime(local.year, local.month, local.day));
    });
  });

  group('petChangesToMap', () {
    final Pet kaido = petFromMap('p1', {
      ...newPetToMap(full),
      'createdAt': DateTime(2026, 1, 1),
    })!;

    test('no change → nothing to set or remove', () {
      final changes = petChangesToMap(kaido, PetDraft.fromPet(kaido));
      expect(changes.set, isEmpty);
      expect(changes.remove, isEmpty);
    });

    test('changed fields are set; cleared fields are removed', () {
      final changes = petChangesToMap(
        kaido,
        PetDraft.fromPet(kaido).copyWith(
          name: 'Kai ',
          weightKg: 13,
          breed: '',
          motherBreed: null,
          fatherBreed: null,
          sex: null,
        ),
      );
      expect(changes.set, {'name': 'Kai', 'weightKg': 13.0});
      expect(changes.remove, {'breed', 'motherBreed', 'fatherBreed', 'sex'});
    });

    test('a birthday on the same day (other time) is not a change', () {
      final changes = petChangesToMap(
        kaido,
        PetDraft.fromPet(kaido).copyWith(birthday: DateTime(2023, 3, 14, 22)),
      );
      expect(changes.set, isEmpty);
    });
  });

  group('petFromMap', () {
    test('reads a stored pet back', () {
      final Pet pet = petFromMap('p1', {
        ...newPetToMap(full),
        'weightKg': 12, // a whole number may come back as int
        'createdAt': DateTime(2026, 1, 1),
        'updatedAt': DateTime(2026, 1, 2),
      })!;
      expect(pet.name, 'Kaido');
      expect(pet.species, Species.dog);
      expect(pet.sex, Sex.male);
      expect(pet.birthday, birthday);
      expect(pet.weightKg, 12.0);
      expect(pet.passedAway, isFalse);
      expect(pet.createdAt, DateTime(2026, 1, 1));
    });

    test('a passed-away pet', () {
      final Pet pet = petFromMap('p1', {
        'name': 'Kaido',
        'species': 'dog',
        'passedAway': true,
        'passedAwayAt': DateTime(2026, 11, 1),
      })!;
      expect(pet.passedAway, isTrue);
      expect(pet.passedAwayAt, DateTime(2026, 11, 1));
    });

    test('no name or an unknown species → null (skipped, no crash)', () {
      expect(petFromMap('p1', {'species': 'dog'}), isNull);
      expect(petFromMap('p1', {'name': 'X', 'species': 'dragon'}), isNull);
    });
  });

  group('comparePets', () {
    Pet pet(String id, {DateTime? createdAt, bool passedAway = false}) => Pet(
      id: id,
      name: id,
      species: Species.cat,
      createdAt: createdAt,
      passedAway: passedAway,
    );

    test('living by createdAt, then no createdAt yet, then passed away', () {
      final List<Pet> pets = [
        pet('gone', createdAt: DateTime(2020), passedAway: true),
        pet('pending'),
        pet('b', createdAt: DateTime(2026, 2)),
        pet('a', createdAt: DateTime(2026, 1)),
      ]..sort(comparePets);
      expect(pets.map((p) => p.id), ['a', 'b', 'pending', 'gone']);
    });
  });
}
