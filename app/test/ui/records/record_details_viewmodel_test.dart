import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/ui/records/record_details_viewmodel.dart';
import 'package:furkeeper/utils/care_status.dart';

final Pet _bantay = Pet(
  id: 'Pet1aaaaaaaaaaaaaaaa',
  name: 'Bantay',
  species: Species.dog,
  breed: 'Aspin',
  createdAt: DateTime(2026, 1, 1),
);

final DateTime _today = DateTime(2026, 11, 21);

PetRecord _rabies({DateTime? due, String id = 'Rec1aaaaaaaaaaaaaaaa'}) =>
    PetRecord(
      id: id,
      petId: _bantay.id,
      type: RecordType.vaccine,
      title: 'Anti-rabies',
      dateGiven: DateTime(2026, 10, 21),
      nextDue: due ?? DateTime(2027, 10, 21),
      product: 'Rabisin',
      lotNo: 'L-2291',
      clinicName: 'Sample Animal Hospital',
      vetName: 'Dr. A. Santos',
      weightKg: 14.2,
      remindD1: false,
      updatedAt: DateTime(2026, 10, 21),
    );

void main() {
  group('RecordDetailsViewModel', () {
    late PetRepositoryFake pets;
    late RecordRepositoryFake records;

    RecordDetailsViewModel vm(String recordId) {
      final RecordDetailsViewModel m = RecordDetailsViewModel(
        petId: _bantay.id,
        recordId: recordId,
        pets: pets,
        records: records,
        now: () => _today,
      );
      addTearDown(m.dispose);
      return m;
    }

    setUp(() {
      pets = PetRepositoryFake(pets: [_bantay]);
      records = RecordRepositoryFake(records: [_rabies()]);
    });

    test('loading, then the record with its status and photos', () async {
      records.photoCount[_rabies().id] = 2;
      final RecordDetailsViewModel m = vm(_rabies().id);
      expect(m.loading, isTrue);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(m.loading, isFalse);
      expect(m.record!.title, 'Anti-rabies');
      expect(m.status, CareStatus.upcoming);
      expect(m.showsReminders, isTrue);
      expect(m.photos, hasLength(2));
      expect(m.remindOn(RemindWhen.d1), isFalse);
    });

    test('toggling a reminder updates the record', () async {
      final RecordDetailsViewModel m = vm(_rabies().id);
      await Future<void>.delayed(Duration.zero);
      await m.toggleRemind.execute(RemindWhen.d1);
      await Future<void>.delayed(Duration.zero);
      expect(records.records.single.remindD1, isTrue);
      expect(m.remindOn(RemindWhen.d1), isTrue);
    });

    test('a replaced record is done; no reminders', () async {
      records.replaceAll([
        _rabies(),
        _rabies(id: 'newer').copyWith(dateGiven: DateTime(2026, 11, 1)),
      ]);
      final RecordDetailsViewModel m = vm(_rabies().id);
      await Future<void>.delayed(Duration.zero);
      expect(m.status, CareStatus.done);
      expect(m.showsReminders, isFalse);
    });

    test('unknown record → gone; read error → error', () async {
      final RecordDetailsViewModel m = vm('nope');
      await Future<void>.delayed(Duration.zero);
      expect(m.gone, isTrue);
      records.setState(const RecordsFailed(PetException(PetError.notAllowed)));
      await Future<void>.delayed(Duration.zero);
      expect(m.error!.error, PetError.notAllowed);
      expect(m.gone, isFalse);
    });

    test('memorial pet: read-only, no reminders', () async {
      pets.setState(PetsReady([_bantay.copyWith(passedAway: true)]));
      final RecordDetailsViewModel m = vm(_rabies().id);
      await Future<void>.delayed(Duration.zero);
      expect(m.readOnly, isTrue);
      expect(m.showsReminders, isFalse);
    });

    test('a failed delete shows the error', () async {
      final RecordDetailsViewModel m = vm(_rabies().id);
      await Future<void>.delayed(Duration.zero);
      records.failNext = PetError.offline;
      await m.delete.execute();
      expect(m.actionError, PetError.offline.message);
    });
  });
}
