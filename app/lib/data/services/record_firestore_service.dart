import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:furkeeper/data/services/service_exception.dart';

/// One record document. Timestamps are already DateTime; a pending server
/// timestamp is null.
class RecordDoc {
  const RecordDoc({
    required this.id,
    required this.data,
    this.hasPendingWrites = false,
  });

  final String id;
  final Map<String, Object?> data;
  final bool hasPendingWrites;
}

/// One read of `users/{uid}/pets/{petId}/records`.
class RecordsSnapshot {
  const RecordsSnapshot({required this.docs, this.fromCache = false});

  final List<RecordDoc> docs;
  final bool fromCache;
}

/// Firestore access for a pet's health records. No logic: the repository
/// decides what to write; this class adds the server timestamps the Rules
/// require.
abstract interface class RecordFirestoreService {
  /// Includes metadata changes (cache → server, pending → confirmed).
  Stream<RecordsSnapshot> watchRecords(String uid, String petId);

  /// A new random document id (no network). Photo files are named after it
  /// before the record is written.
  String newRecordId(String uid, String petId);

  /// The record + createdAt/updatedAt.
  Future<void> addRecord({
    required String uid,
    required String petId,
    required String recordId,
    required Map<String, Object?> record,
  });

  /// Updates [set] (+ updatedAt) and removes the [remove] keys.
  Future<void> updateRecord({
    required String uid,
    required String petId,
    required String recordId,
    required Map<String, Object?> set,
    required Set<String> remove,
  });

  Future<void> deleteRecord({
    required String uid,
    required String petId,
    required String recordId,
  });

  /// BR-14, one batch: the old record gets doneAt, and [next] is added as
  /// [nextId].
  Future<void> markDone({
    required String uid,
    required String petId,
    required String recordId,
    required String nextId,
    required Map<String, Object?> next,
  });

  /// Undo of [markDone], one batch: doneAt removed from [recordId] and
  /// [nextId] deleted.
  Future<void> undoMarkDone({
    required String uid,
    required String petId,
    required String recordId,
    required String nextId,
  });

  /// True when the phone's cache has the record with an unconfirmed change.
  Future<bool> recordPendingLocally({
    required String uid,
    required String petId,
    required String recordId,
  });
}

class FirestoreRecordService implements RecordFirestoreService {
  FirestoreRecordService(this._db);

  final FirebaseFirestore _db;

  CollectionReference<Map<String, Object?>> _records(
    String uid,
    String petId,
  ) => _db
      .collection('users')
      .doc(uid)
      .collection('pets')
      .doc(petId)
      .collection('records');

  static Object? _plain(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is Map) {
      return {
        for (final MapEntry<Object?, Object?> e in value.entries)
          e.key.toString(): _plain(e.value),
      };
    }
    return value;
  }

  static ServiceException _mapped(FirebaseException error) =>
      ServiceException(ServiceSource.firestore, error.code);

  @override
  Stream<RecordsSnapshot> watchRecords(String uid, String petId) {
    return _records(uid, petId)
        .snapshots(includeMetadataChanges: true)
        .map(
          (snapshot) => RecordsSnapshot(
            docs: [
              for (final doc in snapshot.docs)
                RecordDoc(
                  id: doc.id,
                  data: {
                    for (final MapEntry<String, Object?> e
                        in doc.data().entries)
                      e.key: _plain(e.value),
                  },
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
  String newRecordId(String uid, String petId) => _records(uid, petId).doc().id;

  Future<void> _commit(WriteBatch batch) async {
    try {
      await batch.commit();
    } on FirebaseException catch (error) {
      throw _mapped(error);
    }
  }

  @override
  Future<void> addRecord({
    required String uid,
    required String petId,
    required String recordId,
    required Map<String, Object?> record,
  }) {
    final WriteBatch batch = _db.batch()
      ..set(_records(uid, petId).doc(recordId), {
        ...record,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    return _commit(batch);
  }

  @override
  Future<void> updateRecord({
    required String uid,
    required String petId,
    required String recordId,
    required Map<String, Object?> set,
    required Set<String> remove,
  }) {
    final WriteBatch batch = _db.batch()
      ..update(_records(uid, petId).doc(recordId), {
        ...set,
        for (final String key in remove) key: FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    return _commit(batch);
  }

  @override
  Future<void> deleteRecord({
    required String uid,
    required String petId,
    required String recordId,
  }) {
    final WriteBatch batch = _db.batch()
      ..delete(_records(uid, petId).doc(recordId));
    return _commit(batch);
  }

  @override
  Future<void> markDone({
    required String uid,
    required String petId,
    required String recordId,
    required String nextId,
    required Map<String, Object?> next,
  }) {
    final WriteBatch batch = _db.batch()
      ..update(_records(uid, petId).doc(recordId), {
        'doneAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      })
      ..set(_records(uid, petId).doc(nextId), {
        ...next,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    return _commit(batch);
  }

  @override
  Future<void> undoMarkDone({
    required String uid,
    required String petId,
    required String recordId,
    required String nextId,
  }) {
    final WriteBatch batch = _db.batch()
      ..update(_records(uid, petId).doc(recordId), {
        'doneAt': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      })
      ..delete(_records(uid, petId).doc(nextId));
    return _commit(batch);
  }

  @override
  Future<bool> recordPendingLocally({
    required String uid,
    required String petId,
    required String recordId,
  }) async {
    try {
      final snapshot = await _records(
        uid,
        petId,
      ).doc(recordId).get(const GetOptions(source: Source.cache));
      return snapshot.exists && snapshot.metadata.hasPendingWrites;
    } on FirebaseException {
      return false;
    }
  }
}
