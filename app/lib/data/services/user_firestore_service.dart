import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:furkeeper/data/services/service_exception.dart';

/// One read of `users/{uid}`. [data] is null when the doc doesn't exist.
/// Timestamps are already DateTime.
class UserDocSnapshot {
  const UserDocSnapshot({required this.data, required this.fromCache});

  final Map<String, Object?>? data;

  /// True when the value came from the phone's cache, not the server.
  final bool fromCache;
}

/// Firestore access for `users/{uid}` and its consents. No logic: the
/// repository decides what to write; this class only adds the server
/// timestamps the Rules require (`createdAt`, `acceptedAt` == request.time).
abstract interface class UserFirestoreService {
  /// Includes metadata changes, so a "missing from cache" snapshot is
  /// followed by the server's answer even when the data didn't change.
  Stream<UserDocSnapshot> watchUser(String uid);

  /// One batch: `consents/{version}` (+ acceptedAt) and `users/{uid}`
  /// (+ createdAt). Rules: the user doc needs its consent in the same write.
  Future<void> createUserWithConsent({
    required String uid,
    required String version,
    required Map<String, Object?> user,
    required Map<String, Object?> consent,
  });

  /// One batch: `consents/{version}` (+ acceptedAt) and an update of
  /// `users/{uid}` with [userUpdate] (BR-05).
  Future<void> acceptPolicy({
    required String uid,
    required String version,
    required Map<String, Object?> consent,
    required Map<String, Object?> userUpdate,
  });

  /// Updates [fields] of `users/{uid}` (dotted paths like "settings.buddy").
  Future<void> updateUser(String uid, Map<String, Object?> fields);
}

class FirestoreUserService implements UserFirestoreService {
  FirestoreUserService(this._db);

  final FirebaseFirestore _db;

  DocumentReference<Map<String, Object?>> _userDoc(String uid) =>
      _db.collection('users').doc(uid);

  DocumentReference<Map<String, Object?>> _consentDoc(
    String uid,
    String version,
  ) => _userDoc(uid).collection('consents').doc(version);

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

  @override
  Stream<UserDocSnapshot> watchUser(String uid) {
    return _userDoc(uid)
        .snapshots(includeMetadataChanges: true)
        .map(
          (snapshot) => UserDocSnapshot(
            data: snapshot.exists
                ? _plain(snapshot.data()) as Map<String, Object?>
                : null,
            fromCache: snapshot.metadata.isFromCache,
          ),
        )
        .transform(
          StreamTransformer.fromHandlers(
            handleError: (Object error, StackTrace stack, EventSink sink) {
              sink.addError(
                error is FirebaseException
                    ? ServiceException(ServiceSource.firestore, error.code)
                    : error,
                stack,
              );
            },
          ),
        );
  }

  Future<void> _commit(WriteBatch batch) async {
    try {
      await batch.commit();
    } on FirebaseException catch (error) {
      throw ServiceException(ServiceSource.firestore, error.code);
    }
  }

  @override
  Future<void> createUserWithConsent({
    required String uid,
    required String version,
    required Map<String, Object?> user,
    required Map<String, Object?> consent,
  }) {
    final WriteBatch batch = _db.batch()
      ..set(_consentDoc(uid, version), {
        ...consent,
        'acceptedAt': FieldValue.serverTimestamp(),
      })
      ..set(_userDoc(uid), {
        ...user,
        'createdAt': FieldValue.serverTimestamp(),
      });
    return _commit(batch);
  }

  @override
  Future<void> acceptPolicy({
    required String uid,
    required String version,
    required Map<String, Object?> consent,
    required Map<String, Object?> userUpdate,
  }) {
    final WriteBatch batch = _db.batch()
      ..set(_consentDoc(uid, version), {
        ...consent,
        'acceptedAt': FieldValue.serverTimestamp(),
      })
      ..update(_userDoc(uid), userUpdate);
    return _commit(batch);
  }

  @override
  Future<void> updateUser(String uid, Map<String, Object?> fields) async {
    try {
      await _userDoc(uid).update(fields);
    } on FirebaseException catch (error) {
      throw ServiceException(ServiceSource.firestore, error.code);
    }
  }
}
