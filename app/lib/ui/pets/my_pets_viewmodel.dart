import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/ui/pets/pet_delete_queue.dart';

/// My pets (screen 33): the pet stream minus pets waiting to be deleted.
class MyPetsViewModel extends ChangeNotifier {
  MyPetsViewModel({
    required this._petRepository,
    required this._deleteQueue,
    required this._session,
  }) {
    _deleteQueue.addListener(notifyListeners);
    _session.addListener(notifyListeners);
    _listen();
  }

  final PetRepository _petRepository;
  final PetDeleteQueue _deleteQueue;
  final SessionState _session;
  StreamSubscription<PetsState>? _sub;
  PetsState _state = const PetsLoading();

  /// An empty list from the phone's cache isn't proof of "no pets" (first
  /// launch on this phone) unless the cached profile's counter says 0 too;
  /// otherwise wait for the server instead of flashing "No pets yet".
  bool get loading => switch (_state) {
    PetsLoading() => true,
    PetsReady(:final pets, :final fromCache) =>
      pets.isEmpty && fromCache && (_session.petCount ?? 1) > 0,
    PetsFailed() => false,
  };

  PetException? get error => switch (_state) {
    PetsFailed(:final error) => error,
    _ => null,
  };

  /// In My pets order (living by createdAt, passed away last), without
  /// pets inside their 10 s undo window.
  List<Pet> get pets => switch (_state) {
    PetsReady(:final pets) => [
      for (final Pet pet in pets)
        if (!_deleteQueue.isHidden(pet.id)) pet,
    ],
    _ => const [],
  };

  /// "1 pet" / "3 pets" ("· 1 needs care this week" comes in M4).
  String get countText => pets.length == 1 ? '1 pet' : '${pets.length} pets';

  /// BR-07: Add is refused at 20 (passed-away pets count too).
  bool get canAdd => pets.length < maxPets;

  static const String limitMessage = 'You can add up to 20 pets.';

  void _listen() {
    _sub?.cancel();
    _sub = _petRepository.watchPets().listen((PetsState state) {
      _state = state;
      notifyListeners();
    });
  }

  /// Reads the list again after an error.
  void retry() {
    _state = const PetsLoading();
    notifyListeners();
    _listen();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _deleteQueue.removeListener(notifyListeners);
    _session.removeListener(notifyListeners);
    super.dispose();
  }
}
