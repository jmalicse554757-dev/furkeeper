import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/services/service_exception.dart';

void main() {
  const Map<String, AuthError> authCodes = {
    'invalid-credential': AuthError.wrongCredentials,
    'wrong-password': AuthError.wrongCredentials,
    'user-not-found': AuthError.wrongCredentials,
    'email-already-in-use': AuthError.emailInUse,
    'password-does-not-meet-requirements': AuthError.weakPassword,
    'weak-password': AuthError.weakPassword,
    'too-many-requests': AuthError.tooManyAttempts,
    'network-request-failed': AuthError.offline,
    'operation-not-allowed': AuthError.unknown,
    'something-new': AuthError.unknown,
  };

  group('Firebase Auth codes', () {
    authCodes.forEach((code, expected) {
      test('$code → ${expected.name}', () {
        expect(
          authErrorFor(ServiceException(ServiceSource.auth, code)),
          expected,
        );
      });
    });
  });

  group('Google codes', () {
    test('canceled → cancelled, with no message to show', () {
      final AuthError error = authErrorFor(
        const ServiceException(ServiceSource.google, 'canceled'),
      );
      expect(error, AuthError.cancelled);
      expect(error.message, isNull);
    });

    for (final String code in [
      'clientConfigurationError',
      'providerConfigurationError',
      'interrupted',
      'unknownError',
      'no-id-token',
    ]) {
      test('$code → googleFailed', () {
        expect(
          authErrorFor(ServiceException(ServiceSource.google, code)),
          AuthError.googleFailed,
        );
      });
    }
  });

  test('Firestore unavailable → offline, others → unknown', () {
    expect(
      authErrorFor(
        const ServiceException(ServiceSource.firestore, 'unavailable'),
      ),
      AuthError.offline,
    );
    expect(
      authErrorFor(
        const ServiceException(ServiceSource.firestore, 'permission-denied'),
      ),
      AuthError.unknown,
    );
  });

  test('wrong email and wrong password show the same message (BR-03)', () {
    expect(AuthError.wrongCredentials.message, 'Email or password is wrong.');
  });

  test('the weak password message matches the password policy', () {
    expect(
      AuthError.weakPassword.message,
      '8+ characters, with a lowercase letter and a number.',
    );
  });

  test('every error except cancelled has a message', () {
    for (final AuthError error in AuthError.values) {
      if (error == AuthError.cancelled) continue;
      expect(error.message, isNotEmpty, reason: error.name);
    }
  });
}
