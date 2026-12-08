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

final DateTime _today = DateTime(2033, 3, 10);

final Pet _bantay = Pet(
  id: 'p1',
  name: 'Bantay',
  species: Species.dog,
  createdAt: DateTime(2030, 1, 1),
);

PetRecord _r(String id, RecordType type, {bool suggested = false}) => PetRecord(
  id: id,
  petId: 'p1',
  type: type,
  title: '${type.label} $id',
  dateGiven: DateTime(2033, 1, 1),
  nextDue: DateTime(2033, 6, 1),
  suggested: suggested,
);

final List<PetRecord> _records = [
  _r('v1', RecordType.vaccine),
  _r('v2', RecordType.vaccine, suggested: true),
  _r('d1', RecordType.deworming),
  _r('f1', RecordType.fleaTick),
  _r('h1', RecordType.heartworm),
  _r('m1', RecordType.medication),
];

Future<PetDetailsViewModel> _vm(List<PetRecord> records) async {
  final PetRepositoryFake pets = PetRepositoryFake(pets: [_bantay]);
  final AuthRepositoryFake auth = AuthRepositoryFake(
    users: UserRepositoryFake(),
    signedIn: const AppUser(uid: 'u', email: 'u@example.com'),
  );
  final PetDeleteQueue queue = PetDeleteQueue(repository: pets, auth: auth);
  addTearDown(queue.dispose);
  final PetDetailsViewModel vm = PetDetailsViewModel(
    petId: 'p1',
    petRepository: pets,
    recordRepository: RecordRepositoryFake(records: records),
    deleteQueue: queue,
    now: () => _today,
  );
  addTearDown(vm.dispose);
  await Future<void>.delayed(Duration.zero);
  return vm;
}

Set<String> _care(PetDetailsViewModel vm) {
  final data = vm.tab(RecordTab.care);
  return {
    for (final row in [...data.current, ...data.earlier]) row.record.id,
  };
}

void main() {
  test(
    'All (default): every Care type, flea/tick and heartworm included',
    () async {
      final PetDetailsViewModel vm = await _vm(_records);
      expect(vm.careFilter, CareFilter.all);
      expect(_care(vm), {'v1', 'v2', 'd1', 'f1', 'h1'});
      expect(vm.fabType(RecordTab.care), isNull);
    },
  );

  test('Vaccines: vaccines only, Buddy suggestions included', () async {
    final PetDetailsViewModel vm = await _vm(_records);
    int notified = 0;
    vm.addListener(() => notified++);
    vm.setCareFilter(CareFilter.vaccines);
    expect(notified, 1);
    expect(_care(vm), {'v1', 'v2'});
    expect(vm.fabType(RecordTab.care), RecordType.vaccine);
  });

  test('Deworming: deworming only; other tabs never filtered', () async {
    final PetDetailsViewModel vm = await _vm(_records);
    vm.setCareFilter(CareFilter.deworming);
    expect(_care(vm), {'d1'});
    expect(vm.fabType(RecordTab.care), RecordType.deworming);
    expect(vm.tab(RecordTab.meds).current.map((r) => r.record.id), ['m1']);
  });

  test('empty filter → empty data; a new screen starts at All', () async {
    final PetDetailsViewModel vm = await _vm([_r('v1', RecordType.vaccine)]);
    vm.setCareFilter(CareFilter.deworming);
    expect(vm.tab(RecordTab.care).isEmpty, isTrue);
    final PetDetailsViewModel again = await _vm([_r('v1', RecordType.vaccine)]);
    expect(again.careFilter, CareFilter.all);
  });

  test('empty texts and Add labels', () {
    expect(CareFilter.vaccines.emptyText, 'No vaccine records yet');
    expect(CareFilter.deworming.emptyText, 'No deworming records yet');
    expect(CareFilter.vaccines.addLabel, 'Add vaccine');
    expect(CareFilter.all.addLabel, isNull);
  });
}
