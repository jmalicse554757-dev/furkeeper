import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/ui/pets/pet_delete_queue.dart';
import 'package:furkeeper/utils/command.dart';

/// Pet details (screen 7): one pet from the stream, by id.
class PetDetailsViewModel extends ChangeNotifier {
  PetDetailsViewModel({
    required this.petId,
    required this._petRepository,
    required this._deleteQueue,
  }) {
    _deleteQueue.addListener(notifyListeners);
    _sub = _petRepository.watchPets().listen((PetsState state) {
      _state = state;
      notifyListeners();
    });
    markPassedAway = Command0<PetWrite>(
      () => _petRepository.markPassedAway(_current!),
    );
    undoPassedAway = Command0<PetWrite>(
      () => _petRepository.undoPassedAway(_current!),
    );
  }

  final String petId;
  final PetRepository _petRepository;
  final PetDeleteQueue _deleteQueue;
  late final StreamSubscription<PetsState> _sub;
  PetsState _state = const PetsLoading();

  /// BR-10.
  late final Command0<PetWrite> markPassedAway;
  late final Command0<PetWrite> undoPassedAway;

  Pet? get _current => switch (_state) {
    PetsReady(:final pets) => pets.where((p) => p.id == petId).firstOrNull,
    _ => null,
  };

  /// The pet, unless it's gone or waiting to be deleted.
  Pet? get pet => _deleteQueue.isHidden(petId) ? null : _current;

  /// Not known yet. An empty answer from the cache waits for the server.
  bool get loading => switch (_state) {
    PetsLoading() => true,
    PetsReady(:final fromCache) => _current == null && fromCache,
    PetsFailed() => false,
  };

  PetException? get error => switch (_state) {
    PetsFailed(:final error) => error,
    _ => null,
  };

  /// Deleted, unknown or inside its undo window: "This pet is no longer
  /// here."
  bool get gone => !loading && error == null && pet == null;

  /// BR-09: hides the pet now; the 10 s undo is the queue's.
  void delete() {
    final Pet? current = pet;
    if (current != null) _deleteQueue.delete(current);
  }

  @override
  void dispose() {
    _sub.cancel();
    _deleteQueue.removeListener(notifyListeners);
    markPassedAway.dispose();
    undoPassedAway.dispose();
    super.dispose();
  }
}
