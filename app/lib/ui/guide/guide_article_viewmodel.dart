import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/guide.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/repositories/guide/guide_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/record/record_repository.dart';
import 'package:furkeeper/utils/care_guide.dart';
import 'package:furkeeper/utils/command.dart';
import 'package:furkeeper/utils/result.dart';

/// One guide article (screen 32, M12). "Add to {pet}'s reminders" makes
/// suggested records the owner can edit (BR-43).
class GuideArticleViewModel extends ChangeNotifier {
  GuideArticleViewModel({
    required this.guideId,
    this.petId,
    required this._guides,
    required this._pets,
    required this._records,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    addToReminders = Command0<int>(_add)..addListener(notifyListeners);
    unawaited(_load());
    final String? id = petId;
    if (id != null) {
      _petSub = _pets.watchPets().listen((PetsState s) {
        if (s is! PetsReady) return;
        _pet = s.pets.where((p) => p.id == id && !p.passedAway).firstOrNull;
        notifyListeners();
      });
      _recordSub = _records.watchRecords({id}).listen((RecordsState s) {
        if (s is RecordsReady) _petRecords = s.of(id);
      });
    }
  }

  final String guideId;

  /// The pet the guide was opened for (null = no pet chosen).
  final String? petId;

  final GuideRepository _guides;
  final PetRepository _pets;
  final RecordRepository _records;
  final DateTime Function() _clock;
  StreamSubscription<PetsState>? _petSub;
  StreamSubscription<RecordsState>? _recordSub;

  bool _loading = true;
  Guide? _guide;
  Pet? _pet;
  List<PetRecord> _petRecords = const [];

  bool get loading => _loading;

  /// Null after loading = missing, a draft, or offline with no copy.
  Guide? get guide => _guide;

  Pet? get pet => _pet;

  /// The button shows for vaccine/deworming articles of the pet's species.
  bool get canAdd {
    final Guide? g = _guide;
    final Pet? p = _pet;
    // Plan B: an unreviewed draft never creates reminders.
    return g != null &&
        p != null &&
        !g.draft &&
        g.canAddToReminders &&
        g.species == p.species;
  }

  /// Returns how many suggested records were added (0 = already planned).
  late final Command0<int> addToReminders;

  Future<void> _load() async {
    _guide = await _guides.guide(guideId);
    _loading = false;
    notifyListeners();
  }

  Future<Result<int>> _add() async {
    final Guide? g = _guide;
    final Pet? p = _pet;
    if (g == null || p == null) {
      return const Result.error(PetException(PetError.unknown));
    }
    final List<RecordDraft> drafts = CareGuide.suggestions(
      p,
      g.topic,
      _petRecords,
      _clock(),
    );
    int added = 0;
    for (final RecordDraft d in drafts) {
      final Result<RecordWrite> r = await _records.addRecord(p, d);
      if (r is Error<RecordWrite>) return Result.error(r.error);
      added++;
    }
    return Result.ok(added);
  }

  @override
  void dispose() {
    _petSub?.cancel();
    _recordSub?.cancel();
    addToReminders
      ..removeListener(notifyListeners)
      ..dispose();
    super.dispose();
  }
}
