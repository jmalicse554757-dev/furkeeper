import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/birthday/birthday_repository_fake.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/home/home_viewmodel.dart';
import 'package:furkeeper/ui/pets/pet_delete_queue.dart';

import '../../helpers/fake_session.dart';

// Pinned dates, far from the real today.
Pet _pet(String id, DateTime birthday) => Pet(
  id: id,
  name: 'Mochi',
  species: Species.dog,
  birthday: birthday,
  createdAt: DateTime(2030, 1, 1),
);

void main() {
  test('Home: midnight passes before the card opens → the key of the '
      'checked milestone is written', () async {
    DateTime now = DateTime(2033, 12, 31, 23, 59, 59);
    final BirthdayRepositoryFake seen = BirthdayRepositoryFake();
    final PetRepositoryFake repo = PetRepositoryFake(
      pets: [
        _pet('p1', DateTime(2030, 12, 31)), // birthday
        _pet('p2', DateTime(2033, 1, 31)), // month 11
      ],
    );
    final PetDeleteQueue queue = PetDeleteQueue(
      repository: repo,
      auth: AuthRepositoryFake(
        users: UserRepositoryFake(),
        signedIn: const AppUser(uid: 'u1'),
      ),
    );
    final HomeViewModel vm = HomeViewModel(
      petRepository: repo,
      recordRepository: RecordRepositoryFake(),
      deleteQueue: queue,
      session: FakeSession(hasProfile: true),
      birthdays: seen,
      clock: () => now,
    );
    addTearDown(() {
      vm.dispose();
      queue.dispose();
    });
    await pumpEventQueue();

    now = DateTime(2034, 1, 1, 0, 0, 1);
    expect(vm.takeBirthday(), 'p1');
    vm.birthdayClosed();
    expect(vm.takeBirthday(), 'p2');
    await pumpEventQueue();
    expect(seen.marked, {'p1|2033', 'p2|2033|12'});
  });
}
