import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/record/record_repository.dart';
import 'package:furkeeper/ui/pets/pet_delete_queue.dart';
import 'package:furkeeper/utils/care_status.dart';
import 'package:furkeeper/utils/command.dart';

/// One row of a Pet details record tab.
class RecordRowData {
  const RecordRowData(this.record, this.status);

  final PetRecord record;

  /// BR-13; null for a one-off record.
  final CareStatus? status;
}

/// A record tab: the current item of each kind, then older records.
class RecordTabData {
  const RecordTabData({this.current = const [], this.earlier = const []});

  final List<RecordRowData> current;
  final List<RecordRowData> earlier;

  bool get isEmpty => current.isEmpty && earlier.isEmpty;
}

/// The Care tab's filter chips (Dec 9). Flea and tick and heartworm show
/// under All only; Buddy suggestions follow their type.
enum CareFilter {
  all('All', null, 'No care records yet.'),
  vaccines('Vaccines', RecordType.vaccine, 'No vaccine records yet'),
  deworming('Deworming', RecordType.deworming, 'No deworming records yet');

  const CareFilter(this.label, this.type, this.emptyText);

  final String label;

  /// Null = every Care type.
  final RecordType? type;
  final String emptyText;

  /// The empty state's button ("Add vaccine"); null under All.
  String? get addLabel => switch (this) {
    CareFilter.all => null,
    CareFilter.vaccines => 'Add vaccine',
    CareFilter.deworming => 'Add deworming',
  };
}

/// Pet details (screen 7): one pet from the stream, by id.
class PetDetailsViewModel extends ChangeNotifier {
  PetDetailsViewModel({
    required this.petId,
    required this._petRepository,
    required this._recordRepository,
    required this._deleteQueue,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    _deleteQueue.addListener(notifyListeners);
    _sub = _petRepository.watchPets().listen((PetsState state) {
      _state = state;
      notifyListeners();
    });
    _recordSub = _recordRepository.watchRecords({petId}).listen((
      RecordsState state,
    ) {
      _records = state;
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
  final RecordRepository _recordRepository;
  final PetDeleteQueue _deleteQueue;
  final DateTime Function() _now;
  late final StreamSubscription<PetsState> _sub;
  late final StreamSubscription<RecordsState> _recordSub;
  PetsState _state = const PetsLoading();
  RecordsState _records = const RecordsLoading();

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

  // ---------- Records (M4) ----------

  DateTime get today => todayDate(_now());

  bool get recordsLoading => _records is RecordsLoading;

  PetException? get recordsError => switch (_records) {
    RecordsFailed(:final error) => error,
    _ => null,
  };

  /// The pet's records, newest first.
  List<PetRecord> get records => switch (_records) {
    RecordsReady r => r.of(petId),
    _ => const [],
  };

  /// Open care items (BR-13, BR-15), most urgent first.
  List<CareItem> get careItems {
    final Pet? p = pet;
    if (p == null || recordsLoading) return const [];
    return careItemsOf(p, records, today);
  }

  /// "Up to date" stat: null shows "—".
  int? get upToDate =>
      pet?.passedAway == true ? null : upToDatePercent(careItems);

  /// BR-15: the Care tab's "Anti-rabies vaccine · required by law" row.
  bool get needsRabies => careItems.any((i) => i.isRabiesPrompt);

  /// The newest weight entry (a weight record or "weight that day"), else
  /// the pet's own weight.
  double? get latestWeight {
    for (final PetRecord r in records) {
      if (r.weightKg != null) return r.weightKg;
    }
    return pet?.weightKg;
  }

  CareFilter _careFilter = CareFilter.all;

  /// The Care tab's chip (All by default; a new screen starts at All).
  CareFilter get careFilter => _careFilter;

  void setCareFilter(CareFilter filter) {
    if (filter == _careFilter) return;
    _careFilter = filter;
    notifyListeners();
  }

  /// Care and Meds: the newest record of each item, by urgency; older ones
  /// under "Earlier". Visits: all, newest first. Care follows [careFilter].
  RecordTabData tab(RecordTab tab) {
    final RecordType? only = tab == RecordTab.care ? _careFilter.type : null;
    final List<PetRecord> mine = [
      for (final PetRecord r in records)
        if (r.type.tab == tab && (only == null || r.type == only)) r,
    ];
    if (tab == RecordTab.visits || tab == RecordTab.weight) {
      return RecordTabData(
        current: [for (final PetRecord r in mine) RecordRowData(r, null)],
      );
    }
    final Set<String> latest = latestIds(mine);
    final List<RecordRowData> current = [];
    final List<RecordRowData> earlier = [];
    for (final PetRecord r in mine) {
      final bool isLatest = latest.contains(r.id);
      final CareStatus? status = statusOf(r, latest: isLatest, today: today);
      (isLatest ? current : earlier).add(RecordRowData(r, status));
    }
    current.sort((a, b) {
      final int byRank = statusRank(a.status).compareTo(statusRank(b.status));
      if (byRank != 0) return byRank;
      final DateTime? da = a.record.nextDue;
      final DateTime? db = b.record.nextDue;
      if (da != null && db != null && da != db) return da.compareTo(db);
      return b.record.dateGiven.compareTo(a.record.dateGiven);
    });
    return RecordTabData(current: current, earlier: earlier);
  }

  /// Weight chart points, oldest first (weight records and "weight that
  /// day").
  List<({DateTime date, double kg})> get weightPoints => [
    for (final PetRecord r in records.reversed)
      if (r.weightKg != null) (date: r.dateGiven, kg: r.weightKg!),
  ];

  /// The weight tab list: every entry with a weight, newest first.
  List<PetRecord> get weightEntries => [
    for (final PetRecord r in records)
      if (r.weightKg != null) r,
  ];

  /// The type the "Add record" button starts with on each tab (Care: the
  /// chip's type, or the form's default under All; Info: the default).
  RecordType? fabType(RecordTab? tab) => switch (tab) {
    RecordTab.care => _careFilter.type,
    RecordTab.meds => RecordType.medication,
    RecordTab.visits => RecordType.vetVisit,
    RecordTab.weight => RecordType.weight,
    _ => null,
  };

  @override
  void dispose() {
    _recordSub.cancel();
    _sub.cancel();
    _deleteQueue.removeListener(notifyListeners);
    markPassedAway.dispose();
    undoPassedAway.dispose();
    super.dispose();
  }
}
