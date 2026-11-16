import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';

/// The Pets tab: follows the repository's pet stream. The full My pets
/// screen comes in 3D.
class MyPetsViewModel extends ChangeNotifier {
  MyPetsViewModel({required this._petRepository}) {
    _listen();
  }

  final PetRepository _petRepository;
  StreamSubscription<PetsState>? _sub;
  PetsState _state = const PetsLoading();

  bool get loading => _state is PetsLoading;

  PetException? get error => switch (_state) {
    PetsFailed(:final error) => error,
    _ => null,
  };

  List<Pet> get pets => switch (_state) {
    PetsReady(:final pets) => pets,
    _ => const [],
  };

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
    super.dispose();
  }
}
