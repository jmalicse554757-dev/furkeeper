import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/record/record_repository.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/ui/records/record_form_viewmodel.dart';
import 'package:furkeeper/utils/result.dart';

import '../../helpers/fake_pet_photo_service.dart';

class _Spy extends RecordRepositoryFake {
  _Spy({super.records});

  RecordDraft? added;
  List<PreparedPhoto>? addedPhotos;
  RecordDraft? updated;
  RecordPhotoEdit? photoEdit;

  @override
  Future<Result<RecordWrite>> addRecord(
    Pet pet,
    RecordDraft draft, {
    List<PreparedPhoto> photos = const [],
  }) {
    added = draft;
    addedPhotos = photos;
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
    photoEdit = photos;
    return super.updateRecord(pet, record, draft, photos: photos);
  }
}

const String _dog = '🐶';
final DateTime _now = DateTime(2026, 11, 21, 9);

const Pet _kaido = Pet(id: 'p1', name: 'Kaido', species: Species.dog);
const Pet _kiwi = Pet(id: 'p2', name: 'Kiwi', species: Species.bird);

final PetRecord _saved = PetRecord(
  id: 'r1',
  petId: 'p1',
  type: RecordType.deworming,
  title: 'Deworming',
  dateGiven: DateTime(2026, 10, 1),
  nextDue: DateTime(2027, 1, 1),
  product: 'Drontal',
  notes: 'Ate well',
  remindD1: false,
);

void main() {
  late _Spy repo;
  late List<String> events;
  late FakePetPhotoService photos;

  RecordFormViewModel vm({
    Pet pet = _kaido,
    PetRecord? record,
    RecordType? type,
  }) {
    final RecordFormViewModel model = RecordFormViewModel(
      records: repo,
      photos: photos,
      pet: pet,
      record: record,
      initialType: type,
      now: () => _now,
    );
    addTearDown(model.dispose);
    return model;
  }

  setUp(() {
    repo = _Spy(records: [_saved]);
    events = [];
    photos = FakePetPhotoService(events);
  });

  group('new record', () {
    test('starts as a vaccine given today, next due in a year', () {
      final RecordFormViewModel m = vm();
      expect(m.type, RecordType.vaccine);
      expect(m.dateGiven, DateTime(2026, 11, 21));
      expect(m.nextDue, DateTime(2027, 11, 21));
      expect(m.suggestion!.text, 'Suggested: every year · ask your vet');
      expect(m.isDirty, isFalse);
    });

    test('a title from the link: only a preset label, never free text', () {
      RecordFormViewModel withTitle(String title) => RecordFormViewModel(
        records: repo,
        photos: photos,
        pet: _kaido,
        initialType: RecordType.vaccine,
        initialTitle: title,
        now: () => _now,
      );
      final RecordFormViewModel preset = withTitle('Anti-rabies');
      final RecordFormViewModel free = withTitle('My secret note');
      addTearDown(preset.dispose);
      addTearDown(free.dispose);
      expect(preset.title, 'Anti-rabies');
      expect(free.title, '');
    });

    test('a type from Pet details is used', () {
      expect(vm(type: RecordType.deworming).nextDue, DateTime(2027, 2, 21));
    });

    test('type and date follow the suggestion until next due is touched', () {
      final RecordFormViewModel m = vm();
      m.setType(RecordType.fleaTick);
      expect(m.nextDue, DateTime(2026, 12, 21));
      m.setDateGiven(DateTime(2026, 11, 1));
      expect(m.nextDue, DateTime(2026, 12, 1));
      m.setNextDue(DateTime(2027, 3, 3));
      m.setType(RecordType.heartworm);
      expect(m.nextDue, DateTime(2027, 3, 3));
    });

    test('no suggestion = no next due; weight has none at all', () {
      final RecordFormViewModel m = vm(pet: _kiwi);
      expect(m.nextDue, isNull);
      expect(m.suggestion, isNull);
      final RecordFormViewModel w = vm(type: RecordType.weight);
      expect(w.showsNextDue, isFalse);
      expect(w.nextDue, isNull);
    });

    test('fields per type', () {
      final RecordFormViewModel m = vm();
      expect(m.showsTitle, isTrue);
      expect(m.showsProduct, isTrue);
      m.setType(RecordType.deworming);
      expect(m.showsTitle, isFalse);
      m.setType(RecordType.medication);
      expect([m.showsTitle, m.showsProduct], [true, false]);
      m.setType(RecordType.weight);
      expect(m.isWeight, isTrue);
    });

    test('save: vaccine needs a name (error shows only after Save)', () async {
      final RecordFormViewModel m = vm();
      expect(m.titleError, isNull);
      await m.save.execute();
      expect(m.titleError, 'Please enter a name.');
      expect(m.saveError, isNull);
      expect(repo.added, isNull);
    });

    test('save: weight record needs a weight in range', () async {
      final RecordFormViewModel m = vm(type: RecordType.weight)
        ..setWeight('151');
      await m.save.execute();
      expect(m.weightError, isNotNull);
      m.setWeight('12,5');
      await m.save.execute();
      expect(repo.added!.weightKg, 12.5);
      expect(repo.added!.title, 'Weight');
      expect(repo.added!.nextDue, isNull);
    });

    test('BR-12: next due must be after date given', () async {
      final RecordFormViewModel m = vm(type: RecordType.deworming)
        ..setNextDue(DateTime(2026, 11, 21));
      await m.save.execute();
      expect(m.nextDueError, 'The next due date must be after the date given.');
    });

    test('a deworming draft: type label as title, trimmed texts', () async {
      final RecordFormViewModel m = vm(type: RecordType.deworming)
        ..setProduct('  Drontal ')
        ..setNotes('   ')
        ..setClinic(' Happy Paws ');
      await m.save.execute();
      final RecordDraft d = repo.added!;
      expect(d.title, 'Deworming');
      expect(d.product, 'Drontal');
      expect(d.notes, isNull);
      expect(d.clinicName, 'Happy Paws');
      expect([d.remindD3, d.remindD1, d.remindD0], [true, true, true]);
    });

    test('title: 30 emoji fit (60 units); an extra emoji is cut', () async {
      final RecordFormViewModel m = vm()..setTitle(_dog * 31);
      await m.save.execute();
      expect(repo.added!.title, _dog * 30);
    });

    test('product hidden for medication is not saved', () async {
      final RecordFormViewModel m = vm()
        ..setProduct('Rabisin')
        ..setType(RecordType.medication)
        ..setTitle('Amoxicillin');
      await m.save.execute();
      expect(repo.added!.product, isNull);
      expect(repo.added!.title, 'Amoxicillin');
    });

    test('photos: up to 3, passed to the repository', () async {
      final RecordFormViewModel m = vm(type: RecordType.deworming);
      for (int i = 0; i < 4; i++) {
        photos.next = PreparedPhoto('/tmp/$i.jpg');
        await m.pickPhoto.execute(PhotoSource.camera);
      }
      expect(m.photos, hasLength(3));
      expect(m.canAddPhoto, isFalse);
      expect(m.isDirty, isTrue);
      m.removePhoto(m.photos.first);
      expect(events, contains('discard /tmp/0.jpg'));
      await m.save.execute();
      expect(repo.addedPhotos!.map((p) => p.path), [
        '/tmp/1.jpg',
        '/tmp/2.jpg',
      ]);
    });

    test('a photo error shows its text', () async {
      photos.pickError = const PhotoException(PhotoError.cameraDenied);
      final RecordFormViewModel m = vm();
      await m.pickPhoto.execute(PhotoSource.camera);
      expect(m.photoError, PhotoError.cameraDenied.message);
    });

    test('a failed save shows the repository error', () async {
      repo.failNext = PetError.offline;
      final RecordFormViewModel m = vm(type: RecordType.deworming);
      await m.save.execute();
      expect(m.saveError, PetError.offline.message);
      expect(m.isDirty, isFalse); // nothing typed yet
    });

    test('dispose discards picked temp photos', () async {
      final RecordFormViewModel m = RecordFormViewModel(
        records: repo,
        photos: photos,
        pet: _kaido,
        now: () => _now,
      );
      photos.next = const PreparedPhoto('/tmp/x.jpg');
      await m.pickPhoto.execute(PhotoSource.gallery);
      m.dispose();
      expect(events, contains('discard /tmp/x.jpg'));
    });
  });

  group('edit record', () {
    test('starts from the record; not dirty; more details open', () async {
      repo.photoCount['r1'] = 2;
      final RecordFormViewModel m = vm(record: _saved);
      await Future<void>.delayed(Duration.zero);
      expect(m.isEdit, isTrue);
      expect(m.type, RecordType.deworming);
      expect(m.nextDue, DateTime(2027, 1, 1));
      expect(m.notes, 'Ate well');
      expect(m.moreOpen, isTrue);
      expect(m.photos, hasLength(2));
      expect(m.isDirty, isFalse);
    });

    test('changing the date keeps the saved next due', () {
      final RecordFormViewModel m = vm(record: _saved)
        ..setDateGiven(DateTime(2026, 10, 5));
      expect(m.nextDue, DateTime(2027, 1, 1));
    });

    test('save keeps reminders; photos untouched = no photo edit', () async {
      final RecordFormViewModel m = vm(record: _saved)..setProduct('Endogard');
      await m.save.execute();
      expect(repo.updated!.product, 'Endogard');
      expect(repo.updated!.remindD1, isFalse);
      expect(repo.photoEdit, isNull);
    });

    test('removing a saved photo sends keep without it', () async {
      repo.photoCount['r1'] = 2;
      final RecordFormViewModel m = vm(record: _saved);
      await Future<void>.delayed(Duration.zero);
      final File second = m.photos[1].file!;
      m.removePhoto(m.photos.first);
      expect(m.isDirty, isTrue);
      await m.save.execute();
      expect(repo.photoEdit!.keep.map((f) => f.path), [second.path]);
      expect(repo.photoEdit!.add, isEmpty);
    });

    test('memorial pet: save fails with the memorial text', () async {
      final RecordFormViewModel m = vm(
        pet: _kaido.copyWith(passedAway: true),
        record: _saved,
      )..setProduct('x');
      await m.save.execute();
      expect(m.saveError, PetError.passedAway.message);
    });
  });

  test('date picker ranges', () {
    final RecordFormViewModel m = vm();
    expect(m.dateGivenLast, DateTime(2026, 11, 21));
    expect(m.dateGivenFirst, DateTime(1986, 11, 21));
    expect(m.nextDueFirst, DateTime(2026, 11, 22));
    expect(m.nextDueLast, DateTime(2031, 11, 21));
  });
}
