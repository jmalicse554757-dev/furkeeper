import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/data/repositories/user/profile_name.dart';
import 'package:furkeeper/data/repositories/user/user_repository.dart';
import 'package:furkeeper/data/services/auth_service.dart';
import 'package:furkeeper/data/services/google_sign_in_service.dart';
import 'package:furkeeper/data/services/service_exception.dart';
import 'package:furkeeper/utils/deadline.dart';
import 'package:furkeeper/utils/result.dart';
import 'package:furkeeper/utils/validators.dart';

/// Never logs emails, names, passwords or tokens (Master Plan 15.7).
class AuthRepositoryFirebase implements AuthRepository {
  AuthRepositoryFirebase({
    required this._auth,
    required this._google,
    required this._users,
    this.actionLimit = accountActionLimit,
    DateTime Function()? now,
    this._beforeSignIn,
  }) : _now = now ?? DateTime.now;

  /// M10 (15.7): runs right before Log in, Sign up and Google sign-in, to
  /// clear the Firestore cache a sign-out asked for. Never throws.
  final Future<void> Function()? _beforeSignIn;

  Future<void> _prepareSignIn() async {
    try {
      await _beforeSignIn?.call();
    } on Object {
      // The cleaner keeps its flag; the sign-in goes on.
    }
  }

  final DateTime Function() _now;

  /// The app's re-login window: 30 s under the Rules' 5 minutes, so a
  /// sensitive write sent at the edge isn't refused (15.4 #4).
  static const Duration recentSignInWindow = Duration(minutes: 4, seconds: 30);

  final AuthService _auth;
  final GoogleSignInService _google;

  /// The one repository-to-repository link (Decisions Log 2026-11-13).
  final UserRepository _users;

  /// Time budget per account action (30 s; tests may change it).
  final Duration actionLimit;

  Future<Result<T>> _timed<T>(
    String action,
    Future<Result<T>> Function(Deadline deadline) body,
  ) => timedAccountAction(action, actionLimit, body);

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
    await _prepareSignIn();
    // One budget for all steps. On timeout no later step starts; a step
    // that the server still finishes is picked up by the retry path
    // (currentUser set → completeProfile) or by Log in.
    return _timed(
      'signUpWithEmail',
      (Deadline deadline) =>
          _signUpSteps(deadline, name: name, email: email, password: password),
    );
  }

  Future<Result<void>> _signUpSteps(
    Deadline deadline, {
    required String name,
    required String email,
    required String password,
  }) async {
    final AppUser user;
    try {
      user = await deadline.run(
        _auth.createUserWithEmailAndPassword(email.trim(), password),
      );
    } on ServiceException catch (error) {
      return Result.error(authExceptionFor(error));
    }

    // The Rules compare against the token email, so use Auth's copy.
    final String authEmail = user.email ?? email.trim();
    final String profileName = normalizeProfileName(name, authEmail);

    // Keep the name on the Auth account too, so a retry after a restart
    // (draft gone) still has it.
    try {
      await deadline.run(_auth.updateDisplayName(profileName));
    } on ServiceException {
      // Not fatal: the retry falls back to the email part.
    }

    final Result<void> saved = await deadline.run(
      _users.createProfileWithConsent(
        uid: user.uid,
        name: profileName,
        email: authEmail,
        terms: true,
        dataProcessing: true,
      ),
    );
    if (saved is Error<void>) return saved;

    try {
      await deadline.run(_auth.sendEmailVerification());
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
    return _timed(
      'completeProfile',
      (Deadline deadline) => deadline.run(
        _users.createProfileWithConsent(
          uid: user.uid,
          name: resolveProfileName(
            draftName: draftName,
            displayName: user.displayName,
            email: email,
          ),
          email: email,
          terms: terms,
          dataProcessing: dataProcessing,
        ),
      ),
    );
  }

  @override
  Future<Result<void>> signInWithEmail({
    required String email,
    required String password,
  }) async {
    await _prepareSignIn();
    return _timed(
      'signInWithEmail',
      (Deadline deadline) => _run(
        () => deadline.run(
          _auth.signInWithEmailAndPassword(email.trim(), password),
        ),
      ),
    );
  }

  @override
  Future<Result<void>> signInWithGoogle() async {
    // The account picker isn't timed: the user may take a while to choose.
    final String idToken;
    try {
      idToken = await _google.authenticate();
    } on ServiceException catch (error) {
      return Result.error(authExceptionFor(error));
    }
    await _prepareSignIn();
    return _timed(
      'signInWithGoogle',
      (Deadline deadline) =>
          _run(() => deadline.run(_auth.signInWithGoogleIdToken(idToken))),
    );
  }

  @override
  Future<Result<void>> sendPasswordReset(String email) => _timed(
    'sendPasswordReset',
    (Deadline deadline) =>
        _run(() => deadline.run(_auth.sendPasswordResetEmail(email.trim()))),
  );

  @override
  Future<Result<void>> resendVerificationEmail() => _timed(
    'resendVerificationEmail',
    (Deadline deadline) =>
        _run(() => deadline.run(_auth.sendEmailVerification())),
  );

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
    // Plain Google + Firebase sign-out. The app signs out through
    // AccountRepository.signOut, which also does the 15.7 clean-up (device,
    // prefs, shared files, Firestore cache); reminders cancel themselves.
    try {
      await _google.signOut();
    } on ServiceException {
      // Still sign out of Firebase below.
    }
    return _run(_auth.signOut);
  }

  @override
  Future<bool> signedInRecently() async {
    try {
      final DateTime? at = await _auth.authTime();
      if (at == null) return false;
      final Duration age = _now().difference(at);
      // A clock a little ahead of the server still counts as recent.
      return age <= recentSignInWindow && age >= const Duration(minutes: -1);
    } on ServiceException {
      return false;
    }
  }

  @override
  Future<Result<void>> reauthenticate({String? password}) async {
    if (password != null) {
      return _timed(
        'reauthenticateWithPassword',
        (Deadline deadline) => _run(
          () => deadline.run(_auth.reauthenticateWithPassword(password)),
        ),
      );
    }
    // The Google picker isn't timed (the user may take a while).
    final String idToken;
    try {
      idToken = await _google.authenticate();
    } on ServiceException catch (error) {
      return Result.error(authExceptionFor(error));
    }
    return _timed(
      'reauthenticateWithGoogle',
      (Deadline deadline) => _run(
        () => deadline.run(_auth.reauthenticateWithGoogleIdToken(idToken)),
      ),
    );
  }

  @override
  Future<Result<void>> changePassword(String newPassword) async {
    if (!Validators.meetsPasswordPolicy(newPassword)) {
      return const Result.error(AuthException(AuthError.weakPassword));
    }
    return _timed(
      'changePassword',
      (Deadline deadline) =>
          _run(() => deadline.run(_auth.updatePassword(newPassword))),
    );
  }

  @override
  Future<Result<void>> changeEmail(String newEmail) async {
    final String email = newEmail.trim();
    final String? current = _auth.currentUser?.email;
    if (!Validators.looksLikeEmail(email) ||
        (current != null && current.toLowerCase() == email.toLowerCase())) {
      return const Result.error(AuthException(AuthError.invalidProfile));
    }
    return _timed(
      'changeEmail',
      (Deadline deadline) =>
          _run(() => deadline.run(_auth.verifyBeforeUpdateEmail(email))),
    );
  }

  @override
  Future<Result<void>> refreshToken() => _timed(
    'refreshToken',
    (Deadline deadline) => _run(() => deadline.run(_auth.refreshToken())),
  );
}
