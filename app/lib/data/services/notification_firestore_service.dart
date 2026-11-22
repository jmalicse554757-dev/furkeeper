import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:furkeeper/data/services/pet_firestore_service.dart';
import 'package:furkeeper/data/services/service_exception.dart';

/// Firestore access for `users/{uid}/notifications` (M5 "Updates"). Admin
/// scripts write them; the app reads them and changes only `read`.
abstract interface class NotificationFirestoreService {
  /// The newest 50, newest first.
  Stream<List<PetDoc>> watch(String uid);

  Future<void> setRead({
    required String uid,
    required String id,
    required bool read,
  });
}

class FirestoreNotificationService implements NotificationFirestoreService {
  FirestoreNotificationService(this._db);

  final FirebaseFirestore _db;

  CollectionReference<Map<String, Object?>> _col(String uid) =>
      _db.collection('users').doc(uid).collection('notifications');

  static Object? _plain(Object? value) =>
      value is Timestamp ? value.toDate() : value;

  @override
  Stream<List<PetDoc>> watch(String uid) => _col(uid)
      .orderBy('createdAt', descending: true)
      .limit(50)
      .snapshots()
      .map(
        (snapshot) => [
          for (final doc in snapshot.docs)
            PetDoc(
              id: doc.id,
              data: {
                for (final MapEntry<String, Object?> e in doc.data().entries)
                  e.key: _plain(e.value),
              },
              hasPendingWrites: doc.metadata.hasPendingWrites,
            ),
        ],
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

  @override
  Future<void> setRead({
    required String uid,
    required String id,
    required bool read,
  }) async {
    try {
      await _col(uid).doc(id).update({'read': read});
    } on FirebaseException catch (error) {
      throw ServiceException(ServiceSource.firestore, error.code);
    }
  }
}
