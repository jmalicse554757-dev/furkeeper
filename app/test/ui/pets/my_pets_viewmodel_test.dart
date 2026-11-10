import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/ui/pets/my_pets_viewmodel.dart';
import 'package:furkeeper/utils/result.dart';

import 'my_pets_test_helpers.dart';

Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  test('loads the 2 demo pets', () async {
    final viewModel = MyPetsViewModel(petRepository: PetRepositoryFake());
    addTearDown(viewModel.dispose);

    await _settle();

    expect(viewModel.load.completed, isTrue);
    expect(viewModel.pets.map((pet) => pet.name), ['Bantay', 'Muning']);
  });

  test('has an empty list when the user has no pets', () async {
    final viewModel = MyPetsViewModel(
      petRepository: PetRepositoryFake(pets: const []),
    );
    addTearDown(viewModel.dispose);

    await _settle();

    expect(viewModel.load.completed, isTrue);
    expect(viewModel.pets, isEmpty);
  });

  test('is running while the pets load', () async {
    final repository = PendingPetRepository();
    final viewModel = MyPetsViewModel(petRepository: repository);
    addTearDown(viewModel.dispose);

    expect(viewModel.load.running, isTrue);

    repository.completer.complete(const Result.ok([]));
    await _settle();

    expect(viewModel.load.running, isFalse);
  });

  test('reports an error and keeps the list empty', () async {
    final viewModel = MyPetsViewModel(petRepository: FailingPetRepository());
    addTearDown(viewModel.dispose);

    await _settle();

    expect(viewModel.load.error, isTrue);
    expect(viewModel.pets, isEmpty);
  });

  test('closing the screen during a load does not throw', () async {
    final repository = PendingPetRepository();
    final viewModel = MyPetsViewModel(petRepository: repository);

    viewModel.dispose();
    repository.completer.complete(const Result.ok([]));

    await expectLater(_settle(), completes);
  });
}
