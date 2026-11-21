import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/sex.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/pets/pet_delete_queue.dart';
import 'package:furkeeper/ui/pets/pet_details_viewmodel.dart';

final Pet _bantay = Pet(
  id: 'Pet1aaaaaaaaaaaaaaaa',
  name: 'Bantay',
  species: Species.dog,
  breed: 'Aspin',
  sex: Sex.male,
  weightKg: 12,
  birthday: DateTime(2024, 8, 12),
  createdAt: DateTime(2026, 1, 1),
);

Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  group('PetDetailsViewModel', () {
    PetDetailsViewModel make(PetRepository repo, PetDeleteQueue queue) {
      final PetDetailsViewModel vm = PetDetailsViewModel(
        petId: _bantay.id,
        petRepository: repo,
        recordRepository: RecordRepositoryFake(),
        deleteQueue: queue,
      );
      addTearDown(vm.dispose);
      return vm;
    }

    PetDeleteQueue queueFor(PetRepository repo) {
      final PetDeleteQueue queue = PetDeleteQueue(
        repository: repo,
        auth: AuthRepositoryFake(
          users: UserRepositoryFake(),
          signedIn: const AppUser(uid: 'u1'),
        ),
      );
      addTearDown(queue.dispose);
      return queue;
    }

    test('loading, then the pet', () async {
      final PetRepositoryFake repo = PetRepositoryFake(pets: [_bantay]);
      final PetDetailsViewModel vm = make(repo, queueFor(repo));
      expect(vm.loading, isTrue);
      await _settle();
      expect(vm.pet?.name, 'Bantay');
      expect(vm.gone, isFalse);
    });

    test('an unknown id is gone', () async {
      final PetRepositoryFake repo = PetRepositoryFake();
      final PetDetailsViewModel vm = make(repo, queueFor(repo));
      await _settle();
      expect(vm.gone, isTrue);
    });

    test('a pet in its undo window is gone; back after Undo', () async {
      final PetRepositoryFake repo = PetRepositoryFake(pets: [_bantay]);
      final PetDeleteQueue queue = queueFor(repo);
      final PetDetailsViewModel vm = make(repo, queue);
      await _settle();

      vm.delete();
      expect(vm.gone, isTrue);
      queue.undo(_bantay.id);
      expect(vm.pet?.name, 'Bantay');
    });

    test('mark and undo passed away go to the repository', () async {
      final PetRepositoryFake repo = PetRepositoryFake(pets: [_bantay]);
      final PetDetailsViewModel vm = make(repo, queueFor(repo));
      await _settle();

      await vm.markPassedAway.execute();
      await _settle();
      expect(vm.pet!.passedAway, isTrue);
      await vm.undoPassedAway.execute();
      await _settle();
      expect(vm.pet!.passedAway, isFalse);
    });
  });
}
