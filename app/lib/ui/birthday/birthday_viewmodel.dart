import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/repositories/birthday/birthday_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/record/record_repository.dart';
import 'package:furkeeper/utils/birthday.dart';

/// D8: the birthday or monthly (months 1-11) celebration of one pet (from
/// Home on the first open of the day, or from the birthday reminder).
class BirthdayViewModel extends ChangeNotifier {
  BirthdayViewModel({
    required this.petId,
    required PetRepository petRepository,
    required RecordRepository recordRepository,
    required this._birthdays,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now,
       _records = recordRepository {
    _petSub = petRepository.watchPets().listen(_onPets);
  }

  final String petId;
  final RecordRepository _records;
  final BirthdayRepository _birthdays;
  final DateTime Function() _clock;
  StreamSubscription<PetsState>? _petSub;
  StreamSubscription<RecordsState>? _recordSub;

  bool _loaded = false;
  Pet? _pet;
  List<PetRecord>? _petRecords;
  bool _marked = false;
  bool _disposed = false;

  /// False while the pets are loading.
  bool get loaded => _loaded;

  Pet? get pet => _pet;

  /// Today's birthday or monthly milestone (months 1-11), or null.
  Milestone? get milestone {
    final Pet? p = _pet;
    return p == null ? null : milestoneToday(p, _clock());
  }

  /// True when there's a milestone to celebrate today (living pet, birth
  /// date saved). Otherwise the screen opens Pet details instead.
  bool get celebrate => milestone != null;

  /// The card rows; null until the records are in (rows hidden).
  BirthdayStats? get stats {
    final Pet? p = _pet;
    final List<PetRecord>? records = _petRecords;
    final Milestone? m = milestone;
    if (p == null || records == null || m == null) return null;
    return BirthdayStats.of(p, records, _clock(), monthly: m.monthly);
  }

  void _onPets(PetsState state) {
    if (state is PetsFailed) {
      _loaded = true;
      notifyListeners();
      return;
    }
    if (state is! PetsReady) return;
    _loaded = true;
    _pet = state.pets.where((p) => p.id == petId).firstOrNull;
    if (_pet != null && _recordSub == null) {
      _recordSub = _records.watchRecords({petId}).listen((s) {
        if (s is RecordsReady) {
          _petRecords = s.byPet[petId] ?? const [];
          notifyListeners();
        }
      });
    }
    if (!_marked && _pet != null) {
      // One clock read: the key matches the milestone on screen even if
      // midnight passes before the write.
      final DateTime now = _clock();
      final Milestone? m = milestoneToday(_pet!, now);
      if (m != null) {
        _marked = true;
        unawaited(_markSeen(now.year, m.monthly ? now.month : null));
      }
    }
    notifyListeners();
  }

  /// [month] null = the birthday key, else that month's monthly key.
  Future<void> _markSeen(int year, int? month) async {
    try {
      await _birthdays.markSeen(petId, year, month: month);
    } on Object {
      // A missed flag only means the card may show once more.
    }
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _petSub?.cancel();
    _recordSub?.cancel();
    super.dispose();
  }
}
