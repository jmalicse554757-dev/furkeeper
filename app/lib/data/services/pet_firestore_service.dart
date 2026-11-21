import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:furkeeper/data/services/service_exception.dart';

/// The most record deletes in one batch of a pet delete (a batch holds up
/// to 500 writes; the last one also has the pet and the counter).
const int recordDeleteChunk = 450;

/// One pet document. Timestamps are already DateTime; a server timestamp
/// that is still pending is null (the stream API has no "estimate" option).
class PetDoc {
  const PetDoc({
    required this.id,
    required this.data,
    required this.hasPendingWrites,
  });

  final String id;
  final Map<String, Object?> data;

  /// True while this phone has a change to it that the server hasn't
  /// confirmed yet.
  final bool hasPendingWrites;
}

/// One read of `users/{uid}/pets`.
class PetsSnapshot {
  const PetsSnapshot({required this.docs, required this.fromCache});

  final List<PetDoc> docs;

  /// True when the list came from the phone's cache, not the server.
  final bool fromCache;
}

/// Firestore access for `users/{uid}/pets` and the user's pet counter.
/// No logic: the repository decides what to write; this class only builds
/// the batches the Rules require (server timestamps, petCount +/-1 with
/// lastPetId, BR-07).
abstract interface class PetFirestoreService {
  /// Includes metadata changes, so cache → server and pending → confirmed
  /// are both seen.
  Stream<PetsSnapshot> watchPets(String uid);

  /// A new random document id (no network). The photo file is named after
  /// it before the pet is written.
  String newPetId(String uid);

  /// One batch: the pet (+ createdAt/updatedAt) and the counter +1.
  Future<void> addPet({
    required String uid,
    required String petId,
    required Map<String, Object?> pet,
  });

  /// Updates [set] (+ updatedAt) and removes the [remove] keys.
  Future<void> updatePet({
    required String uid,
    required String petId,
    required Map<String, Object?> set,
    required Set<String> remove,
  });

  /// BR-10: passedAway + passedAwayAt (server time), or both removed.
  Future<void> setPassedAway({
    required String uid,
    required String petId,
    required bool passedAway,
  });

  /// The ids of the pet's health records (none before M4).
  Future<List<String>> recordIds({required String uid, required String petId});

  /// BR-09: the records in batches of up to [recordDeleteChunk], the last
  /// one together with the pet and the counter -1. All batches are sent at
  /// once (the phone applies them in order, so this works offline too).
  Future<void> deletePet({
    required String uid,
    required String petId,
    required List<String> recordIds,
  });

  /// True when the phone's cache has the pet with an unconfirmed change.
  Future<bool> petPendingLocally({required String uid, required String petId});

  /// True when the phone's cache has an unconfirmed change to the user doc
  /// (the pet counter of an add or delete).
  Future<bool> counterPendingLocally(String uid);
}

class FirestorePetService implements PetFirestoreService {
  FirestorePetService(this._db);

  final FirebaseFirestore _db;

  DocumentReference<Map<String, Object?>> _userDoc(String uid) =>
      _db.collection('users').doc(uid);

  CollectionReference<Map<String, Object?>> _pets(String uid) =>
      _userDoc(uid).collection('pets');

  static Object? _plain(Object? value) {
    if (value is Timestamp) return value.toDate();
    return value;
  }

  static Map<String, Object?> _plainMap(Map<String, Object?> data) => {
    for (final MapEntry<String, Object?> e in data.entries)
      e.key: _plain(e.value),
  };

  static ServiceException _mapped(FirebaseException error) =>
      ServiceException(ServiceSource.firestore, error.code);

  @override
  Stream<PetsSnapshot> watchPets(String uid) {
    return _pets(uid)
        .snapshots(includeMetadataChanges: true)
        .map(
          (snapshot) => PetsSnapshot(
            docs: [
              for (final doc in snapshot.docs)
                PetDoc(
                  id: doc.id,
                  data: _plainMap(doc.data()),
                  hasPendingWrites: doc.metadata.hasPendingWrites,
                ),
            ],
            fromCache: snapshot.metadata.isFromCache,
          ),
        )
        .transform(
          StreamTransformer.fromHandlers(
            handleError: (Object error, StackTrace stack, EventSink sink) {
              sink.addError(
                error is FirebaseException ? _mapped(error) : error,
                stack,
              );
            },
          ),
        );
  }

  @override
  String newPetId(String uid) => _pets(uid).doc().id;

  Future<void> _commit(WriteBatch batch) async {
    try {
      await batch.commit();
    } on FirebaseException catch (error) {
      throw _mapped(error);
    }
  }

  @override
  Future<void> addPet({
    required String uid,
    required String petId,
    required Map<String, Object?> pet,
  }) {
    final WriteBatch batch = _db.batch()
      ..set(_pets(uid).doc(petId), {
        ...pet,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      })
      ..update(_userDoc(uid), {
        'petCount': FieldValue.increment(1),
        'lastPetId': petId,
      });
    return _commit(batch);
  }

  @override
  Future<void> updatePet({
    required String uid,
    required String petId,
    required Map<String, Object?> set,
    required Set<String> remove,
  }) {
    final WriteBatch batch = _db.batch()
      ..update(_pets(uid).doc(petId), {
        ...set,
        for (final String key in remove) key: FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    return _commit(batch);
  }

  @override
  Future<void> setPassedAway({
    required String uid,
    required String petId,
    required bool passedAway,
  }) {
    final WriteBatch batch = _db.batch()
      ..update(_pets(uid).doc(petId), {
        'passedAway': passedAway,
        'passedAwayAt': passedAway
            ? FieldValue.serverTimestamp()
            : FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    return _commit(batch);
  }

  @override
  Future<List<String>> recordIds({
    required String uid,
    required String petId,
  }) async {
    try {
      final snapshot = await _pets(uid).doc(petId).collection('records').get();
      return [for (final doc in snapshot.docs) doc.id];
    } on FirebaseException catch (error) {
      throw _mapped(error);
    }
  }

  @override
  Future<void> deletePet({
    required String uid,
    required String petId,
    required List<String> recordIds,
  }) async {
    final DocumentReference<Map<String, Object?>> pet = _pets(uid).doc(petId);
    final List<Future<void>> commits = [];
    WriteBatch batch = _db.batch();
    int inBatch = 0;
    for (final String id in recordIds) {
      if (inBatch == recordDeleteChunk) {
        commits.add(_commit(batch));
        batch = _db.batch();
        inBatch = 0;
      }
      batch.delete(pet.collection('records').doc(id));
      inBatch++;
    }
    batch
      ..delete(pet)
      ..update(_userDoc(uid), {
        'petCount': FieldValue.increment(-1),
        'lastPetId': petId,
      });
    commits.add(_commit(batch));
    await Future.wait(commits);
  }

  @override
  Future<bool> petPendingLocally({
    required String uid,
    required String petId,
  }) async {
    try {
      final snapshot = await _pets(uid)
          .doc(petId)
          .get(const GetOptions(source: Source.cache));
      return snapshot.exists && snapshot.metadata.hasPendingWrites;
    } on FirebaseException {
      return false; // not in the cache
    }
  }

  @override
  Future<bool> counterPendingLocally(String uid) async {
    try {
      final snapshot = await _userDoc(uid)
          .get(const GetOptions(source: Source.cache));
      return snapshot.exists && snapshot.metadata.hasPendingWrites;
    } on FirebaseException {
      return false;
    }
  }
}
