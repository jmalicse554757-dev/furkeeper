import 'dart:async';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/utils/result.dart';

/// Always fails to load.
class FailingPetRepository implements PetRepository {
  @override
  Future<Result<List<Pet>>> getPets() async {
    return Result.error(Exception('load failed'));
  }
}

/// Stays loading until [completer] finishes.
class PendingPetRepository implements PetRepository {
  final Completer<Result<List<Pet>>> completer = Completer();

  @override
  Future<Result<List<Pet>>> getPets() => completer.future;
}
