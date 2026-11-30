import 'dart:async';

import 'package:furkeeper/data/repositories/account/account_repository.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/utils/result.dart';

/// Delete account and sign-out for ViewModel and screen tests. Signs out
/// through the given [AuthRepository] so the session reacts as in the app.
class AccountRepositoryFake implements AccountRepository {
  AccountRepositoryFake(this._auth);

  final AuthRepository _auth;

  /// Makes the next call fail with this error (then it's cleared).
  AuthError? failNext;

  /// While set, calls wait for it (busy states).
  Completer<void>? gate;

  final Map<String, int> calls = {};
  bool? lastAllDevices;

  Future<Result<void>?> _enter(String method) async {
    calls.update(method, (n) => n + 1, ifAbsent: () => 1);
    if (gate != null) await gate!.future;
    final AuthError? error = failNext;
    failNext = null;
    return error == null ? null : Result.error(AuthException(error));
  }

  @override
  Future<Result<void>> deleteAccount() async {
    final Result<void>? stop = await _enter('deleteAccount');
    if (stop != null) return stop;
    if (!await _auth.signedInRecently()) {
      return const Result.error(AuthException(AuthError.needsRecentLogin));
    }
    return _auth.signOut();
  }

  @override
  Future<Result<void>> signOut({bool allDevices = false}) async {
    final Result<void>? stop = await _enter('signOut');
    if (stop != null) return stop;
    lastAllDevices = allDevices;
    return _auth.signOut();
  }
}
