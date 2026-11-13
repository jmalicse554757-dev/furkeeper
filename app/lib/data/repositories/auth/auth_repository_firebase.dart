import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/data/repositories/user/profile_name.dart';
import 'package:furkeeper/data/repositories/user/user_repository.dart';
import 'package:furkeeper/data/services/auth_service.dart';
import 'package:furkeeper/data/services/google_sign_in_service.dart';
import 'package:furkeeper/data/services/service_exception.dart';
import 'package:furkeeper/utils/result.dart';

/// Never logs emails, names, passwords or tokens (Master Plan 15.7).
class AuthRepositoryFirebase implements AuthRepository {
  AuthRepositoryFirebase({
    required this._auth,
    required this._google,
    required this._users,
  });

  final AuthService _auth;
  final GoogleSignInService _google;

  /// The one repository-to-repository link (Decisions Log 2026-11-13).
  final UserRepository _users;

  @override
  Stream<AppUser?> watchUser() => _auth.userChanges();

  @override
  AppUser? get currentUser => _auth.currentUser;

  Future<Result<T>> _run<T>(Future<T> Function() action) async {
    try {
      return Result.ok(await action());
    } on ServiceException catch (error) {
      return Result.error(authExceptionFor(error));
    }
  }

  @override
  Future<Result<void>> signUpWithEmail({
    required String name,
    required String email,
    required String password,
    required bool terms,
    required bool dataProcessing,
  }) async {
    // BR-02: nothing is created without both required consents.
    if (!terms || !dataProcessing) {
      return const Result.error(AuthException(AuthError.missingConsent));
    }

    final AppUser user;
    try {
      user = await _auth.createUserWithEmailAndPassword(email.trim(), password);
    } on ServiceException catch (error) {
      return Result.error(authExceptionFor(error));
    }

    // The Rules compare against the token email, so use Auth's copy.
    final String authEmail = user.email ?? email.trim();
    final String profileName = normalizeProfileName(name, authEmail);

    // Keep the name on the Auth account too, so a retry after a restart
    // (draft gone) still has it.
    try {
      await _auth.updateDisplayName(profileName);
    } on ServiceException {
      // Not fatal: the retry falls back to the email part.
    }

    final Result<void> saved = await _users.createProfileWithConsent(
      uid: user.uid,
      name: profileName,
      email: authEmail,
      terms: terms,
      dataProcessing: dataProcessing,
    );
    if (saved is Error<void>) return saved;

    try {
      await _auth.sendEmailVerification();
    } on ServiceException {
      // The account is ready; the email can be sent again later (BR-04).
    }
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> completeProfile({
    String? draftName,
    required bool terms,
    required bool dataProcessing,
  }) async {
    if (!terms || !dataProcessing) {
      return const Result.error(AuthException(AuthError.missingConsent));
    }
    final AppUser? user = _auth.currentUser;
    final String? email = user?.email;
    if (user == null || email == null) {
      return const Result.error(AuthException(AuthError.unknown));
    }
    return _users.createProfileWithConsent(
      uid: user.uid,
      name: resolveProfileName(
        draftName: draftName,
        displayName: user.displayName,
        email: email,
      ),
      email: email,
      terms: terms,
      dataProcessing: dataProcessing,
    );
  }

  @override
  Future<Result<void>> signInWithEmail({
    required String email,
    required String password,
  }) => _run(() => _auth.signInWithEmailAndPassword(email.trim(), password));

  @override
  Future<Result<void>> signInWithGoogle() => _run(() async {
    final String idToken = await _google.authenticate();
    await _auth.signInWithGoogleIdToken(idToken);
  });

  @override
  Future<Result<void>> sendPasswordReset(String email) =>
      _run(() => _auth.sendPasswordResetEmail(email.trim()));

  @override
  Future<Result<AppUser?>> reloadUser() async {
    try {
      return Result.ok(await _auth.reload());
    } on ServiceException catch (error) {
      if (accountGoneCodes.contains(error.code)) {
        // Deleted, disabled or expired: the remembered user can't be used.
        // Code only in the log (15.7).
        debugPrint('Account no longer valid (${error.code}): signing out.');
        await signOut();
        return const Result.error(AuthException(AuthError.accountGone));
      }
      return Result.error(authExceptionFor(error));
    }
  }

  /// Reload errors that mean the signed-in account can't be used any more.
  static const Set<String> accountGoneCodes = {
    'user-not-found',
    'user-disabled',
    'user-token-expired',
    'invalid-user-token',
  };

  @override
  Future<Result<void>> signOut() async {
    // TODO(week8): also clear the Firestore cache, notifications and
    // scheduled reminders on sign-out (Master Plan 15.7).
    try {
      await _google.signOut();
    } on ServiceException {
      // Still sign out of Firebase below.
    }
    return _run(_auth.signOut);
  }
}
