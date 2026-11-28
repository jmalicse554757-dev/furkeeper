import 'dart:async';

import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/device/device_repository.dart';
import 'package:furkeeper/utils/result.dart';

/// In-memory devices for ViewModel and screen tests.
class DeviceRepositoryFake implements DeviceRepository {
  /// What the next [registerSignIn] reports.
  bool nextSignedOutOldest = false;

  /// Makes the next call that returns a Result fail with this error.
  AuthError? failNext;

  final Map<String, int> calls = {};
  final StreamController<bool> _revoked = StreamController.broadcast();
  bool _isRevoked = false;

  void _count(String method) =>
      calls.update(method, (n) => n + 1, ifAbsent: () => 1);

  Result<T>? _failure<T>() {
    final AuthError? error = failNext;
    if (error == null) return null;
    failNext = null;
    return Result.error(AuthException(error));
  }

  /// As if another phone revoked this one.
  void revokeThisPhone() {
    _isRevoked = true;
    _revoked.add(true);
  }

  @override
  Future<Result<DeviceSignIn>> registerSignIn(String uid) async {
    _count('registerSignIn');
    final Result<DeviceSignIn>? failure = _failure();
    if (failure != null) return failure;
    _isRevoked = false;
    final bool oldest = nextSignedOutOldest;
    nextSignedOutOldest = false;
    return Result.ok(DeviceSignIn(signedOutOldest: oldest));
  }

  @override
  Future<void> checkIn(String uid) async => _count('checkIn');

  @override
  Stream<bool> watchRevoked(String uid) async* {
    yield _isRevoked;
    yield* _revoked.stream;
  }

  @override
  Future<Result<void>> revokeAll(String uid) async {
    _count('revokeAll');
    final Result<void>? failure = _failure();
    if (failure != null) return failure;
    _isRevoked = true;
    return const Result.ok(null);
  }

  @override
  Future<void> forgetThisDevice(String uid) async => _count('forgetThisDevice');
}
