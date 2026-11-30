import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/device_info.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/device/device_repository.dart';
import 'package:furkeeper/data/services/device_firestore_service.dart';
import 'package:furkeeper/data/services/device_info_service.dart';
import 'package:furkeeper/data/services/local_prefs_service.dart';
import 'package:furkeeper/data/services/service_exception.dart';
import 'package:furkeeper/utils/deadline.dart';
import 'package:furkeeper/utils/result.dart';

/// Local prefs key for this phone's device id (not personal data: random,
/// kept across sign-outs so the same phone is one device).
const String deviceIdKey = 'device.id';

const String _idChars =
    'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';

/// 20 random letters/digits (Rules: `^[A-Za-z0-9]{20}$`).
String newDeviceId([Random? random]) {
  final Random r = random ?? Random.secure();
  return String.fromCharCodes(
    List<int>.generate(20, (_) => _idChars.codeUnitAt(r.nextInt(62))),
  );
}

/// Which devices to revoke so at most [maxSignedInDevices] stay signed in:
/// the oldest by signedInAt, never [thisDevice]. A doc without a time yet
/// counts as newest.
List<String> devicesToRevoke(List<DeviceDoc> devices, String thisDevice) {
  final List<DeviceDoc> active = [
    for (final DeviceDoc d in devices)
      if (!d.revoked) d,
  ];
  if (!active.any((d) => d.id == thisDevice)) {
    // This phone's write may not show in the list yet: count it anyway.
    active.add(
      DeviceDoc(
        id: thisDevice,
        model: '',
        appVersion: '',
        signedInAt: null,
        lastSeenAt: null,
        revoked: false,
      ),
    );
  }
  final int extra = active.length - maxSignedInDevices;
  if (extra <= 0) return const [];
  final List<DeviceDoc> others = [
    for (final DeviceDoc d in active)
      if (d.id != thisDevice) d,
  ]..sort((a, b) => _millis(a).compareTo(_millis(b)));
  return [for (final DeviceDoc d in others.take(extra)) d.id];
}

int _millis(DeviceDoc d) =>
    d.signedInAt?.millisecondsSinceEpoch ?? 1 << 62; // no time = newest

class DeviceRepositoryFirestore implements DeviceRepository {
  DeviceRepositoryFirestore({
    required this._service,
    required this._info,
    required this._prefs,
    this.actionLimit = accountActionLimit,
    void Function(String message)? log,
    this._random,
  }) : _log = log ?? debugPrint;

  final DeviceFirestoreService _service;
  final DeviceInfoService _info;
  final LocalPrefsService _prefs;
  final Duration actionLimit;
  final Random? _random;

  /// Action names and error codes only (15.7).
  final void Function(String message) _log;

  String? _id;

  /// This phone's device id, made once and kept in local prefs.
  Future<String> deviceId() async {
    final String? known = _id ?? await _prefs.getString(deviceIdKey);
    if (known != null && RegExp(r'^[A-Za-z0-9]{20}$').hasMatch(known)) {
      return _id = known;
    }
    final String made = newDeviceId(_random);
    await _prefs.setString(deviceIdKey, made);
    return _id = made;
  }

  static AuthError _errorFor(ServiceException e) => switch (e.code) {
    'unavailable' => AuthError.needsOnline,
    'permission-denied' => AuthError.needsRecentLogin,
    _ => AuthError.unknown,
  };

  @override
  Future<Result<DeviceSignIn>> registerSignIn(String uid) => timedAccountAction(
    'registerDevice',
    actionLimit,
    (Deadline deadline) async {
      try {
        final String id = await deviceId();
        final DeviceInfo info = await _info.read();
        await deadline.run(
          _service.signIn(
            uid,
            id,
            model: info.model,
            appVersion: info.appVersion,
          ),
        );
        final List<String> revoke = devicesToRevoke(
          await deadline.run(_service.listDevices(uid)),
          id,
        );
        if (revoke.isEmpty) return const Result.ok(DeviceSignIn());
        await deadline.run(_service.revoke(uid, revoke));
        _log('Device limit: signed out ${revoke.length} old device(s)');
        return const Result.ok(DeviceSignIn(signedOutOldest: true));
      } on ServiceException catch (error) {
        _log('Device sign-in failed (${error.code})');
        return Result.error(AuthException(_errorFor(error)));
      }
    },
  );

  @override
  Future<void> checkIn(String uid) async {
    try {
      final String id = await deviceId();
      final DeviceInfo info = await _info.read();
      await _service
          .checkIn(uid, id, model: info.model, appVersion: info.appVersion)
          .timeout(actionLimit);
    } on TimeoutException {
      // Offline: Firestore keeps it queued.
    } on ServiceException catch (error) {
      // not-found = a session from before M10 (registers at next sign-in).
      if (error.code != 'not-found') {
        _log('Device check-in failed (${error.code})');
      }
    }
  }

  @override
  Stream<bool> watchRevoked(String uid) async* {
    final String id = await deviceId();
    yield* _service
        .watchDevice(uid, id)
        .map((DeviceDoc? d) => d?.revoked == true)
        .handleError((Object error) {
          _log(
            'Device watch failed (${error is ServiceException ? error.code : error.runtimeType})',
          );
        })
        .distinct();
  }

  @override
  Future<Result<void>> revokeAll(String uid) => timedAccountAction(
    'revokeAllDevices',
    actionLimit,
    (Deadline deadline) async {
      try {
        final List<DeviceDoc> devices = await deadline.run(
          _service.listDevices(uid),
        );
        final List<String> ids = [
          for (final DeviceDoc d in devices)
            if (!d.revoked) d.id,
        ];
        if (ids.isNotEmpty) await deadline.run(_service.revoke(uid, ids));
        return const Result.ok(null);
      } on ServiceException catch (error) {
        _log('Sign out of all devices failed (${error.code})');
        return Result.error(AuthException(_errorFor(error)));
      }
    },
  );

  @override
  Future<void> forgetThisDevice(String uid) async {
    try {
      await _service
          .remove(uid, await deviceId())
          .timeout(const Duration(seconds: 5));
    } on Object {
      // Best effort: offline it stays queued, or the doc was already gone.
    }
  }
}
