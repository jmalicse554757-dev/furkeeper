import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/pets/pet_delete_queue.dart';
import 'package:furkeeper/ui/pets/pet_details_viewmodel.dart';
import 'package:furkeeper/utils/care_status.dart';

final Pet _bantay = Pet(
  id: 'Pet1aaaaaaaaaaaaaaaa',
  name: 'Bantay',
  species: Species.dog,
  breed: 'Aspin',
  weightKg: 12,
  createdAt: DateTime(2026, 1, 1),
);

final DateTime _today = DateTime(2026, 11, 21);

PetRecord _r(
  String id, {
  RecordType type = RecordType.deworming,
  String? title,
  required DateTime given,
  DateTime? due,
  double? kg,
}) => PetRecord(
  id: id,
  petId: _bantay.id,
  type: type,
  title: title ?? type.label,
  dateGiven: given,
  nextDue: due,
  weightKg: kg,
);

/// Like the prototype: heartworm overdue, deworming due soon, two vaccines
/// up to date, plus older and other-tab records.
List<PetRecord> _sample(DateTime today) => [
  _r(
    'hw',
    type: RecordType.heartworm,
    title: 'Heartworm prevention',
    given: today.subtract(const Duration(days: 60)),
    due: today.subtract(const Duration(days: 28)),
  ),
  _r(
    'dw',
    given: today.subtract(const Duration(days: 80)),
    due: today.add(const Duration(days: 4)),
  ),
  _r(
    'dw-old',
    given: today.subtract(const Duration(days: 170)),
    due: today.subtract(const Duration(days: 80)),
  ),
  _r(
    'rab',
    type: RecordType.vaccine,
    title: 'Anti-rabies vaccine',
    given: today.subtract(const Duration(days: 90)),
    due: today.add(const Duration(days: 270)),
  ),
  _r(
    '5in1',
    type: RecordType.vaccine,
    title: '5-in-1 vaccine',
    given: today.subtract(const Duration(days: 80)),
    due: today.add(const Duration(days: 285)),
  ),
  _r(
    'med',
    type: RecordType.medication,
    title: 'Amoxicillin',
    given: today.subtract(const Duration(days: 3)),
  ),
  _r(
    'visit',
    type: RecordType.vetVisit,
    title: 'Checkup',
    given: today.subtract(const Duration(days: 10)),
    kg: 13.1,
  ),
  _r(
    'w1',
    type: RecordType.weight,
    given: today.subtract(const Duration(days: 100)),
    kg: 12.4,
  ),
];

void main() {
  group('PetDetailsViewModel records', () {
    late RecordRepositoryFake records;

    Future<PetDetailsViewModel> make({Pet? pet}) async {
      final PetRepositoryFake pets = PetRepositoryFake(pets: [pet ?? _bantay]);
      final AuthRepositoryFake auth = AuthRepositoryFake(
        users: UserRepositoryFake(),
        signedIn: const AppUser(uid: 'u', email: 'u@example.com'),
      );
      final PetDeleteQueue queue = PetDeleteQueue(repository: pets, auth: auth);
      addTearDown(queue.dispose);
      final PetDetailsViewModel vm = PetDetailsViewModel(
        petId: _bantay.id,
        petRepository: pets,
        recordRepository: records,
        deleteQueue: queue,
        now: () => _today,
      );
      addTearDown(vm.dispose);
      await Future<void>.delayed(Duration.zero);
      return vm;
    }

    setUp(() => records = RecordRepositoryFake(records: _sample(_today)));

    test('Care: latest per item by urgency; older under Earlier', () async {
      final PetDetailsViewModel vm = await make();
      final RecordTabData care = vm.tab(RecordTab.care);
      expect(care.current.map((r) => r.record.id), ['hw', 'dw', 'rab', '5in1']);
      expect(care.current.map((r) => r.status), [
        CareStatus.overdue,
        CareStatus.dueSoon,
        CareStatus.upcoming,
        CareStatus.upcoming,
      ]);
      expect(care.earlier.single.record.id, 'dw-old');
      expect(care.earlier.single.status, CareStatus.done);
      expect(vm.needsRabies, isFalse);
    });

    test('Up to date: 3 of 4 open records not overdue = 75%', () async {
      expect((await make()).upToDate, 75);
    });

    test('Meds, Visits, Weight', () async {
      final PetDetailsViewModel vm = await make();
      expect(vm.tab(RecordTab.meds).current.single.record.id, 'med');
      expect(vm.tab(RecordTab.visits).current.single.record.id, 'visit');
      expect(vm.weightEntries.map((r) => r.id), ['visit', 'w1']);
      expect(vm.weightPoints.map((p) => p.kg), [12.4, 13.1]);
      expect(vm.latestWeight, 13.1);
    });

    test('no records: BR-15 prompt, weight from the pet, "—"', () async {
      records = RecordRepositoryFake();
      final PetDetailsViewModel vm = await make();
      expect(vm.needsRabies, isTrue);
      expect(vm.latestWeight, 12);
      expect(vm.upToDate, isNull);
    });

    test('memorial: no care items, no %', () async {
      final PetDetailsViewModel vm = await make(
        pet: _bantay.copyWith(passedAway: true),
      );
      expect(vm.needsRabies, isFalse);
      expect(vm.upToDate, isNull);
      expect(vm.tab(RecordTab.care).current, hasLength(4)); // still listed
    });

    test('FAB type per tab', () async {
      final PetDetailsViewModel vm = await make();
      expect(vm.fabType(RecordTab.care), isNull);
      expect(vm.fabType(RecordTab.meds), RecordType.medication);
      expect(vm.fabType(RecordTab.visits), RecordType.vetVisit);
      expect(vm.fabType(RecordTab.weight), RecordType.weight);
      expect(vm.fabType(null), isNull);
    });
  });
}
