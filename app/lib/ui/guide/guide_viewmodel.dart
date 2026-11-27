import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/guide.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/guide/guide_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/utils/care_guide.dart';

/// Pet care guide home (screen 31, M12): one chip per living pet, the
/// bundled Master Plan 8.1 stage for the chosen one, and the published
/// (vet-reviewed) articles for its species.
class GuideViewModel extends ChangeNotifier {
  GuideViewModel({
    required this._pets,
    required this._guides,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _petSub = _pets.watchPets().listen(_onPets);
  }

  final PetRepository _pets;
  final GuideRepository _guides;
  final DateTime Function() _clock;
  StreamSubscription<PetsState>? _petSub;
  StreamSubscription<GuidesState>? _guideSub;

  List<Pet> _living = const [];
  String? _selectedId;

  /// No pet yet: the guide shows a young dog or cat.
  Species _noPetSpecies = Species.dog;

  GuidesState _articles = const GuidesLoading();
  Species? _articlesFor;

  DateTime get today => _clock();

  /// Living pets, for the chips (memorial pets have no care plan, BR-10).
  List<Pet> get pets => _living;

  bool get hasPets => _living.isNotEmpty;

  /// The chosen pet, or a sample young dog/cat when there are no pets.
  Pet get pet {
    for (final Pet p in _living) {
      if (p.id == _selectedId) return p;
    }
    if (_living.isNotEmpty) return _living.first;
    final DateTime t = today;
    return Pet(
      id: '',
      name: _noPetSpecies == Species.cat ? 'Your kitten' : 'Your puppy',
      species: _noPetSpecies,
      birthday: DateTime(t.year, t.month, t.day - 70),
    );
  }

  Species get noPetSpecies => _noPetSpecies;

  /// BR-44: only dogs and cats have a guide in Phase 1.
  bool get covered => CareGuide.covers(pet.species);

  List<GuideRow> get rows =>
      covered ? CareGuide.rows(pet, today) : const <GuideRow>[];

  ({String headline, String text}) get thisMonth =>
      CareGuide.thisMonth(pet, today);

  /// "kitten", "puppy" or "adult".
  String stageWord(Pet p) => CareGuide.covers(p.species)
      ? CareGuide.stageWord(p, today)
      : 'guide soon';

  bool get articlesLoading => _articles is GuidesLoading;
  bool get articlesError => _articles is GuidesError;

  /// Published articles for the chosen species; empty until a vet reviews
  /// them (BR-41).
  List<Guide> get articles => switch (_articles) {
    GuidesReady(:final guides) => guides,
    _ => const <Guide>[],
  };

  void selectPet(String petId) {
    _selectedId = petId;
    _followSpecies();
    notifyListeners();
  }

  void selectNoPetSpecies(Species s) {
    _noPetSpecies = s;
    _followSpecies();
    notifyListeners();
  }

  void retry() {
    _articlesFor = null;
    _followSpecies();
  }

  void _onPets(PetsState state) {
    if (state is! PetsReady) return;
    _living = [
      for (final Pet p in state.pets)
        if (!p.passedAway) p,
    ];
    _followSpecies();
    notifyListeners();
  }

  void _followSpecies() {
    final Species s = pet.species;
    if (s == _articlesFor) return;
    _articlesFor = s;
    _articles = const GuidesLoading();
    _guideSub?.cancel();
    _guideSub = _guides.watchGuides(s).listen((GuidesState g) {
      _articles = g;
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _petSub?.cancel();
    _guideSub?.cancel();
    super.dispose();
  }
}
