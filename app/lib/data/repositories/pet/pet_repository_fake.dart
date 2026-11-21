import 'dart:async';
import 'dart:io';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_firestore_mapping.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/utils/result.dart';
import 'package:furkeeper/utils/streams.dart';

/// In-memory pets for tests. Not wired into the app (it uses
/// PetRepositoryFirestore).
class PetRepositoryFake implements PetRepository {
  PetRepositoryFake({List<Pet> pets = const [], PetsState? state})
    : _pets = List.of(pets),
      _forcedState = state;

  final List<Pet> _pets;
  final StreamController<PetsState> _changes = StreamController.broadcast();
  int _nextId = 1;

  /// When set, [watchPets] shows this state instead of the list (to test
  /// loading and error screens).
  PetsState? _forcedState;

  /// Makes the next write fail with this error (then it's cleared).
  PetError? failNext;

  /// Writes return `pendingSync: true` while this is true.
  bool pendingSync = false;

  /// While set, writes wait for it (to see busy states in tests).
  Completer<void>? gate;

  /// How many times each method was called.
  final Map<String, int> calls = {};

  List<Pet> get pets => List.unmodifiable(_pets);

  PetsState get _state {
    final PetsState? forced = _forcedState;
    if (forced != null) return forced;
    final List<Pet> sorted = List.of(_pets)..sort(comparePets);
    return PetsReady(List.unmodifiable(sorted));
  }

  void _emit() => _changes.add(_state);

  /// Shows [state] (or the list again when null).
  void setState(PetsState? state) {
    _forcedState = state;
    _emit();
  }

  @override
  Stream<PetsState> watchPets() =>
      currentThenChanges(() => _state, _changes.stream);

  Future<Result<PetWrite>?> _enter(String method) async {
    calls.update(method, (n) => n + 1, ifAbsent: () => 1);
    final Completer<void>? waitFor = gate;
    if (waitFor != null) await waitFor.future;
    final PetError? error = failNext;
    if (error == null) return null;
    failNext = null;
    return Result.error(PetException(error));
  }

  Result<PetWrite> _ok(String petId) =>
      Result.ok(PetWrite(petId: petId, pendingSync: pendingSync));

  int _indexOf(String id) => _pets.indexWhere((p) => p.id == id);

  /// Pet ids that have a photo (set by addPet/updatePet).
  final Set<String> withPhoto = {};

  @override
  Future<File?> photoFor(String petId) async =>
      withPhoto.contains(petId) ? File('pets/$petId.jpg') : null;

  @override
  Future<Result<PetWrite>> addPet(
    PetDraft draft, {
    PreparedPhoto? photo,
  }) async {
    final Result<PetWrite>? stop = await _enter('addPet');
    if (stop != null) return stop;
    if (_pets.length >= maxPets) {
      return const Result.error(PetException(PetError.limitReached));
    }
    final String id = 'FakePet${(_nextId++).toString().padLeft(13, '0')}';
    _pets.add(
      petFromMap(id, {
        ...newPetToMap(draft),
        PetFields.createdAt: DateTime.now(),
      })!,
    );
    if (photo != null) withPhoto.add(id);
    _emit();
    return _ok(id);
  }

  @override
  Future<Result<PetWrite>> updatePet(
    Pet pet,
    PetDraft draft, {
    PhotoChange photo = const PhotoKeep(),
  }) async {
    final Result<PetWrite>? stop = await _enter('updatePet');
    if (stop != null) return stop;
    if (pet.passedAway) {
      return const Result.error(PetException(PetError.passedAway));
    }
    final int index = _indexOf(pet.id);
    if (index == -1) return const Result.error(PetException(PetError.unknown));
    final Pet old = _pets[index];
    _pets[index] = petFromMap(pet.id, {
      ...newPetToMap(draft),
      PetFields.createdAt: old.createdAt,
    })!;
    switch (photo) {
      case PhotoKeep():
        break;
      case PhotoReplace():
        withPhoto.add(pet.id);
      case PhotoRemove():
        withPhoto.remove(pet.id);
    }
    _emit();
    return _ok(pet.id);
  }

  Future<Result<PetWrite>> _setPassedAway(Pet pet, bool passedAway) async {
    final Result<PetWrite>? stop = await _enter(
      passedAway ? 'markPassedAway' : 'undoPassedAway',
    );
    if (stop != null) return stop;
    final int index = _indexOf(pet.id);
    if (index == -1) return const Result.error(PetException(PetError.unknown));
    _pets[index] = _pets[index].copyWith(
      passedAway: passedAway,
      passedAwayAt: passedAway ? DateTime.now() : null,
    );
    _emit();
    return _ok(pet.id);
  }

  @override
  Future<Result<PetWrite>> markPassedAway(Pet pet) => _setPassedAway(pet, true);

  @override
  Future<Result<PetWrite>> undoPassedAway(Pet pet) =>
      _setPassedAway(pet, false);

  @override
  Future<Result<PetWrite>> deletePet(Pet pet) async {
    final Result<PetWrite>? stop = await _enter('deletePet');
    if (stop != null) return stop;
    _pets.removeWhere((p) => p.id == pet.id);
    withPhoto.remove(pet.id);
    _emit();
    return _ok(pet.id);
  }
}
