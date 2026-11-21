import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/home/home_viewmodel.dart';
import 'package:furkeeper/ui/pets/pet_delete_queue.dart';

import '../../helpers/fake_session.dart';

Future<void> _settle() => Future<void>.delayed(Duration.zero);

final Pet _kaido = Pet(
  id: 'p1',
  name: 'Kaido',
  species: Species.dog,
  createdAt: DateTime(2026, 1, 1),
);
final Pet _muning = Pet(
  id: 'p2',
  name: 'Muning',
  species: Species.cat,
  passedAway: true,
  passedAwayAt: DateTime(2026, 3, 1),
  createdAt: DateTime(2025, 1, 1),
);

class _Setup {
  _Setup({
    List<Pet> pets = const [],
    PetsState? state,
    int? petCount,
    String? name = 'Joshua Malicse',
    DateTime? now,
  }) {
    repo = PetRepositoryFake(pets: pets, state: state);
    session = FakeSession(
      hasProfile: true,
      petCount: petCount,
      profileName: name,
    );
    queue = PetDeleteQueue(
      repository: repo,
      auth: AuthRepositoryFake(
        users: UserRepositoryFake(),
        signedIn: const AppUser(uid: 'u1'),
      ),
    );
    vm = HomeViewModel(
      petRepository: repo,
      recordRepository: records,
      deleteQueue: queue,
      session: session,
      clock: () => now ?? DateTime(2026, 11, 17, 9),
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
  late final HomeViewModel vm;
}

void main() {
  group('greeting by hour', () {
    final Map<int, String> table = {
      0: 'Good morning,',
      11: 'Good morning,',
      12: 'Good afternoon,',
      17: 'Good afternoon,',
      18: 'Good evening,',
      23: 'Good evening,',
    };
    for (final MapEntry<int, String> row in table.entries) {
      test('${row.key}:00 → "${row.value}"', () {
        expect(
          HomeViewModel.greetingFor(DateTime(2026, 11, 17, row.key)),
          row.value,
        );
      });
    }

    test('11:59 is still morning', () {
      expect(
        HomeViewModel.greetingFor(DateTime(2026, 11, 17, 11, 59)),
        'Good morning,',
      );
    });

    test('the view model uses its clock', () {
      final _Setup s = _Setup(now: DateTime(2026, 11, 17, 19));
      expect(s.vm.greeting, 'Good evening,');
    });
  });

  group('first name', () {
    test('first word of the profile name', () {
      expect(_Setup().vm.firstName, 'Joshua');
    });

    test('spaces are trimmed', () {
      expect(_Setup(name: '  Ana   Cruz ').vm.firstName, 'Ana');
    });

    test('no name → "there"', () {
      expect(_Setup(name: null).vm.firstName, 'there');
      expect(_Setup(name: '   ').vm.firstName, 'there');
    });
  });

  group('states', () {
    test('loading → pets', () async {
      final _Setup s = _Setup(pets: [_kaido]);
      expect(s.vm.loading, isTrue);
      await _settle();
      expect(s.vm.loading, isFalse);
      expect(s.vm.hasPets, isTrue);
    });

    test('0 pets → no pets', () async {
      final _Setup s = _Setup();
      await _settle();
      expect(s.vm.loading, isFalse);
      expect(s.vm.hasPets, isFalse);
    });

    test(
      'offline first launch: cached counter 0 → no pets, not loading',
      () async {
        final _Setup s = _Setup(
          state: const PetsReady([], fromCache: true),
          petCount: 0,
        );
        await _settle();
        expect(s.vm.loading, isFalse);
        expect(s.vm.hasPets, isFalse);
      },
    );

    test('empty cache but the counter says pets → still loading', () async {
      final _Setup s = _Setup(
        state: const PetsReady([], fromCache: true),
        petCount: 2,
      );
      await _settle();
      expect(s.vm.loading, isTrue);
    });
  });

  test('memorial pets stay in the row, after the living ones', () async {
    final _Setup s = _Setup(pets: [_muning, _kaido]);
    await _settle();
    expect(s.vm.pets.map((p) => p.name), ['Kaido', 'Muning']);
  });

  test('a pet in its undo window is left out', () async {
    final _Setup s = _Setup(pets: [_kaido, _muning]);
    await _settle();
    s.queue.delete(_kaido);
    expect(s.vm.pets.map((p) => p.name), ['Muning']);
    s.queue.undo(_kaido.id);
  });

  test('Next up texts before M4', () {
    expect(HomeViewModel.nothingDueTitle, 'Nothing due yet');
    expect(
      HomeViewModel.nothingDueBody,
      'Add a vaccine or deworming record to get reminders.',
    );
  });
}
