import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/record/record_repository.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/ui/pets/pet_delete_queue.dart';
import 'package:furkeeper/ui/records/care_watcher.dart';
import 'package:furkeeper/utils/care_status.dart';

/// My pets (screen 33): the pet stream minus pets waiting to be deleted.
class MyPetsViewModel extends ChangeNotifier {
  MyPetsViewModel({
    required this._petRepository,
    required RecordRepository recordRepository,
    required this._deleteQueue,
    required this._session,
    DateTime Function()? now,
  }) : _care = CareWatcher(recordRepository, now: now) {
    _care.addListener(notifyListeners);
    _deleteQueue.addListener(_onPetsChanged);
    _session.addListener(notifyListeners);
    _listen();
  }

  final PetRepository _petRepository;
  final PetDeleteQueue _deleteQueue;
  final CareWatcher _care;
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

  /// "1 pet" / "3 pets", then " · 1 needs care this week" when a living
  /// pet has an item overdue or due within 7 days (prototype v2 page 7).
  String get countText {
    final String count = pets.length == 1 ? '1 pet' : '${pets.length} pets';
    final int needing = pets
        .where((p) => _care.itemsFor(p).any((i) => i.needsCare))
        .length;
    return needing == 0 ? count : '$count · $needing needs care this week';
  }

  /// The card chip: "Deworming due Fri" (null = "All up to date"). Not
  /// shown for a pet in the memorial, while the records load, or after a
  /// read error.
  bool showsChip(Pet pet) =>
      !pet.passedAway && !_care.loading && _care.error == null;

  String? chipFor(Pet pet) => chipText(_care.itemsFor(pet), _care.today);

  /// The chip's item status, for its color.
  CareStatus? chipStatus(Pet pet) {
    for (final CareItem item in _care.itemsFor(pet)) {
      if (item.needsCare) return item.status;
    }
    return null;
  }

  /// BR-07: Add is refused at 20 (passed-away pets count too).
  bool get canAdd => pets.length < maxPets;

  static const String limitMessage = 'You can have up to 20 pets, including pets in the memorial.';

  void _listen() {
    _sub?.cancel();
    _sub = _petRepository.watchPets().listen((PetsState state) {
      _state = state;
      _onPetsChanged();
    });
  }

  void _onPetsChanged() {
    if (_state is PetsReady) _care.follow(pets);
    notifyListeners();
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
    _care
      ..removeListener(notifyListeners)
      ..dispose();
    _deleteQueue.removeListener(_onPetsChanged);
    _session.removeListener(notifyListeners);
    super.dispose();
  }
}
