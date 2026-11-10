import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/utils/result.dart';

/// The single source of truth for the user's pets.
abstract class PetRepository {
  Future<Result<List<Pet>>> getPets();
}
