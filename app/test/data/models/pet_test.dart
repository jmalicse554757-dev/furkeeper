import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/sex.dart';
import 'package:furkeeper/data/models/species.dart';

void main() {
  group('Species', () {
    test('matches the Rules list, in chip order', () {
      expect(Species.values.map((s) => s.wire), [
        'dog',
        'cat',
        'rabbit',
        'bird',
        'hamster',
        'reptile',
        'other',
      ]);
      expect(Species.values.map((s) => s.label), [
        'Dog',
        'Cat',
        'Rabbit',
        'Bird',
        'Hamster',
        'Reptile',
        'Other',
      ]);
    });

    test('fromWire reads every value; unknown values are null', () {
      for (final Species species in Species.values) {
        expect(Species.fromWire(species.wire), species);
      }
      expect(Species.fromWire('Dog'), isNull);
      expect(Species.fromWire('dragon'), isNull);
      expect(Species.fromWire(null), isNull);
    });
  });

  group('Sex', () {
    test('fromWire reads male and female; anything else is null', () {
      expect(Sex.fromWire('male'), Sex.male);
      expect(Sex.fromWire('female'), Sex.female);
      expect(Sex.fromWire('other'), isNull);
      expect(Sex.fromWire(null), isNull);
    });
  });

  group('Pet', () {
    const Pet kaido = Pet(
      id: 'Pet1aaaaaaaaaaaaaaaa',
      name: 'Kaido',
      species: Species.dog,
      breed: 'Aspin',
      motherBreed: 'Shih Tzu',
      weightKg: 12.5,
      allergies: 'Chicken',
    );

    test('parentsUnknown only when both breeds are missing', () {
      expect(kaido.parentsUnknown, isFalse);
      expect(kaido.copyWith(motherBreed: null).parentsUnknown, isTrue);
    });

    test('speciesLabel: typed kind for Other, species label otherwise', () {
      expect(kaido.speciesLabel, 'Dog');
      const Pet pip = Pet(
        id: 'p2',
        name: 'Pip',
        species: Species.other,
        otherSpecies: 'Guinea pig',
      );
      expect(pip.speciesLabel, 'Guinea pig');
    });

    test('speciesLabel falls back to "Other" when the kind is empty', () {
      const Pet old = Pet(id: 'p3', name: 'Q', species: Species.other);
      expect(old.speciesLabel, 'Other');
      const Pet blank = Pet(
        id: 'p4',
        name: 'Q',
        species: Species.other,
        otherSpecies: '',
      );
      expect(blank.speciesLabel, 'Other');
    });

    test('PetDraft.fromPet copies otherSpecies', () {
      const Pet pip = Pet(
        id: 'p2',
        name: 'Pip',
        species: Species.other,
        otherSpecies: 'Guinea pig',
      );
      expect(PetDraft.fromPet(pip).otherSpecies, 'Guinea pig');
    });

    test('toString never shows the name or health notes (15.7)', () {
      expect(kaido.toString(), isNot(contains('Kaido')));
      expect(kaido.toString(), isNot(contains('Chicken')));
      final PetDraft draft = PetDraft.fromPet(kaido);
      expect(draft.toString(), isNot(contains('Kaido')));
    });

    test('PetDraft.fromPet copies every form field', () {
      expect(
        PetDraft.fromPet(kaido),
        const PetDraft(
          name: 'Kaido',
          species: Species.dog,
          breed: 'Aspin',
          motherBreed: 'Shih Tzu',
          weightKg: 12.5,
          allergies: 'Chicken',
        ),
      );
    });
  });
}
