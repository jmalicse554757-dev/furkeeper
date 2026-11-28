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

  /// Updates [fields] of `users/{uid}` (dotted paths like "settings.buddy")
  /// and removes the [remove] fields, in one write.
  Future<void> updateUser(
    String uid,
    Map<String, Object?> fields, {
    Set<String> remove = const {},
  });

  /// BR-34: one batch: `settings.{key}` = [value] and a new
  /// `consentChanges/{autoId}` {key, value, at: server time}.
  Future<void> setOptionalConsent({
    required String uid,
    required String key,
    required bool value,
  });

  /// BR-36: `deletionRequestedAt` = server time ([requested]) or removed.
  /// The request runs as a transaction, so it fails at once when offline
  /// instead of waiting in the queue (it must reach the server before the
  /// app signs out). Clearing is a normal update (it may queue).
  Future<void> setDeletionRequested(String uid, {required bool requested});

  /// `consents/{version}.acceptedAt`, or null when missing or unreadable.
  Future<DateTime?> consentAcceptedAt(String uid, String version);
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
  Future<void> updateUser(
    String uid,
    Map<String, Object?> fields, {
    Set<String> remove = const {},
  }) async {
    try {
      await _userDoc(uid).update({
        ...fields,
        for (final String key in remove) key: FieldValue.delete(),
      });
    } on FirebaseException catch (error) {
      throw ServiceException(ServiceSource.firestore, error.code);
    }
  }

  @override
  Future<void> setOptionalConsent({
    required String uid,
    required String key,
    required bool value,
  }) {
    final WriteBatch batch = _db.batch()
      ..update(_userDoc(uid), {'settings.$key': value})
      ..set(_userDoc(uid).collection('consentChanges').doc(), {
        'key': key,
        'value': value,
        'at': FieldValue.serverTimestamp(),
      });
    return _commit(batch);
  }

  @override
  Future<void> setDeletionRequested(
    String uid, {
    required bool requested,
  }) async {
    try {
      if (!requested) {
        await _userDoc(uid)
            .update({'deletionRequestedAt': FieldValue.delete()});
        return;
      }
      await _db.runTransaction((Transaction tx) async {
        final DocumentSnapshot<Map<String, Object?>> user = await tx.get(
          _userDoc(uid),
        );
        if (!user.exists) {
          throw FirebaseException(plugin: 'cloud_firestore', code: 'not-found');
        }
        tx.update(_userDoc(uid), {
          'deletionRequestedAt': FieldValue.serverTimestamp(),
        });
      }, maxAttempts: 1);
    } on FirebaseException catch (error) {
      throw ServiceException(ServiceSource.firestore, error.code);
    }
  }

  @override
  Future<DateTime?> consentAcceptedAt(String uid, String version) async {
    try {
      final DocumentSnapshot<Map<String, Object?>> snapshot = await _consentDoc(
        uid,
        version,
      ).get();
      final Object? at = snapshot.data()?['acceptedAt'];
      return at is Timestamp ? at.toDate() : null;
    } on FirebaseException {
      return null;
    }
  }
}
