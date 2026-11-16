import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/ui/pets/my_pets_viewmodel.dart';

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

MyPetsViewModel _make(PetRepositoryFake repository) {
  final MyPetsViewModel viewModel = MyPetsViewModel(petRepository: repository);
  addTearDown(viewModel.dispose);
  return viewModel;
}

void main() {
  test('starts loading, then shows the pets', () async {
    final MyPetsViewModel viewModel = _make(PetRepositoryFake(pets: _pets));
    expect(viewModel.loading, isTrue);

    await _settle();

    expect(viewModel.loading, isFalse);
    expect(viewModel.pets.map((pet) => pet.name), ['Bantay', 'Muning']);
  });

  test('an empty list when the user has no pets', () async {
    final MyPetsViewModel viewModel = _make(PetRepositoryFake());
    await _settle();

    expect(viewModel.loading, isFalse);
    expect(viewModel.pets, isEmpty);
  });

  test('follows changes from the repository', () async {
    final PetRepositoryFake repository = PetRepositoryFake();
    final MyPetsViewModel viewModel = _make(repository);
    await _settle();

    await repository.addPet(
      const PetDraft(name: 'Kaido', species: Species.dog),
    );
    await _settle();

    expect(viewModel.pets.single.name, 'Kaido');
  });

  test('an error, then retry reads again', () async {
    final PetRepositoryFake repository = PetRepositoryFake(
      pets: _pets,
      state: const PetsFailed(PetException(PetError.offline)),
    );
    final MyPetsViewModel viewModel = _make(repository);
    await _settle();

    expect(viewModel.error?.error, PetError.offline);
    expect(viewModel.pets, isEmpty);

    repository.setState(null);
    viewModel.retry();
    expect(viewModel.loading, isTrue);
    await _settle();

    expect(viewModel.error, isNull);
    expect(viewModel.pets, hasLength(2));
  });

  test('closing the screen while loading does not throw', () async {
    final MyPetsViewModel viewModel = MyPetsViewModel(
      petRepository: PetRepositoryFake(state: const PetsLoading()),
    );
    viewModel.dispose();
    await expectLater(_settle(), completes);
  });
}
