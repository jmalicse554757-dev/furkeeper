import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/sex.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/ui/pets/pet_form_viewmodel.dart';
import 'package:furkeeper/utils/pet_validators.dart';
import 'package:furkeeper/utils/result.dart';

import '../../helpers/fake_pet_photo_service.dart';

/// Records what the form sends to the repository.
class _SpyRepository extends PetRepositoryFake {
  _SpyRepository({super.pets});

  PetDraft? added;
  PreparedPhoto? addedPhoto;
  PetDraft? updated;
  PhotoChange? photoChange;

  @override
  Future<Result<PetWrite>> addPet(PetDraft draft, {PreparedPhoto? photo}) {
    added = draft;
    addedPhoto = photo;
    return super.addPet(draft, photo: photo);
  }

  @override
  Future<Result<PetWrite>> updatePet(
    Pet pet,
    PetDraft draft, {
    PhotoChange photo = const PhotoKeep(),
  }) {
    updated = draft;
    photoChange = photo;
    return super.updatePet(pet, draft, photo: photo);
  }
}

const String _dog = '🐶';

final Pet _kaido = Pet(
  id: 'p1',
  name: 'Kaido',
  species: Species.dog,
  breed: 'Aspin',
  motherBreed: 'Shih Tzu',
  fatherBreed: 'Aspin',
  sex: Sex.male,
  birthday: DateTime(2023, 3, 14),
  weightKg: 12,
  allergies: 'Chicken',
  createdAt: DateTime(2026, 1, 1),
);

class _Setup {
  _Setup({
    PetFormMode mode = PetFormMode.add,
    Pet? pet,
    List<Pet>? pets,
    bool withPhoto = false,
  }) {
    repo = _SpyRepository(pets: pets ?? [?pet]);
    if (withPhoto && pet != null) repo.withPhoto.add(pet.id);
    vm = PetFormViewModel(
      petRepository: repo,
      photos: photos,
      mode: mode,
      pet: pet,
      now: () => DateTime(2026, 11, 16, 7), // 7 AM
    );
    addTearDown(() {
      if (!disposed) vm.dispose();
    });
  }

  final List<String> events = [];
  late final FakePetPhotoService photos = FakePetPhotoService(events);
  late final _SpyRepository repo;
  late final PetFormViewModel vm;
  bool disposed = false;

  void dispose() {
    disposed = true;
    vm.dispose();
  }
}

Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  group('Save is enabled with a name and a species (spec 5)', () {
    test('no species is selected at start', () {
      final _Setup s = _Setup();
      expect(s.vm.species, isNull);
      expect(s.vm.canSave, isFalse);
    });

    test('name only, species only, both', () {
      final _Setup s = _Setup();
      s.vm.setName('Kaido');
      expect(s.vm.canSave, isFalse);
      s.vm
        ..setName('  ')
        ..setSpecies(Species.dog);
      expect(s.vm.canSave, isFalse);
      s.vm.setName('Kaido');
      expect(s.vm.canSave, isTrue);
    });
  });

  group('field errors show after the first Save', () {
    test(
      'weight: "12,5" is 12.5; a bad value shows the planner text',
      () async {
        final _Setup s = _Setup();
        s.vm
          ..setName('Kaido')
          ..setSpecies(Species.dog)
          ..setWeight('151');
        expect(s.vm.weightError, isNull); // not yet

        await s.vm.save.execute();

        expect(s.vm.weightError, 'Enter a weight from 0.05 to 150 kg.');
        expect(s.repo.added, isNull);
        expect(s.vm.saveError, isNull); // field errors only

        s.vm.setWeight(' 12,5 ');
        await s.vm.save.execute();
        expect(s.repo.added!.weightKg, 12.5);
      },
    );

    test('a future birthday is an error; today at 7 AM is fine', () async {
      final _Setup s = _Setup();
      s.vm
        ..setName('Kaido')
        ..setSpecies(Species.dog)
        ..setBirthday(DateTime(2026, 11, 17));
      await s.vm.save.execute();
      expect(s.vm.birthdayError, "Birthday can't be in the future.");

      s.vm.setBirthday(DateTime(2026, 11, 16));
      await s.vm.save.execute();
      expect(s.vm.birthdayError, isNull);
      expect(s.repo.added!.birthday, DateTime(2026, 11, 16));
    });

    test('birthday picker: today back to 40 years; opens ~2 years back', () {
      final _Setup s = _Setup();
      expect(s.vm.birthdayLastDate, DateTime(2026, 11, 16));
      expect(s.vm.birthdayFirstDate, DateTime(1986, 11, 16));
      // No birthday yet: the picker opens two years before today.
      expect(s.vm.birthdayInitialDate, DateTime(2024, 11, 16));
      s.vm.setBirthday(DateTime(2024, 8, 12));
      expect(s.vm.birthdayInitialDate, DateTime(2024, 8, 12));
    });
  });

  group('add', () {
    test('the draft: trimmed, limits, empty → null, allergies saved', () async {
      final _Setup s = _Setup();
      s.vm
        ..setName('  ${_dog * 16} ')
        ..setSpecies(Species.dog)
        ..setBreed('  ')
        ..setMotherBreed('b' * 60)
        ..setFatherBreed('Aspin ')
        ..setSex(Sex.female)
        ..setAllergies('  Dust ');
      await s.vm.save.execute();

      expect(
        s.repo.added,
        PetDraft(
          name: _dog * 15,
          species: Species.dog,
          motherBreed: 'b' * PetLimits.breed,
          fatherBreed: 'Aspin',
          sex: Sex.female,
          allergies: 'Dust',
        ),
      );
      expect(s.vm.save.completed, isTrue);
    });

    test('Other needs a kind; it is saved trimmed and clears on switch', () async {
      final _Setup s = _Setup();
      s.vm
        ..setName('Pip')
        ..setSpecies(Species.other);
      // Required: no kind yet, so Save stays off.
      expect(s.vm.canSave, isFalse);

      s.vm.setOtherSpecies('  Guinea pig ');
      expect(s.vm.canSave, isTrue);
      await s.vm.save.execute();
      expect(s.repo.added!.species, Species.other);
      expect(s.repo.added!.otherSpecies, 'Guinea pig');
    });

    test('an error shows after Save when Other has no kind', () async {
      final _Setup s = _Setup();
      s.vm
        ..setName('Pip')
        ..setSpecies(Species.other);
      await s.vm.save.execute();
      expect(s.vm.otherSpeciesError, 'Please say what kind of pet.');
      expect(s.repo.added, isNull);
    });

    test('switching away from Other clears the kind', () async {
      final _Setup s = _Setup();
      s.vm
        ..setName('Pip')
        ..setSpecies(Species.other)
        ..setOtherSpecies('Guinea pig')
        ..setSpecies(Species.dog);
      expect(s.vm.otherSpecies, '');
      await s.vm.save.execute();
      expect(s.repo.added!.otherSpecies, isNull);
    });

    test('"Not sure" leaves both parents out', () async {
      final _Setup s = _Setup();
      s.vm
        ..setName('Muning')
        ..setSpecies(Species.cat)
        ..setMotherBreed('Persian')
        ..setFatherBreed('Puspin')
        ..setParentsNotSure(true);
      await s.vm.save.execute();

      expect(s.repo.added!.motherBreed, isNull);
      expect(s.repo.added!.fatherBreed, isNull);
    });

    test('a picked photo is passed; picking again drops the first', () async {
      final _Setup s = _Setup();
      s.photos.next = const PreparedPhoto('/tmp/1.jpg');
      await s.vm.pickPhoto.execute(PhotoSource.gallery);
      s.photos.next = const PreparedPhoto('/tmp/2.jpg');
      await s.vm.pickPhoto.execute(PhotoSource.camera);

      expect(s.events, contains('discard /tmp/1.jpg'));
      expect(s.vm.photoFile!.path, '/tmp/2.jpg');

      s.vm
        ..setName('Kaido')
        ..setSpecies(Species.dog);
      await s.vm.save.execute();
      expect(s.repo.addedPhoto!.path, '/tmp/2.jpg');
    });

    test('a cancelled pick changes nothing', () async {
      final _Setup s = _Setup();
      await s.vm.pickPhoto.execute(PhotoSource.gallery);
      expect(s.vm.hasPhoto, isFalse);
      expect(s.vm.isDirty, isFalse);
    });

    test('a photo error shows its text', () async {
      final _Setup s = _Setup();
      s.photos.pickError = const PhotoException(PhotoError.tooLarge);
      await s.vm.pickPhoto.execute(PhotoSource.gallery);
      expect(s.vm.photoError, PhotoError.tooLarge.message);
    });

    test('repository errors show their text (limit, timeout)', () async {
      final _Setup s = _Setup();
      s.vm
        ..setName('Kaido')
        ..setSpecies(Species.dog);

      s.repo.failNext = PetError.limitReached;
      await s.vm.save.execute();
      expect(s.vm.saveError, 'You can have up to 20 pets, including pets in the memorial.');

      s.repo.failNext = PetError.timeout;
      await s.vm.save.execute();
      expect(
        s.vm.saveError,
        'This is taking too long. Check your connection and try again.',
      );
    });

    test('pendingSync comes back in the result', () async {
      final _Setup s = _Setup();
      s.repo.pendingSync = true;
      s.vm
        ..setName('Kaido')
        ..setSpecies(Species.dog);
      await s.vm.save.execute();

      final PetWrite write = (s.vm.save.result! as Ok<PetWrite>).value;
      expect(write.pendingSync, isTrue);
    });

    test('Save is blocked while saving (no double taps)', () async {
      final _Setup s = _Setup();
      s.repo.gate = Completer<void>();
      s.vm
        ..setName('Kaido')
        ..setSpecies(Species.dog);

      unawaited(s.vm.save.execute());
      await _settle();
      expect(s.vm.save.running, isTrue);
      expect(s.vm.canSave, isFalse);
      unawaited(s.vm.save.execute()); // ignored while running

      s.repo.gate!.complete();
      await _settle();
      expect(s.repo.calls['addPet'], 1);
    });
  });

  group('dirty check ("Discard changes?")', () {
    test('clean at start; any change makes it dirty', () {
      final _Setup s = _Setup();
      expect(s.vm.isDirty, isFalse);
      s.vm.setBreed('Aspin');
      expect(s.vm.isDirty, isTrue);
      s.vm.setBreed('');
      expect(s.vm.isDirty, isFalse);
    });

    test(
      'a picked photo makes it dirty; discard drops the temp file',
      () async {
        final _Setup s = _Setup();
        s.photos.next = const PreparedPhoto('/tmp/1.jpg');
        await s.vm.pickPhoto.execute(PhotoSource.gallery);
        expect(s.vm.isDirty, isTrue);

        await s.vm.discardChanges();
        expect(s.events, contains('discard /tmp/1.jpg'));
      },
    );

    test('not dirty after a successful save', () async {
      final _Setup s = _Setup();
      s.vm
        ..setName('Kaido')
        ..setSpecies(Species.dog);
      await s.vm.save.execute();
      expect(s.vm.isDirty, isFalse);
    });

    test('closing the form drops an unsaved temp photo', () async {
      final _Setup s = _Setup();
      s.photos.next = const PreparedPhoto('/tmp/1.jpg');
      await s.vm.pickPhoto.execute(PhotoSource.gallery);

      s.dispose();
      await _settle();
      expect(s.events, contains('discard /tmp/1.jpg'));
    });
  });

  group('edit', () {
    test('starts with the pet; clean until something changes', () {
      final _Setup s = _Setup(mode: PetFormMode.edit, pet: _kaido);
      expect(s.vm.name, 'Kaido');
      expect(s.vm.species, Species.dog);
      expect(s.vm.weight, '12');
      expect(s.vm.allergies, 'Chicken');
      expect(s.vm.parentsNotSure, isFalse);
      expect(s.vm.isDirty, isFalse);
      expect(s.vm.canSave, isTrue);
    });

    test('a pet without parents starts on "Not sure"', () {
      final _Setup s = _Setup(
        mode: PetFormMode.edit,
        pet: _kaido.copyWith(motherBreed: null, fatherBreed: null),
      );
      expect(s.vm.parentsNotSure, isTrue);
    });

    test('a cleared field is sent as null; allergies are saved', () async {
      final _Setup s = _Setup(mode: PetFormMode.edit, pet: _kaido);
      s.vm
        ..setBreed('')
        ..setWeight('13.5')
        ..setAllergies('  Chicken, beef ');
      await s.vm.save.execute();

      expect(s.repo.updated!.breed, isNull);
      expect(s.repo.updated!.weightKg, 13.5);
      expect(s.repo.updated!.allergies, 'Chicken, beef');
      expect(s.repo.photoChange, isA<PhotoKeep>());
    });

    test('replace and remove photo', () async {
      final _Setup s = _Setup(
        mode: PetFormMode.edit,
        pet: _kaido,
        withPhoto: true,
      );
      await _settle(); // loads the current photo
      expect(s.vm.hasPhoto, isTrue);

      s.photos.next = const PreparedPhoto('/tmp/new.jpg');
      await s.vm.pickPhoto.execute(PhotoSource.camera);
      await s.vm.save.execute();
      expect((s.repo.photoChange! as PhotoReplace).photo.path, '/tmp/new.jpg');
    });

    test('after replacing the photo, the old cached image is stale', () async {
      final _Setup s = _Setup(
        mode: PetFormMode.edit,
        pet: _kaido,
        withPhoto: true,
      );
      await _settle();
      expect(s.vm.staleImage, isNull);

      s.photos.next = const PreparedPhoto('/tmp/new.jpg');
      await s.vm.pickPhoto.execute(PhotoSource.gallery);
      await s.vm.save.execute();

      expect(s.vm.staleImage!.path, 'pets/p1.jpg');
    });

    test('a save without a photo change leaves the cache alone', () async {
      final _Setup s = _Setup(
        mode: PetFormMode.edit,
        pet: _kaido,
        withPhoto: true,
      );
      await _settle();
      s.vm.setWeight('13');
      await s.vm.save.execute();
      expect(s.vm.staleImage, isNull);
    });

    test('remove photo sends PhotoRemove', () async {
      final _Setup s = _Setup(
        mode: PetFormMode.edit,
        pet: _kaido,
        withPhoto: true,
      );
      await _settle();

      s.vm.removePhoto();
      expect(s.vm.hasPhoto, isFalse);
      expect(s.vm.isDirty, isTrue);
      await s.vm.save.execute();
      expect(s.repo.photoChange, isA<PhotoRemove>());
    });
  });
}
