import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/ui/pets/pet_delete_queue.dart';

/// Home (screen 6) and its No pets yet (17) and Loading (19) states.
///
/// Before M4 there are no records: Next up says "Nothing due yet" and the
/// Today list and monthly progress are hidden. M4 plugs a records stream in
/// here (memorial pets never get tasks, BR-10).
class HomeViewModel extends ChangeNotifier {
  HomeViewModel({
    required this._petRepository,
    required this._deleteQueue,
    required this._session,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _deleteQueue.addListener(notifyListeners);
    _session.addListener(notifyListeners);
    _listen();
    _scheduleGreetingChange();
  }

  void _listen() {
    _sub?.cancel();
    _sub = _petRepository.watchPets().listen((PetsState state) {
      _state = state;
      notifyListeners();
    });
  }

  /// Reads the pets again after an error.
  void retry() {
    _state = const PetsLoading();
    notifyListeners();
    _listen();
  }

  final PetRepository _petRepository;
  final PetDeleteQueue _deleteQueue;
  final SessionState _session;
  final DateTime Function() _clock;
  StreamSubscription<PetsState>? _sub;
  Timer? _hourTimer;
  PetsState _state = const PetsLoading();

  static const String nothingDueTitle = 'Nothing due yet';
  static const String nothingDueBody =
      'Add a vaccine or deworming record to get reminders.';

  /// Same rule as My pets: an empty cached list waits for the server unless
  /// the cached profile counter says 0 (no endless skeleton offline).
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

  /// Living pets first, then memorial pets; none inside an undo window.
  List<Pet> get pets => switch (_state) {
    PetsReady(:final pets) => [
      for (final Pet pet in pets)
        if (!_deleteQueue.isHidden(pet.id)) pet,
    ],
    _ => const [],
  };

  bool get hasPets => pets.isNotEmpty;

  /// BR-07.
  bool get canAdd => pets.length < maxPets;

  /// The first word of the profile name; "there" without one.
  String get firstName {
    final String name = (_session.profileName ?? '').trim();
    if (name.isEmpty) return 'there';
    return name.split(RegExp(r'\s+')).first;
  }

  /// "Good morning," until 12:00, "Good afternoon," until 18:00, then
  /// "Good evening,".
  String get greeting => greetingFor(_clock());

  static String greetingFor(DateTime time) {
    if (time.hour < 12) return 'Good morning,';
    if (time.hour < 18) return 'Good afternoon,';
    return 'Good evening,';
  }

  /// Rebuilds the greeting when the hour turns.
  void _scheduleGreetingChange() {
    final DateTime now = _clock();
    final DateTime nextHour = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour + 1,
    );
    _hourTimer = Timer(nextHour.difference(now), () {
      notifyListeners();
      _scheduleGreetingChange();
    });
  }

  @override
  void dispose() {
    _hourTimer?.cancel();
    _sub?.cancel();
    _deleteQueue.removeListener(notifyListeners);
    _session.removeListener(notifyListeners);
    super.dispose();
  }
}
