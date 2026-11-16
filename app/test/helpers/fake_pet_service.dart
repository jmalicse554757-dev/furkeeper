import 'dart:async';

import 'package:furkeeper/data/services/pet_firestore_service.dart';
import 'package:furkeeper/data/services/service_exception.dart';

/// One write the repository asked for.
class PetServiceCall {
  PetServiceCall(this.method, this.args);

  final String method;
  final Map<String, Object?> args;
}

/// In-memory [PetFirestoreService]: tests push snapshots per uid and see
/// every write. Writes finish at once unless [hold] or [failWith] is set.
class FakePetFirestoreService implements PetFirestoreService {
  FakePetFirestoreService({List<String>? events}) : events = events ?? [];

  /// Every step, in order (shared with FakePetPhotoService).
  final List<String> events;

  final Map<String, StreamController<PetsSnapshot>> _streams = {};
  final List<PetServiceCall> calls = [];
  int _nextId = 1;

  /// Uids with an open [watchPets] listener.
  final Set<String> listening = {};

  /// While set, writes wait for it (complete it, or complete with an error).
  Completer<void>? hold;

  /// Makes writes fail at once with this Firestore error code.
  String? failWith;

  /// What [petPendingLocally] and [counterPendingLocally] answer.
  bool pendingLocally = false;

  /// Record ids [recordIds] returns.
  List<String> records = const [];

  /// While set, [recordIds] waits for it.
  Completer<List<String>>? holdRecords;

  StreamController<PetsSnapshot> _stream(String uid) => _streams.putIfAbsent(
    uid,
    () => StreamController<PetsSnapshot>.broadcast(
      onListen: () => listening.add(uid),
      onCancel: () => listening.remove(uid),
    ),
  );

  /// Sends a pets snapshot to [uid]'s listeners.
  void emit(String uid, List<PetDoc> docs, {bool fromCache = false}) =>
      _stream(uid).add(PetsSnapshot(docs: docs, fromCache: fromCache));

  /// Sends a read error to [uid]'s listeners.
  void emitError(String uid, String code) =>
      _stream(uid).addError(ServiceException(ServiceSource.firestore, code));

  List<PetServiceCall> callsTo(String method) =>
      calls.where((c) => c.method == method).toList();

  @override
  Stream<PetsSnapshot> watchPets(String uid) => _stream(uid).stream;

  @override
  String newPetId(String uid) {
    final String id = 'NewPet${(_nextId++).toString().padLeft(14, '0')}';
    events.add('newPetId $id');
    return id;
  }

  Future<void> _write(String method, Map<String, Object?> args) async {
    calls.add(PetServiceCall(method, args));
    events.add('write $method');
    final String? code = failWith;
    if (code != null) {
      throw ServiceException(ServiceSource.firestore, code);
    }
    final Completer<void>? waitFor = hold;
    if (waitFor != null) await waitFor.future;
  }

  @override
  Future<void> addPet({
    required String uid,
    required String petId,
    required Map<String, Object?> pet,
  }) => _write('addPet', {'uid': uid, 'petId': petId, 'pet': pet});

  @override
  Future<void> updatePet({
    required String uid,
    required String petId,
    required Map<String, Object?> set,
    required Set<String> remove,
  }) => _write('updatePet', {
    'uid': uid,
    'petId': petId,
    'set': set,
    'remove': remove,
  });

  @override
  Future<void> setPassedAway({
    required String uid,
    required String petId,
    required bool passedAway,
  }) => _write('setPassedAway', {
    'uid': uid,
    'petId': petId,
    'passedAway': passedAway,
  });

  @override
  Future<List<String>> recordIds({
    required String uid,
    required String petId,
  }) async {
    final Completer<List<String>>? waitFor = holdRecords;
    if (waitFor != null) return waitFor.future;
    return records;
  }

  @override
  Future<void> deletePet({
    required String uid,
    required String petId,
    required List<String> recordIds,
  }) =>
      _write('deletePet', {'uid': uid, 'petId': petId, 'recordIds': recordIds});

  @override
  Future<bool> petPendingLocally({
    required String uid,
    required String petId,
  }) async => pendingLocally;

  @override
  Future<bool> counterPendingLocally(String uid) async => pendingLocally;
}
