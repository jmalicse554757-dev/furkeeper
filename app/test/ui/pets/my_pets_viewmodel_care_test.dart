import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/pets/my_pets_viewmodel.dart';
import 'package:furkeeper/ui/pets/pet_delete_queue.dart';
import 'package:furkeeper/utils/care_status.dart';

import '../../helpers/fake_session.dart';

final Pet _bantay = Pet(
  id: 'Pet1aaaaaaaaaaaaaaaa',
  name: 'Bantay',
  species: Species.dog,
  createdAt: DateTime(2026, 1, 1),
);
final Pet _mingming = Pet(
  id: 'Pet2bbbbbbbbbbbbbbbb',
  name: 'Mingming',
  species: Species.cat,
  createdAt: DateTime(2026, 2, 1),
);
final Pet _muning = Pet(
  id: 'Pet3cccccccccccccccc',
  name: 'Muning',
  species: Species.cat,
  passedAway: true,
  createdAt: DateTime(2025, 1, 1),
);

PetRecord _r(
  String id,
  Pet pet, {
  RecordType type = RecordType.deworming,
  String? title,
  required DateTime given,
  DateTime? due,
}) => PetRecord(
  id: id,
  petId: pet.id,
  type: type,
  title: title ?? type.label,
  dateGiven: given,
  nextDue: due,
);

/// Prototype v2 page 6, relative to [today].
List<PetRecord> _sample(DateTime today) {
  DateTime d(int days) => today.add(Duration(days: days));
  return [
    _r(
      'hw',
      _bantay,
      type: RecordType.heartworm,
      title: 'Heartworm prevention',
      given: d(-60),
      due: d(-28),
    ),
    _r('dw', _bantay, given: d(-80), due: d(4)),
    _r(
      'rab',
      _bantay,
      type: RecordType.vaccine,
      title: 'Anti-rabies',
      given: d(-90),
      due: d(270),
    ),
    _r('flea', _mingming, type: RecordType.fleaTick, given: d(-10), due: d(20)),
    // A memorial pet's overdue record never shows.
    _r('old', _muning, given: d(-400), due: d(-300)),
  ];
}

void main() {
  final DateTime today = DateTime(2026, 11, 21);

  group('MyPetsViewModel care', () {
    test('chip and "n needs care this week"', () async {
      final PetRepositoryFake pets = PetRepositoryFake(
        pets: [_bantay, _mingming, _muning],
      );
      final RecordRepositoryFake records = RecordRepositoryFake(
        records: [
          ..._sample(today),
          _r(
            'mrab',
            _mingming,
            type: RecordType.vaccine,
            title: 'Anti-rabies',
            given: today.subtract(const Duration(days: 10)),
            due: today.add(const Duration(days: 355)),
          ),
        ],
      );
      final PetDeleteQueue queue = PetDeleteQueue(
        repository: pets,
        auth: AuthRepositoryFake(users: UserRepositoryFake()),
      );
      final MyPetsViewModel vm = MyPetsViewModel(
        petRepository: pets,
        recordRepository: records,
        deleteQueue: queue,
        session: FakeSession(hasProfile: true),
        now: () => today,
      );
      addTearDown(() {
        vm.dispose();
        queue.dispose();
      });
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(vm.countText, '3 pets · 1 needs care this week');
      expect(vm.chipFor(_bantay), 'Heartworm prevention overdue');
      expect(vm.chipStatus(_bantay), CareStatus.overdue);
      expect(vm.chipFor(_mingming), isNull); // All up to date
      expect(vm.showsChip(_muning), isFalse);
    });
  });
}
