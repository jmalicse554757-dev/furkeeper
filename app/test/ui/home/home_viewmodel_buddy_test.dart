import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/home/home_viewmodel.dart';
import 'package:furkeeper/ui/pets/pet_delete_queue.dart';
import 'package:furkeeper/utils/buddy_mood.dart';

import '../../helpers/fake_session.dart';

final Pet _bantay = Pet(
  id: 'Pet1aaaaaaaaaaaaaaaa',
  name: 'Bantay',
  species: Species.dog,
  createdAt: DateTime(2026, 1, 1),
);

/// Bantay's anti-rabies is up to date, so there's no BR-15 prompt.
final PetRecord _rabies = PetRecord(
  id: 'rab',
  petId: _bantay.id,
  type: RecordType.vaccine,
  title: 'Anti-rabies',
  dateGiven: DateTime(2026, 6, 1),
  nextDue: DateTime(2027, 6, 1),
);

PetRecord _dw(String id, {required DateTime due}) => PetRecord(
  id: id,
  petId: _bantay.id,
  type: RecordType.deworming,
  title: 'Deworming',
  dateGiven: DateTime(2026, 8, 1),
  nextDue: due,
);

void main() {
  late DateTime now;
  late FakeSession session;

  Future<HomeViewModel> make(List<PetRecord> records) async {
    final PetRepositoryFake pets = PetRepositoryFake(pets: [_bantay]);
    final PetDeleteQueue queue = PetDeleteQueue(
      repository: pets,
      auth: AuthRepositoryFake(
        users: UserRepositoryFake(),
        signedIn: const AppUser(uid: 'u'),
      ),
    );
    final HomeViewModel vm = HomeViewModel(
      petRepository: pets,
      recordRepository: RecordRepositoryFake(records: [_rabies, ...records]),
      deleteQueue: queue,
      session: session,
      clock: () => now,
    );
    addTearDown(() {
      vm.dispose();
      queue.dispose();
    });
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    return vm;
  }

  setUp(() {
    now = DateTime(2026, 11, 27, 9);
    session = FakeSession(hasProfile: true);
  });

  test('BR-29: overdue → remind; nothing due → idle', () async {
    expect(
      (await make([_dw('late', due: DateTime(2026, 11, 20))])).buddyState,
      BuddyState.remind,
    );
    expect(
      (await make([_dw('later', due: DateTime(2027, 1, 20))])).buddyState,
      BuddyState.idle,
    );
  });

  test('Done → party for 10 s (nothing else overdue), then idle', () async {
    final HomeViewModel vm = await make([
      _dw('today', due: DateTime(2026, 11, 27)),
    ]);
    expect(vm.buddyState, BuddyState.remind);
    await vm.markDone.execute(vm.nextUp!);
    await Future<void>.delayed(Duration.zero);
    expect(vm.buddyState, BuddyState.party);
    now = now.add(BuddyMood.partyFor);
    expect(vm.buddyState, BuddyState.idle);
  });

  test('quiet hours from the user settings → sleep', () async {
    session.settings = const UserSettings(quietFrom: '08:00', quietTo: '10:00');
    final HomeViewModel vm = await make([
      _dw('late', due: DateTime(2026, 11, 20)),
    ]);
    expect(vm.buddyState, BuddyState.sleep);
    now = DateTime(2026, 11, 27, 10, 30);
    expect(vm.buddyState, BuddyState.remind);
  });
}
