import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/record/record_repository.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/ui/records/record_form_viewmodel.dart';
import 'package:furkeeper/utils/pet_validators.dart';
import 'package:furkeeper/utils/result.dart';

import '../../helpers/fake_pet_photo_service.dart';

// M4 edge cases for the Add / Edit record form.
//
// Already covered by record_form_viewmodel_test.dart, not repeated here: the
// starting type/date/next due, a preset title vs free text, type and date
// following the suggestion until next due is touched once, fields per type,
// the title and weight errors after Save, BR-12 once, texts and cuts, the
// 4-photo cap, a photo error, a failed save, dispose, edit defaults, the
// memorial error, and the picker ranges.

const Pet _kaido = Pet(id: 'p1', name: 'Kaido', species: Species.dog);
final DateTime _now = DateTime(2026, 11, 21, 9);

class _Spy extends RecordRepositoryFake {
  _Spy({super.records});

  RecordDraft? added;
  RecordDraft? updated;

  @override
  Future<Result<RecordWrite>> addRecord(
    Pet pet,
    RecordDraft draft, {
    List<PreparedPhoto> photos = const [],
  }) {
    added = draft;
    return super.addRecord(pet, draft, photos: photos);
  }

  @override
  Future<Result<RecordWrite>> updateRecord(
    Pet pet,
    PetRecord record,
    RecordDraft draft, {
    RecordPhotoEdit? photos,
  }) {
    updated = draft;
    return super.updateRecord(pet, record, draft, photos: photos);
  }
}

final PetRecord _allChipsOff = PetRecord(
  id: 'r2',
  petId: 'p1',
  type: RecordType.deworming,
  title: 'Deworming',
  dateGiven: DateTime(2026, 10, 1),
  nextDue: DateTime(2027, 1, 1),
  remindD3: false,
  remindD1: false,
  remindD0: false,
);

void main() {
  late _Spy repo;
  late FakePetPhotoService photos;

  RecordFormViewModel vm({
    Pet pet = _kaido,
    PetRecord? record,
    RecordType? type,
  }) => RecordFormViewModel(
    records: repo,
    photos: photos,
    pet: pet,
    record: record,
    initialType: type,
    now: () => _now,
  );

  setUp(() {
    repo = _Spy();
    photos = FakePetPhotoService([]);
  });

  group('the title from the link', () {
    RecordFormViewModel withTitle(String title, {RecordType? type}) =>
        RecordFormViewModel(
          records: repo,
          photos: photos,
          pet: _kaido,
          initialType: type,
          initialTitle: title,
          now: () => _now,
        );

    test('only an exact preset label is taken', () {
      final RecordFormViewModel ok = withTitle('5-in-1');
      final RecordFormViewModel lower = withTitle('anti-rabies');
      final RecordFormViewModel space = withTitle('Anti-rabies ');
      final RecordFormViewModel empty = withTitle('');
      addTearDown(ok.dispose);
      addTearDown(lower.dispose);
      addTearDown(space.dispose);
      addTearDown(empty.dispose);
      expect(ok.title, '5-in-1');
      expect(lower.title, '');
      expect(space.title, '');
      expect(empty.title, '');
    });

    test('a vaccine label on another type is ignored', () {
      final RecordFormViewModel m = withTitle(
        'Anti-rabies',
        type: RecordType.deworming,
      );
      addTearDown(m.dispose);
      expect(m.title, '');
    });

    test('a vet visit preset is taken too', () {
      final RecordFormViewModel m = withTitle(
        'Checkup',
        type: RecordType.vetVisit,
      );
      addTearDown(m.dispose);
      expect(m.title, 'Checkup');
      expect(m.titleSuggestions, ['Checkup', 'Sick visit', 'Grooming']);
    });
  });

  group('the suggested next due fills until the owner edits it', () {
    test('a core shot changes the suggestion and the next due', () {
      // A 16-week puppy: a core shot gets the 6-month booster, a plain
      // vaccine the yearly gap.
      final Pet puppy = _kaido.copyWith(birthday: DateTime(2026, 8, 1));
      final RecordFormViewModel m = vm(pet: puppy);
      expect(m.nextDue, DateTime(2027, 11, 21));
      m.setTitle('5-in-1');
      expect(m.nextDue, DateTime(2027, 2, 1));
      expect(m.nextDue, m.suggestion!.nextDue(m.dateGiven));
    });

    test('after an edit, changing the type or the date never overwrites', () {
      final RecordFormViewModel m = vm()..setNextDue(DateTime(2027, 3, 3));
      m
        ..setType(RecordType.heartworm)
        ..setDateGiven(DateTime(2026, 10, 1))
        ..setDateGiven(DateTime(2026, 9, 1));
      expect(m.nextDue, DateTime(2027, 3, 3));
    });

    test('clearing next due (the owner did it) also stops the filling', () {
      final RecordFormViewModel m = vm()..setNextDue(null);
      m
        ..setType(RecordType.fleaTick)
        ..setDateGiven(DateTime(2026, 10, 1));
      expect(m.nextDue, isNull);
      expect(m.suggestion, isNotNull, reason: 'a hint can still show');
    });

    test('the form is not dirty after its own suggestion changes', () {
      final RecordFormViewModel m = vm();
      expect(m.isDirty, isFalse);
      m
        ..setType(RecordType.deworming)
        ..setDateGiven(DateTime(2026, 11, 1));
      expect(m.isDirty, isTrue, reason: 'the owner changed a field');
    });
  });

  group('next due and date given checks', () {
    test('next due on the same day is refused', () async {
      final RecordFormViewModel m = vm(type: RecordType.deworming)
        ..setNextDue(DateTime(2026, 11, 21));
      await m.save.execute();
      expect(m.nextDueError, 'The next due date must be after the date given.');
      expect(repo.added, isNull);
    });

    test('next due one day after is fine; a day before is refused', () async {
      final RecordFormViewModel ok = vm(type: RecordType.deworming)
        ..setNextDue(DateTime(2026, 11, 22));
      await ok.save.execute();
      expect(ok.nextDueError, isNull);
      expect(repo.added!.nextDue, DateTime(2026, 11, 22));

      final _Spy second = _Spy();
      final RecordFormViewModel before = RecordFormViewModel(
        records: second,
        photos: photos,
        pet: _kaido,
        initialType: RecordType.deworming,
        now: () => _now,
      )..setNextDue(DateTime(2026, 11, 20));
      addTearDown(before.dispose);
      await before.save.execute();
      expect(before.nextDueError, isNotNull);
      expect(second.added, isNull);
    });

    test('a date given in the future is refused, today is fine', () async {
      final RecordFormViewModel m = vm(type: RecordType.deworming)
        ..setDateGiven(DateTime(2026, 11, 22));
      await m.save.execute();
      expect(m.dateGivenError, "The date given can't be in the future.");
      expect(repo.added, isNull);

      m.setDateGiven(DateTime(2026, 11, 21, 23, 59));
      await m.save.execute();
      expect(m.dateGivenError, isNull, reason: 'date only: today');
      expect(repo.added!.dateGiven, DateTime(2026, 11, 21));
    });

    test('a future date given with a next due after it still fails', () async {
      final RecordFormViewModel m = vm(type: RecordType.deworming)
        ..setDateGiven(DateTime(2026, 12, 1))
        ..setNextDue(DateTime(2027, 1, 1));
      await m.save.execute();
      expect(m.dateGivenError, isNotNull);
      expect(m.nextDueError, isNull);
    });
  });

  group('weight limits (0.05 to 150 kg)', () {
    Future<String?> saved(String weight) async {
      final _Spy r = _Spy();
      final RecordFormViewModel m = RecordFormViewModel(
        records: r,
        photos: photos,
        pet: _kaido,
        initialType: RecordType.weight,
        now: () => _now,
      )..setWeight(weight);
      addTearDown(m.dispose);
      await m.save.execute();
      if (r.added == null) return m.weightError;
      return null;
    }

    test('0.05 and 150 are saved', () async {
      expect(await saved('0.05'), isNull);
      expect(await saved('150'), isNull);
      expect(await saved('0,05'), isNull, reason: 'comma decimals');
    });

    test('0.049 and 150.01 are refused', () async {
      expect(await saved('0.049'), PetValidators.weightMessage);
      expect(await saved('150.01'), PetValidators.weightMessage);
    });
  });

  group('photos and chips', () {
    test('after removing one, a new photo fits again', () async {
      final RecordFormViewModel m = vm(type: RecordType.deworming);
      for (int i = 0; i < 3; i++) {
        photos.next = PreparedPhoto('/tmp/$i.jpg');
        await m.pickPhoto.execute(PhotoSource.camera);
      }
      expect(m.canAddPhoto, isFalse);
      m.removePhoto(m.photos.first);
      expect(m.canAddPhoto, isTrue);
      photos.next = const PreparedPhoto('/tmp/3.jpg');
      await m.pickPhoto.execute(PhotoSource.gallery);
      expect(m.photos, hasLength(3));
    });

    test('a cancelled pick adds nothing and shows no error', () async {
      final RecordFormViewModel m = vm(type: RecordType.deworming);
      photos.next = null;
      await m.pickPhoto.execute(PhotoSource.camera);
      expect(m.photos, isEmpty);
      expect(m.photoError, isNull);
    });

    test('all three reminder chips off are kept on an edited record', () async {
      final _Spy r = _Spy(records: [_allChipsOff]);
      final RecordFormViewModel m = RecordFormViewModel(
        records: r,
        photos: photos,
        pet: _kaido,
        record: _allChipsOff,
        now: () => _now,
      )..setProduct('x');
      addTearDown(m.dispose);
      await m.save.execute();
      expect(r.updated!.remindD3, isFalse);
      expect(r.updated!.remindD1, isFalse);
      expect(r.updated!.remindD0, isFalse);
    });
  });
}
