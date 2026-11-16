import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/utils/result.dart';

/// BR-07: the most pets one user can have.
const int maxPets = 20;

/// The signed-in user's pets, as a stream of states.
sealed class PetsState {
  const PetsState();
}

/// Not known yet (just signed in, or waiting for the first read).
class PetsLoading extends PetsState {
  const PetsLoading();
}

/// The pets in My pets order: living pets by createdAt, then passed-away
/// pets. Signed out = an empty list.
class PetsReady extends PetsState {
  const PetsReady(this.pets, {this.fromCache = false});

  final List<Pet> pets;

  /// True when the list came from the phone's cache, not the server. An
  /// empty list from the cache isn't proof of "no pets" (first launch).
  final bool fromCache;
}

/// The read failed (the stream ends; M11 resubscribes).
class PetsFailed extends PetsState {
  const PetsFailed(this.error);

  final PetException error;
}

/// The outcome of a pet write.
class PetWrite {
  const PetWrite({required this.petId, this.pendingSync = false});

  final String petId;

  /// Saved on this phone but not confirmed by the server yet (offline); it
  /// syncs later (BR-38).
  final bool pendingSync;
}

/// The single source of truth for the signed-in user's pets (M3).
/// Errors come back as `Result.error(PetException(...))`.
abstract class PetRepository {
  /// Follows the signed-in user: a new user starts with [PetsLoading];
  /// another user's pets are never emitted.
  Stream<PetsState> watchPets();

  /// BR-07: fails with [PetError.limitReached] at 20 pets.
  Future<Result<PetWrite>> addPet(PetDraft draft);

  /// Saves only what changed; a cleared field is removed. Nothing changed =
  /// no write. BR-10: fails for a passed-away pet.
  Future<Result<PetWrite>> updatePet(Pet pet, PetDraft draft);

  /// BR-10. The pet keeps its records (read-only) and gets no reminders
  /// (M5 hook).
  Future<Result<PetWrite>> markPassedAway(Pet pet);

  Future<Result<PetWrite>> undoPassedAway(Pet pet);

  /// BR-09: the pet, its records and the counter in one batch. The 10 s
  /// undo is the caller's (it waits before calling this).
  Future<Result<PetWrite>> deletePet(Pet pet);
}
