import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/services/service_exception.dart';

/// Every account error the screens need to tell apart.
enum AuthError {
  /// Wrong email or password. Never says which (BR-03, 15.4).
  wrongCredentials,
  emailInUse,
  weakPassword,
  tooManyAttempts,
  offline,

  /// The user closed the Google picker. Show nothing.
  cancelled,
  googleFailed,

  /// A required consent box wasn't ticked (BR-02). Nothing was saved.
  missingConsent,

  /// acceptPolicy before the profile has loaded. Nothing was saved.
  profileNotLoaded,

  /// The remembered account was deleted, disabled or expired; signed out.
  accountGone,
  unknown;

  /// The text to show, or null when nothing should be shown.
  String? get message => switch (this) {
    wrongCredentials => 'Email or password is wrong.',
    emailInUse => 'An account with this email already exists. Try logging in.',
    weakPassword => '8+ characters, with a lowercase letter and a number.',
    tooManyAttempts => 'Too many tries. Please wait a moment and try again.',
    offline => "You're offline. Check your connection and try again.",
    cancelled => null,
    googleFailed => "Google sign-in didn't work. Please try again.",
    missingConsent => 'Please tick both required boxes.',
    profileNotLoaded => 'Still loading your account. Please try again.',
    accountGone => 'Please log in again.',
    unknown => 'Something went wrong. Please try again.',
  };
}

/// What repositories put inside `Result.error`.
class AuthException implements Exception {
  const AuthException(this.error);

  final AuthError error;

  @override
  String toString() => 'AuthException(${error.name})';
}

/// Maps a service error code to an [AuthError].
AuthError authErrorFor(ServiceException exception) {
  switch (exception.source) {
    case ServiceSource.google:
      if (exception.code == 'canceled') return AuthError.cancelled;
      // A "canceled" right after picking an account can also be a setup
      // problem (SHA-1 or Web client ID); other codes are logged for us.
      // Code only: never names, emails or tokens (15.7).
      debugPrint('Google sign-in failed: ${exception.code}');
      return AuthError.googleFailed;
    case ServiceSource.auth:
      return switch (exception.code) {
        'invalid-credential' ||
        'wrong-password' ||
        'user-not-found' => AuthError.wrongCredentials,
        'email-already-in-use' => AuthError.emailInUse,
        'password-does-not-meet-requirements' ||
        'weak-password' => AuthError.weakPassword,
        'too-many-requests' => AuthError.tooManyAttempts,
        'network-request-failed' => AuthError.offline,
        _ => AuthError.unknown,
      };
    case ServiceSource.firestore:
      return exception.code == 'unavailable'
          ? AuthError.offline
          : AuthError.unknown;
  }
}

/// Wraps any error as an [AuthException] for `Result.error`.
AuthException authExceptionFor(Object error) => switch (error) {
  AuthException() => error,
  ServiceException() => AuthException(authErrorFor(error)),
  _ => const AuthException(AuthError.unknown),
};
