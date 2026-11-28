import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/pets/my_pets_viewmodel.dart';
import 'package:furkeeper/ui/pets/pet_delete_queue.dart';

import '../../helpers/fake_session.dart';

Future<void> _settle() => Future<void>.delayed(Duration.zero);

final List<Pet> _pets = [
  Pet(
    id: 'p1',
    name: 'Bantay',
    species: Species.dog,
    createdAt: DateTime(2026, 1, 1),
  ),
  Pet(
    id: 'p2',
    name: 'Muning',
    species: Species.cat,
    createdAt: DateTime(2026, 2, 1),
  ),
];

class _Setup {
  _Setup({List<Pet> pets = const [], PetsState? state, int? petCount}) {
    repo = PetRepositoryFake(pets: pets, state: state);
    session = FakeSession(hasProfile: true, petCount: petCount);
    queue = PetDeleteQueue(
      repository: repo,
      auth: AuthRepositoryFake(
        users: UserRepositoryFake(),
        signedIn: const AppUser(uid: 'u1'),
      ),
    );
    vm = MyPetsViewModel(
      petRepository: repo,
      recordRepository: records,
      deleteQueue: queue,
      session: session,
    );
    addTearDown(() {
      vm.dispose();
      queue.dispose();
    });
  }

  late final PetRepositoryFake repo;
  final RecordRepositoryFake records = RecordRepositoryFake();
  late final FakeSession session;
  late final PetDeleteQueue queue;
  late final MyPetsViewModel vm;
}

void main() {
  test('starts loading, then shows the pets and the count', () async {
    final _Setup s = _Setup(pets: _pets);
    expect(s.vm.loading, isTrue);

    await _settle();

    expect(s.vm.loading, isFalse);
    expect(s.vm.pets.map((pet) => pet.name), ['Bantay', 'Muning']);
    expect(s.vm.countText, '2 pets');
  });

  test('"1 pet"', () async {
    final _Setup s = _Setup(pets: [_pets.first]);
    await _settle();
    expect(s.vm.countText, '1 pet');
  });

  test('a pet in its undo window is hidden at once, back on Undo', () async {
    final _Setup s = _Setup(pets: _pets);
    await _settle();

    s.queue.delete(_pets.first);
    expect(s.vm.pets.map((pet) => pet.name), ['Muning']);

    s.queue.undo(_pets.first.id);
    expect(s.vm.pets, hasLength(2));
  });

  group('empty list from the phone cache (first launch, offline)', () {
    test('cached profile says 0 pets → "No pets yet", no endless spinner', () {
      final _Setup s = _Setup(
        state: const PetsReady([], fromCache: true),
        petCount: 0,
      );
      return _settle().then((_) {
        expect(s.vm.loading, isFalse);
        expect(s.vm.pets, isEmpty);
      });
    });

    test('profile has pets (or is unknown) → wait for the server', () async {
      final _Setup s = _Setup(
        state: const PetsReady([], fromCache: true),
        petCount: 2,
      );
      await _settle();
      expect(s.vm.loading, isTrue);

      s.session.petCount = null;
      expect(s.vm.loading, isTrue);

      s.repo.setState(const PetsReady([]));
      await _settle();
      expect(s.vm.loading, isFalse);
    });
  });

  test('BR-07: Add is refused at 20 pets', () async {
    final _Setup s = _Setup(
      pets: [
        for (int i = 0; i < 20; i++)
          Pet(id: 'p$i', name: 'Pet $i', species: Species.cat),
      ],
    );
    await _settle();
    expect(s.vm.canAdd, isFalse);
    expect(MyPetsViewModel.limitMessage, 'You can have up to 20 pets, including pets in the memorial.');

    s.queue.delete(s.vm.pets.first);
    expect(s.vm.canAdd, isTrue);
    s.queue.undo('p0');
  });

  test('an error, then retry reads again', () async {
    final _Setup s = _Setup(
      pets: _pets,
      state: const PetsFailed(PetException(PetError.offline)),
    );
    await _settle();
    expect(s.vm.error?.error, PetError.offline);
    expect(s.vm.pets, isEmpty);

    s.repo.setState(null);
    s.vm.retry();
    expect(s.vm.loading, isTrue);
    await _settle();
    expect(s.vm.error, isNull);
    expect(s.vm.pets, hasLength(2));
  });

  test('dispose stops listening to the session', () async {
    final FakeSession session = FakeSession(hasProfile: true);
    final PetRepositoryFake repo = PetRepositoryFake(pets: _pets);
    final PetDeleteQueue queue = PetDeleteQueue(
      repository: repo,
      auth: AuthRepositoryFake(users: UserRepositoryFake()),
    );
    addTearDown(queue.dispose);
    final MyPetsViewModel vm = MyPetsViewModel(
      petRepository: repo,
      recordRepository: RecordRepositoryFake(),
      deleteQueue: queue,
      session: session,
    );
    await _settle();
    expect(session.isListenedTo, isTrue);

    vm.dispose();
    expect(session.isListenedTo, isFalse);
  });
}
