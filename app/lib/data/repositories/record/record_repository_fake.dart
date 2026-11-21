import 'dart:async';
import 'dart:io';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/record/record_firestore_mapping.dart';
import 'package:furkeeper/data/repositories/record/record_repository.dart';
import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/utils/result.dart';
import 'package:furkeeper/utils/streams.dart';

/// In-memory records for tests. Not wired into the app.
class RecordRepositoryFake implements RecordRepository {
  RecordRepositoryFake({
    List<PetRecord> records = const [],
    RecordsState? state,
  }) : _records = List.of(records),
       _forcedState = state;

  final List<PetRecord> _records;
  final StreamController<void> _changes = StreamController.broadcast();
  int _nextId = 1;

  RecordsState? _forcedState;

  /// Makes the next write fail with this error (then it's cleared).
  PetError? failNext;

  /// Writes return `pendingSync: true` while this is true.
  bool pendingSync = false;

  /// While set, writes wait for it.
  Completer<void>? gate;

  /// How many times each method was called.
  final Map<String, int> calls = {};

  /// Record id → how many photos it has.
  final Map<String, int> photoCount = {};

  List<PetRecord> get records => List.unmodifiable(_records);

  RecordsState _state(Set<String> petIds) {
    final RecordsState? forced = _forcedState;
    if (forced != null) return forced;
    return RecordsReady({
      for (final String id in petIds)
        id: List.unmodifiable(
          _records.where((r) => r.petId == id).toList()..sort(compareRecords),
        ),
    });
  }

  /// Shows [state] (or the records again when null).
  void setState(RecordsState? state) {
    _forcedState = state;
    _changes.add(null);
  }

  /// Replaces the records (as if another phone changed them).
  void replaceAll(List<PetRecord> records) {
    _records
      ..clear()
      ..addAll(records);
    _changes.add(null);
  }

  @override
  Stream<RecordsState> watchRecords(Set<String> petIds) {
    final Set<String> ids = Set.of(petIds);
    return currentThenChanges(
      () => _state(ids),
      _changes.stream.map((_) => _state(ids)),
    );
  }

  Future<Result<RecordWrite>?> _enter(String method, Pet pet) async {
    calls.update(method, (n) => n + 1, ifAbsent: () => 1);
    final Completer<void>? waitFor = gate;
    if (waitFor != null) await waitFor.future;
    final PetError? error = failNext;
    if (error != null) {
      failNext = null;
      return Result.error(PetException(error));
    }
    if (pet.passedAway) {
      return const Result.error(PetException(PetError.passedAway));
    }
    return null;
  }

  Result<RecordWrite> _ok(String id) =>
      Result.ok(RecordWrite(recordId: id, pendingSync: pendingSync));

  String _newId() => 'FakeRecord${(_nextId++).toString().padLeft(10, '0')}';

  PetRecord _fromDraft(String id, String petId, RecordDraft draft) =>
      recordFromMap(id, petId, {
        ...newRecordToMap(draft),
        RecordFields.createdAt: DateTime.now(),
        RecordFields.updatedAt: DateTime.now(),
      })!;

  @override
  Future<List<File>> photosFor(String petId, String recordId) async => [
    for (int i = 0; i < (photoCount[recordId] ?? 0); i++)
      File('pets/$petId/records/${recordId}_$i.jpg'),
  ];

  @override
  Future<Result<RecordWrite>> addRecord(
    Pet pet,
    RecordDraft draft, {
    List<PreparedPhoto> photos = const [],
  }) async {
    final Result<RecordWrite>? stop = await _enter('addRecord', pet);
    if (stop != null) return stop;
    final String id = _newId();
    _records.add(_fromDraft(id, pet.id, draft));
    if (photos.isNotEmpty) photoCount[id] = photos.length;
    _changes.add(null);
    return _ok(id);
  }

  @override
  Future<Result<RecordWrite>> updateRecord(
    Pet pet,
    PetRecord record,
    RecordDraft draft, {
    RecordPhotoEdit? photos,
  }) async {
    final Result<RecordWrite>? stop = await _enter('updateRecord', pet);
    if (stop != null) return stop;
    final int index = _records.indexWhere((r) => r.id == record.id);
    if (index == -1) {
      return const Result.error(PetException(PetError.unknown));
    }
    final PetRecord old = _records[index];
    _records[index] = _fromDraft(
      record.id,
      pet.id,
      draft,
    ).copyWith(createdAt: old.createdAt, doneAt: old.doneAt);
    if (photos != null) {
      photoCount[record.id] = photos.keep.length + photos.add.length;
    }
    _changes.add(null);
    return _ok(record.id);
  }

  @override
  Future<Result<RecordWrite>> deleteRecord(Pet pet, PetRecord record) async {
    final Result<RecordWrite>? stop = await _enter('deleteRecord', pet);
    if (stop != null) return stop;
    _records.removeWhere((r) => r.id == record.id);
    photoCount.remove(record.id);
    _changes.add(null);
    return _ok(record.id);
  }

  @override
  Future<Result<RecordWrite>> undoMarkDone(
    Pet pet,
    PetRecord record,
    String nextId,
  ) async {
    final Result<RecordWrite>? stop = await _enter('undoMarkDone', pet);
    if (stop != null) return stop;
    final int index = _records.indexWhere((r) => r.id == record.id);
    if (index != -1) _records[index] = _records[index].copyWith(doneAt: null);
    _records.removeWhere((r) => r.id == nextId);
    _changes.add(null);
    return _ok(record.id);
  }

  @override
  Future<Result<RecordWrite>> markDone(
    Pet pet,
    PetRecord record,
    RecordDraft next,
  ) async {
    final Result<RecordWrite>? stop = await _enter('markDone', pet);
    if (stop != null) return stop;
    final int index = _records.indexWhere((r) => r.id == record.id);
    if (index == -1) {
      return const Result.error(PetException(PetError.unknown));
    }
    _records[index] = _records[index].copyWith(doneAt: DateTime.now());
    final String id = _newId();
    _records.add(_fromDraft(id, pet.id, next));
    _changes.add(null);
    return _ok(id);
  }
}
