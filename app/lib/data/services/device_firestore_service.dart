import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:furkeeper/data/services/service_exception.dart';

/// One `users/{uid}/devices/{deviceId}` doc, without Firebase types.
class DeviceDoc {
  const DeviceDoc({
    required this.id,
    required this.model,
    required this.appVersion,
    required this.signedInAt,
    required this.lastSeenAt,
    required this.revoked,
  });

  final String id;
  final String model;
  final String appVersion;

  /// Null only while this phone's own write waits for the server time.
  final DateTime? signedInAt;
  final DateTime? lastSeenAt;
  final bool revoked;
}

/// Firestore access for the device list (BR-06). No logic: the repository
/// decides; this class adds the server times the Rules require.
abstract interface class DeviceFirestoreService {
  /// All of the user's devices, from the server.
  Future<List<DeviceDoc>> listDevices(String uid);

  /// This phone's own device doc (null when missing).
  Stream<DeviceDoc?> watchDevice(String uid, String deviceId);

  /// A fresh sign-in on this phone: the whole doc, signedInAt = lastSeenAt
  /// = server time, revoked false (Rules: needs a sign-in ≤ 5 min ago).
  Future<void> signIn(
    String uid,
    String deviceId, {
    required String model,
    required String appVersion,
  });

  /// This phone checks in: lastSeenAt = server time (+ model, appVersion).
  Future<void> checkIn(
    String uid,
    String deviceId, {
    required String model,
    required String appVersion,
  });

  /// Marks these devices `revoked: true`, in one batch.
  Future<void> revoke(String uid, Iterable<String> deviceIds);

  /// Removes this phone's doc (plain sign-out: it no longer counts).
  Future<void> remove(String uid, String deviceId);
}

class FirestoreDeviceService implements DeviceFirestoreService {
  FirestoreDeviceService(this._db);

  final FirebaseFirestore _db;

  CollectionReference<Map<String, Object?>> _devices(String uid) =>
      _db.collection('users').doc(uid).collection('devices');

  static DateTime? _time(Object? v) => v is Timestamp ? v.toDate() : null;

  static DeviceDoc _doc(DocumentSnapshot<Map<String, Object?>> snapshot) {
    final Map<String, Object?> d = snapshot.data() ?? const {};
    return DeviceDoc(
      id: snapshot.id,
      model: d['model'] as String? ?? '',
      appVersion: d['appVersion'] as String? ?? '',
      signedInAt: _time(d['signedInAt']),
      lastSeenAt: _time(d['lastSeenAt']),
      revoked: d['revoked'] == true,
    );
  }

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on FirebaseException catch (error) {
      throw ServiceException(ServiceSource.firestore, error.code);
    }
  }

  @override
  Future<List<DeviceDoc>> listDevices(String uid) => _guard(() async {
    final QuerySnapshot<Map<String, Object?>> snap = await _devices(uid)
        .get(const GetOptions(source: Source.server));
    return [for (final d in snap.docs) _doc(d)];
  });

  @override
  Stream<DeviceDoc?> watchDevice(String uid, String deviceId) =>
      _devices(uid)
          .doc(deviceId)
          .snapshots()
          .map((s) => s.exists ? _doc(s) : null)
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
  Future<void> signIn(
    String uid,
    String deviceId, {
    required String model,
    required String appVersion,
  }) => _guard(
    () => _devices(uid).doc(deviceId).set({
      'model': model,
      'appVersion': appVersion,
      'signedInAt': FieldValue.serverTimestamp(),
      'lastSeenAt': FieldValue.serverTimestamp(),
      'revoked': false,
    }),
  );

  @override
  Future<void> checkIn(
    String uid,
    String deviceId, {
    required String model,
    required String appVersion,
  }) => _guard(
    () => _devices(uid).doc(deviceId).update({
      'model': model,
      'appVersion': appVersion,
      'lastSeenAt': FieldValue.serverTimestamp(),
    }),
  );

  @override
  Future<void> revoke(String uid, Iterable<String> deviceIds) => _guard(() {
    final WriteBatch batch = _db.batch();
    for (final String id in deviceIds) {
      batch.update(_devices(uid).doc(id), {'revoked': true});
    }
    return batch.commit();
  });

  @override
  Future<void> remove(String uid, String deviceId) =>
      _guard(() => _devices(uid).doc(deviceId).delete());
}
