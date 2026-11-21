import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/record/record_repository.dart';
import 'package:furkeeper/utils/care_status.dart';

/// The records of the living pets a screen shows (Home, My pets), and
/// their open care items (BR-13, BR-15). Pets in the memorial get none
/// (BR-10). Used inside a ViewModel; call [follow] whenever its pet list
/// changes.
class CareWatcher extends ChangeNotifier {
  CareWatcher(this._records, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final RecordRepository _records;
  final DateTime Function() _now;

  StreamSubscription<RecordsState>? _sub;
  Set<String>? _ids;
  List<Pet> _pets = const [];
  RecordsState _state = const RecordsLoading();
  bool _disposed = false;

  DateTime get today => todayDate(_now());

  /// Watches the records of the living pets in [pets]. Only a different
  /// set of pet ids starts a new read.
  void follow(Iterable<Pet> pets) {
    _pets = [
      for (final Pet p in pets)
        if (!p.passedAway) p,
    ];
    final Set<String> ids = {for (final Pet p in _pets) p.id};
    if (_ids != null && setEquals(ids, _ids)) return;
    _ids = ids;
    _sub?.cancel();
    _state = const RecordsLoading();
    _sub = _records.watchRecords(ids).listen((RecordsState state) {
      _state = state;
      if (!_disposed) notifyListeners();
    });
  }

  bool get loading => _state is RecordsLoading;

  PetException? get error => switch (_state) {
    RecordsFailed(:final error) => error,
    _ => null,
  };

  Map<String, List<PetRecord>> get byPet => switch (_state) {
    RecordsReady(:final byPet) => byPet,
    _ => const {},
  };

  /// Records are known (not loading, no read error).
  bool get _ready => _state is RecordsReady;

  /// The open items of [pet], most urgent first (none until the records
  /// are known, so a read error never shows a false BR-15 prompt).
  List<CareItem> itemsFor(Pet pet) {
    if (!_ready || pet.passedAway) return const [];
    return careItemsOf(pet, byPet[pet.id] ?? const [], today);
  }

  /// Every living pet's open items, most urgent first.
  List<CareItem> get allItems {
    if (!_ready) return const [];
    final List<CareItem> items = [for (final Pet p in _pets) ...itemsFor(p)]
      ..sort(compareCare);
    return items;
  }

  /// Home progress for this month.
  ({int done, int total}) get progress =>
      _ready ? monthProgress(byPet, _pets, today) : (done: 0, total: 0);

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    super.dispose();
  }
}
