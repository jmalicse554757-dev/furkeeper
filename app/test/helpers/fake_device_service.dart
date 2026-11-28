import 'dart:async';

import 'package:furkeeper/data/services/device_firestore_service.dart';
import 'package:furkeeper/data/services/service_exception.dart';

/// In-memory `users/{uid}/devices` (no Rules: devices.test.mjs checks
/// those). Times come from [now], like the server's.
class FakeDeviceFirestoreService implements DeviceFirestoreService {
  FakeDeviceFirestoreService({DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final DateTime Function() _now;

  /// uid → deviceId → doc.
  final Map<String, Map<String, DeviceDoc>> devices = {};
  final List<String> calls = [];

  /// Method name → Firestore error code for its next call.
  final Map<String, String> failNext = {};

  final Map<String, StreamController<DeviceDoc?>> _streams = {};

  StreamController<DeviceDoc?> _stream(String uid, String id) =>
      _streams.putIfAbsent('$uid/$id', StreamController.broadcast);

  void _call(String method) {
    calls.add(method);
    final String? code = failNext.remove(method);
    if (code != null) throw ServiceException(ServiceSource.firestore, code);
  }

  void _put(String uid, DeviceDoc d) {
    devices.putIfAbsent(uid, () => {})[d.id] = d;
    _stream(uid, d.id).add(d);
  }

  /// Seeds a device as if another phone signed in at [signedInAt].
  void seed(
    String uid,
    String id,
    DateTime signedInAt, {
    bool revoked = false,
  }) => _put(
    uid,
    DeviceDoc(
      id: id,
      model: 'Phone $id',
      appVersion: '1.0.0',
      signedInAt: signedInAt,
      lastSeenAt: signedInAt,
      revoked: revoked,
    ),
  );

  @override
  Future<List<DeviceDoc>> listDevices(String uid) async {
    _call('listDevices');
    return [...?devices[uid]?.values];
  }

  @override
  Stream<DeviceDoc?> watchDevice(String uid, String deviceId) async* {
    yield devices[uid]?[deviceId];
    yield* _stream(uid, deviceId).stream;
  }

  @override
  Future<void> signIn(
    String uid,
    String deviceId, {
    required String model,
    required String appVersion,
  }) async {
    _call('signIn');
    final DateTime t = _now();
    _put(
      uid,
      DeviceDoc(
        id: deviceId,
        model: model,
        appVersion: appVersion,
        signedInAt: t,
        lastSeenAt: t,
        revoked: false,
      ),
    );
  }

  @override
  Future<void> checkIn(
    String uid,
    String deviceId, {
    required String model,
    required String appVersion,
  }) async {
    _call('checkIn');
    final DeviceDoc? d = devices[uid]?[deviceId];
    if (d == null) {
      throw const ServiceException(ServiceSource.firestore, 'not-found');
    }
    _put(
      uid,
      DeviceDoc(
        id: d.id,
        model: model,
        appVersion: appVersion,
        signedInAt: d.signedInAt,
        lastSeenAt: _now(),
        revoked: d.revoked,
      ),
    );
  }

  @override
  Future<void> revoke(String uid, Iterable<String> deviceIds) async {
    _call('revoke');
    for (final String id in deviceIds) {
      final DeviceDoc d = devices[uid]![id]!;
      _put(
        uid,
        DeviceDoc(
          id: d.id,
          model: d.model,
          appVersion: d.appVersion,
          signedInAt: d.signedInAt,
          lastSeenAt: d.lastSeenAt,
          revoked: true,
        ),
      );
    }
  }

  @override
  Future<void> remove(String uid, String deviceId) async {
    _call('remove');
    devices[uid]?.remove(deviceId);
    _stream(uid, deviceId).add(null);
  }
}
