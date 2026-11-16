import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/utils/result.dart';

/// In-memory pets, used until the Firebase repository lands in Week 3.
class PetRepositoryFake implements PetRepository {
  PetRepositoryFake({List<Pet>? pets}) : _pets = List.of(pets ?? _demoPets);

  static final List<Pet> _demoPets = [
    Pet(
      id: 'demo-bantay',
      name: 'Bantay',
      species: Species.dog,
      birthday: DateTime(2023, 3, 14),
    ),
    const Pet(id: 'demo-muning', name: 'Muning', species: Species.cat),
  ];

  final List<Pet> _pets;

  @override
  Future<Result<List<Pet>>> getPets() async {
    return Result.ok(List.unmodifiable(_pets));
  }
}
