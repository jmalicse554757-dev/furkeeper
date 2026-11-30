import 'dart:async';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/data/repositories/user/profile_name.dart';
import 'package:furkeeper/data/repositories/user/user_repository.dart';
import 'package:furkeeper/utils/result.dart';
import 'package:furkeeper/utils/streams.dart';

/// In-memory accounts, for widget tests and screens before 2E.
class AuthRepositoryFake implements AuthRepository {
  AuthRepositoryFake({required this._users, AppUser? signedIn})
    : _current = signedIn;

  final UserRepository _users;
  final Map<String, ({String password, AppUser user})> _accounts = {};
  final StreamController<AppUser?> _changes = StreamController.broadcast();
  AppUser? _current;
  int _nextId = 1;

  /// The Google account the next [signInWithGoogle] picks; null = cancel.
  AppUser? googleAccount;

  /// Makes the next call fail with this error (then it's cleared).
  AuthError? failNext;

  /// While set, calls wait for it (to see busy states in tests).
  Completer<void>? gate;

  /// While set, [signUpWithEmail] waits for it AFTER the profile is saved,
  /// like the real verification email's network delay: the session can turn
  /// ready while Create account is still running.
  Completer<void>? gateAfterProfile;

  /// How many times each method was called.
  final Map<String, int> calls = {};

  /// M10: what [signedInRecently] says (re-login tests set it false).
  bool recentSignIn = true;

  /// M10: the password [reauthenticate] accepts (null = any).
  String? reauthPassword;

  /// M10: emails sent a change link by [changeEmail].
  final List<String> emailChangeLinks = [];

  /// Counts the call, waits for [gate], then returns [failNext] if set.
  Future<Result<void>?> _enter(String method) async {
    calls.update(method, (n) => n + 1, ifAbsent: () => 1);
    final Completer<void>? waitFor = gate;
    if (waitFor != null) await waitFor.future;
    final AuthError? error = failNext;
    if (error == null) return null;
    failNext = null;
    return Result.error(AuthException(error));
  }

  void _set(AppUser? user) {
    _current = user;
    _changes.add(user);
  }

  @override
  Stream<AppUser?> watchUser() =>
      currentThenChanges(() => _current, _changes.stream);

  @override
  AppUser? get currentUser => _current;

  @override
  Future<Result<void>> signUpWithEmail({
    required String name,
    required String email,
    required String password,
    required bool terms,
    required bool dataProcessing,
  }) async {
    final Result<void>? stop = await _enter('signUpWithEmail');
    if (stop != null) return stop;
    if (!terms || !dataProcessing) {
      return const Result.error(AuthException(AuthError.missingConsent));
    }
    final String key = email.trim().toLowerCase();
    if (_accounts.containsKey(key)) {
      return const Result.error(AuthException(AuthError.emailInUse));
    }
    final AppUser user = AppUser(
      uid: 'fake-${_nextId++}',
      email: key,
      displayName: normalizeProfileName(name, key),
    );
    _accounts[key] = (password: password, user: user);
    _set(user);
    final Result<void> saved = await _users.createProfileWithConsent(
      uid: user.uid,
      name: user.displayName!,
      email: key,
      terms: terms,
      dataProcessing: dataProcessing,
    );
    final Completer<void>? afterProfile = gateAfterProfile;
    if (saved is Ok<void> && afterProfile != null) await afterProfile.future;
    return saved;
  }

  @override
  Future<Result<void>> completeProfile({
    String? draftName,
    required bool terms,
    required bool dataProcessing,
  }) async {
    final Result<void>? stop = await _enter('completeProfile');
    if (stop != null) return stop;
    final AppUser? user = _current;
    if (user == null || user.email == null) {
      return const Result.error(AuthException(AuthError.unknown));
    }
    return _users.createProfileWithConsent(
      uid: user.uid,
      name: resolveProfileName(
        draftName: draftName,
        displayName: user.displayName,
        email: user.email!,
      ),
      email: user.email!,
      terms: terms,
      dataProcessing: dataProcessing,
    );
  }

  @override
  Future<Result<void>> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final Result<void>? stop = await _enter('signInWithEmail');
    if (stop != null) return stop;
    final account = _accounts[email.trim().toLowerCase()];
    if (account == null || account.password != password) {
      return const Result.error(AuthException(AuthError.wrongCredentials));
    }
    _set(account.user);
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> signInWithGoogle() async {
    final Result<void>? stop = await _enter('signInWithGoogle');
    if (stop != null) return stop;
    final AppUser? account = googleAccount;
    if (account == null) {
      return const Result.error(AuthException(AuthError.cancelled));
    }
    _set(account);
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> sendPasswordReset(String email) async {
    final Result<void>? stop = await _enter('sendPasswordReset');
    if (stop != null) return stop;
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> resendVerificationEmail() async {
    final Result<void>? stop = await _enter('resendVerificationEmail');
    if (stop != null) return stop;
    if (_current == null) {
      return const Result.error(AuthException(AuthError.unknown));
    }
    return const Result.ok(null);
  }

  @override
  Future<Result<AppUser?>> reloadUser() async => Result.ok(_current);

  @override
  Future<Result<void>> signOut() async {
    final Result<void>? stop = await _enter('signOut');
    if (stop != null) return stop;
    _set(null);
    return const Result.ok(null);
  }

  @override
  Future<bool> signedInRecently() async {
    calls.update('signedInRecently', (n) => n + 1, ifAbsent: () => 1);
    return _current != null && recentSignIn;
  }

  @override
  Future<Result<void>> reauthenticate({String? password}) async {
    final Result<void>? stop = await _enter('reauthenticate');
    if (stop != null) return stop;
    if (password == null && googleAccount == null) {
      return const Result.error(AuthException(AuthError.cancelled));
    }
    final String? expected = reauthPassword;
    if (password != null && expected != null && password != expected) {
      return const Result.error(AuthException(AuthError.wrongCredentials));
    }
    recentSignIn = true;
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> changePassword(String newPassword) async {
    final Result<void>? stop = await _enter('changePassword');
    if (stop != null) return stop;
    if (!recentSignIn) {
      return const Result.error(AuthException(AuthError.needsRecentLogin));
    }
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> changeEmail(String newEmail) async {
    final Result<void>? stop = await _enter('changeEmail');
    if (stop != null) return stop;
    if (!recentSignIn) {
      return const Result.error(AuthException(AuthError.needsRecentLogin));
    }
    emailChangeLinks.add(newEmail.trim());
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> refreshToken() async {
    final Result<void>? stop = await _enter('refreshToken');
    return stop ?? const Result.ok(null);
  }
}
