import 'dart:async';
import 'dart:io';

import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/data/services/record_firestore_service.dart';
import 'package:furkeeper/data/services/service_exception.dart';

import 'fake_pet_service.dart';

/// In-memory [RecordFirestoreService]: tests push snapshots per uid/pet and
/// see every write. Writes finish at once unless [hold] or [failWith] is set.
class FakeRecordFirestoreService implements RecordFirestoreService {
  FakeRecordFirestoreService({List<String>? events}) : events = events ?? [];

  final List<String> events;
  final Map<String, StreamController<RecordsSnapshot>> _streams = {};
  final List<PetServiceCall> calls = [];
  int _nextId = 1;

  /// "uid/petId" keys with an open listener.
  final Set<String> listening = {};

  Completer<void>? hold;
  String? failWith;

  /// What [recordPendingLocally] answers.
  bool pendingLocally = false;

  StreamController<RecordsSnapshot> _stream(String uid, String petId) =>
      _streams.putIfAbsent(
        '$uid/$petId',
        () => StreamController<RecordsSnapshot>.broadcast(
          onListen: () => listening.add('$uid/$petId'),
          onCancel: () => listening.remove('$uid/$petId'),
        ),
      );

  void emit(
    String uid,
    String petId,
    List<RecordDoc> docs, {
    bool fromCache = false,
  }) => _stream(
    uid,
    petId,
  ).add(RecordsSnapshot(docs: docs, fromCache: fromCache));

  void emitError(String uid, String petId, String code) => _stream(
    uid,
    petId,
  ).addError(ServiceException(ServiceSource.firestore, code));

  List<PetServiceCall> callsTo(String method) =>
      calls.where((c) => c.method == method).toList();

  @override
  Stream<RecordsSnapshot> watchRecords(String uid, String petId) =>
      _stream(uid, petId).stream;

  @override
  String newRecordId(String uid, String petId) {
    final String id = 'NewRec${(_nextId++).toString().padLeft(14, '0')}';
    events.add('newRecordId $id');
    return id;
  }

  Future<void> _write(String method, Map<String, Object?> args) async {
    calls.add(PetServiceCall(method, args));
    events.add('write $method');
    final String? code = failWith;
    if (code != null) throw ServiceException(ServiceSource.firestore, code);
    final Completer<void>? waitFor = hold;
    if (waitFor != null) await waitFor.future;
  }

  @override
  Future<void> addRecord({
    required String uid,
    required String petId,
    required String recordId,
    required Map<String, Object?> record,
  }) => _write('addRecord', {
    'uid': uid,
    'petId': petId,
    'recordId': recordId,
    'record': record,
  });

  @override
  Future<void> updateRecord({
    required String uid,
    required String petId,
    required String recordId,
    required Map<String, Object?> set,
    required Set<String> remove,
  }) => _write('updateRecord', {
    'uid': uid,
    'petId': petId,
    'recordId': recordId,
    'set': set,
    'remove': remove,
  });

  @override
  Future<void> deleteRecord({
    required String uid,
    required String petId,
    required String recordId,
  }) => _write('deleteRecord', {
    'uid': uid,
    'petId': petId,
    'recordId': recordId,
  });

  @override
  Future<void> markDone({
    required String uid,
    required String petId,
    required String recordId,
    required String nextId,
    required Map<String, Object?> next,
  }) => _write('markDone', {
    'uid': uid,
    'petId': petId,
    'recordId': recordId,
    'nextId': nextId,
    'next': next,
  });

  @override
  Future<void> undoMarkDone({
    required String uid,
    required String petId,
    required String recordId,
    required String nextId,
  }) => _write('undoMarkDone', {
    'uid': uid,
    'petId': petId,
    'recordId': recordId,
    'nextId': nextId,
  });

  @override
  Future<bool> recordPendingLocally({
    required String uid,
    required String petId,
    required String recordId,
  }) async => pendingLocally;
}

/// In-memory [RecordPhotoService]; logs steps to [events].
class FakeRecordPhotoService implements RecordPhotoService {
  FakeRecordPhotoService(this.events);

  final List<String> events;

  /// "petId/recordId" → the prepared photo paths saved, oldest first.
  final Map<String, List<String>> saved = {};

  /// Makes [addRecordPhoto] throw.
  bool failSave = false;

  List<String> of(String petId, String recordId) =>
      saved['$petId/$recordId'] ?? const [];

  @override
  Future<List<File>> recordPhotos(String petId, String recordId) async => [
    for (final String path in of(petId, recordId)) File(path),
  ];

  @override
  Future<void> addRecordPhoto(
    String petId,
    String recordId,
    PreparedPhoto photo,
  ) async {
    events.add('addRecordPhoto $recordId');
    if (failSave) throw const FileSystemException('disk full');
    saved.putIfAbsent('$petId/$recordId', () => []).add(photo.path);
  }

  @override
  Future<void> deleteRecordPhoto(
    String petId,
    String recordId,
    File photo,
  ) async {
    events.add('deleteRecordPhoto $recordId');
    saved['$petId/$recordId']?.remove(photo.path);
  }

  @override
  Future<void> deleteRecordPhotos(String petId, String recordId) async {
    events.add('deleteRecordPhotos $recordId');
    saved.remove('$petId/$recordId');
  }

  @override
  Future<void> deletePetRecordPhotos(String petId) async {
    events.add('deletePetRecordPhotos $petId');
    saved.removeWhere((key, _) => key.startsWith('$petId/'));
  }
}
