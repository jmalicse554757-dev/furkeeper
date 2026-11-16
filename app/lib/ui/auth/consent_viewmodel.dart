import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/data/repositories/user/user_repository.dart';
import 'package:furkeeper/ui/auth/sign_up_draft.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/utils/command.dart';
import 'package:furkeeper/utils/result.dart';

/// Why the Consent screen is open.
enum ConsentCase {
  /// a) Email sign-up: signed out, with a sign-up draft.
  emailSignUp,

  /// b) Signed in without a profile: a new Google user, or a sign-up whose
  /// batch failed.
  newProfile,

  /// c) The Terms and Privacy Policy changed (BR-05).
  newPolicy,
}

/// Where to go after a successful submit.
enum ConsentDone { addPet, home }

/// Screen 4. Two required boxes (BR-02); the repositories fill the
/// optional consents (off at sign-up, current settings for BR-05).
class ConsentViewModel extends ChangeNotifier {
  ConsentViewModel({
    required SessionState session,
    required this._authRepository,
    required this._userRepository,
    required this._draft,
  }) : consentCase = _caseFor(session, _draft) {
    submit = Command0<ConsentDone>(_submit);
    signOut = Command0<void>(_authRepository.signOut);
  }

  final AuthRepository _authRepository;
  final UserRepository _userRepository;
  final SignUpDraft _draft;

  /// Fixed when the screen opens, so the text doesn't change mid-request
  /// (the session moves on while Create account runs).
  final ConsentCase consentCase;

  late final Command0<ConsentDone> submit;

  /// Back in cases b and c: the user can't use the app without consent.
  late final Command0<void> signOut;

  bool _terms = false;
  bool _dataProcessing = false;
  String? _error;
  bool _disposed = false;

  bool get terms => _terms;
  bool get dataProcessing => _dataProcessing;
  String? get error => _error;

  /// BR-02: both required boxes, and not already running.
  bool get canSubmit => _terms && _dataProcessing && !submit.running;

  bool get showsStep => consentCase == ConsentCase.emailSignUp;

  static ConsentCase _caseFor(SessionState session, SignUpDraft draft) {
    if (session.status == SessionStatus.needsConsent) {
      return session.hasProfile
          ? ConsentCase.newPolicy
          : ConsentCase.newProfile;
    }
    return ConsentCase.emailSignUp;
  }

  void setTerms(bool value) {
    _terms = value;
    notifyListeners();
  }

  void setDataProcessing(bool value) {
    _dataProcessing = value;
    notifyListeners();
  }

  Future<Result<ConsentDone>> _submit() async {
    if (!_terms || !_dataProcessing) {
      return const Result.error(AuthException(AuthError.missingConsent));
    }
    _error = null;
    final bool makesProfile = consentCase != ConsentCase.newPolicy;
    if (makesProfile) _draft.finishing = true;

    final Result<void> result = await _run();

    if (result case Error(:final error)) {
      _draft.finishing = false;
      _error = error is AuthException
          ? error.error.message
          : AuthError.unknown.message;
      _notify();
      return Result.error(error);
    }
    _notify();
    return Result.ok(makesProfile ? ConsentDone.addPet : ConsentDone.home);
  }

  Future<Result<void>> _run() {
    switch (consentCase) {
      case ConsentCase.emailSignUp:
        // A retry after a failed or timed-out batch: the account already
        // exists, but its verification email was never sent.
        if (_authRepository.currentUser != null) {
          return _retryEmailSignUp();
        }
        return _authRepository.signUpWithEmail(
          name: _draft.name ?? '',
          email: _draft.email ?? '',
          password: _draft.password ?? '',
          terms: _terms,
          dataProcessing: _dataProcessing,
        );
      case ConsentCase.newProfile:
        return _authRepository.completeProfile(
          terms: _terms,
          dataProcessing: _dataProcessing,
        );
      case ConsentCase.newPolicy:
        final String? uid = _authRepository.currentUser?.uid;
        if (uid == null) {
          return Future.value(
            const Result.error(AuthException(AuthError.unknown)),
          );
        }
        return _userRepository.acceptPolicy(
          uid: uid,
          terms: _terms,
          dataProcessing: _dataProcessing,
        );
    }
  }

  Future<Result<void>> _retryEmailSignUp() async {
    final Result<void> result = await _authRepository.completeProfile(
      draftName: _draft.name,
      terms: _terms,
      dataProcessing: _dataProcessing,
    );
    if (result is Ok<void>) {
      // Not awaited: Add pet opens now; the sheet's Resend covers a failure.
      unawaited(_authRepository.resendVerificationEmail());
    }
    return result;
  }

  /// Call after navigating away on success: drops the draft (password
  /// included) and ends `finishing`.
  void finishFlow() => _draft.clear();

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    // Never leave the guard stuck on "finishing" (planner, 2D #2). Done
    // after this frame: the router may still be building.
    if (_draft.finishing) {
      scheduleMicrotask(() => _draft.finishing = false);
    }
    submit.dispose();
    signOut.dispose();
    super.dispose();
  }
}
