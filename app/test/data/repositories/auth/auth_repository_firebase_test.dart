import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/app/config/policy.dart';
import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/ui/core/session/session_viewmodel.dart';
import 'package:furkeeper/utils/result.dart';

import '../../../helpers/test_backend.dart';

Matcher _authError(AuthError error) => isA<Error<void>>().having(
  (e) => (e.error as AuthException).error,
  'error',
  error,
);

Future<Result<void>> _signUp(
  TestBackend backend, {
  String name = 'Ana Cruz',
  String email = 'ana@example.com',
  bool terms = true,
  bool dataProcessing = true,
}) => backend.auth.signUpWithEmail(
  name: name,
  email: email,
  password: 'secret123',
  terms: terms,
  dataProcessing: dataProcessing,
);

void main() {
  group('signUpWithEmail', () {
    test('nothing happens before it is called', () async {
      final TestBackend backend = TestBackend();
      backend.session();
      await pumpEventQueue();

      expect(backend.authService.calls, isEmpty);
      expect(backend.firestore.writes, isEmpty);
    });

    test(
      'a missing required tick → error and no Auth or Firestore call',
      () async {
        final TestBackend backend = TestBackend();

        expect(
          await _signUp(backend, terms: false),
          _authError(AuthError.missingConsent),
        );
        expect(
          await _signUp(backend, dataProcessing: false),
          _authError(AuthError.missingConsent),
        );
        expect(backend.authService.calls, isEmpty);
        expect(backend.firestore.writes, isEmpty);
      },
    );

    test('order: create account → display name → one batch → '
        'verification email', () async {
      final TestBackend backend = TestBackend();

      expect(await _signUp(backend), isA<Ok<void>>());

      expect(backend.authService.calls, [
        'createUser',
        'updateDisplayName',
        'sendEmailVerification',
      ]);
      final write = backend.firestore.writes.single;
      expect(write.kind, 'create');
      expect(write.version, kBasePolicyVersion);
      expect(write.user!['policyVersion'], kBasePolicyVersion);
      expect(write.consent['terms'], isTrue);
      expect(backend.authService.currentUser!.displayName, 'Ana Cruz');
    });

    test('the profile email is the Auth email, not the typed text', () async {
      final TestBackend backend = TestBackend();

      await _signUp(backend, email: '  Ana@Example.COM ');

      expect(backend.firestore.writes.single.user!['email'], 'ana@example.com');
    });

    test('ends ready', () async {
      final TestBackend backend = TestBackend();
      final SessionViewModel session = backend.session();

      await _signUp(backend);
      await pumpEventQueue();

      expect(session.status, SessionStatus.ready);
    });

    test('email already in use → emailInUse, no Firestore write', () async {
      final TestBackend backend = TestBackend();
      await _signUp(backend);
      await backend.auth.signOut();
      backend.firestore.writes.clear();

      expect(await _signUp(backend), _authError(AuthError.emailInUse));
      expect(backend.firestore.writes, isEmpty);
    });

    test('verification email failing still counts as signed up', () async {
      final TestBackend backend = TestBackend();
      backend.authService.failNext['sendEmailVerification'] =
          'too-many-requests';

      expect(await _signUp(backend), isA<Ok<void>>());
    });

    test('batch fails → still signed in, needsConsent; after a restart '
        '(draft gone) the retry uses the Auth displayName', () async {
      final TestBackend backend = TestBackend();
      final SessionViewModel session = backend.session();
      backend.firestore.failNextWrite = 'unavailable';

      expect(await _signUp(backend), _authError(AuthError.offline));
      await pumpEventQueue();

      expect(backend.authService.currentUser, isNotNull);
      expect(
        backend.authService.calls,
        isNot(contains('sendEmailVerification')),
      );
      expect(session.status, SessionStatus.needsConsent);

      // Retry from the Consent screen with no draft (it was cleared).
      expect(
        await backend.auth.completeProfile(
          draftName: null,
          terms: true,
          dataProcessing: true,
        ),
        isA<Ok<void>>(),
      );
      await pumpEventQueue();

      expect(backend.firestore.writes.last.user!['name'], 'Ana Cruz');
      expect(session.status, SessionStatus.ready);
      // No second account was created.
      expect(
        backend.authService.calls.where((c) => c == 'createUser'),
        hasLength(1),
      );
    });
  });

  group('signInWithGoogle', () {
    const AppUser googleUser = AppUser(
      uid: 'g1',
      email: 'maria@example.com',
      displayName: 'Maria',
      emailVerified: true,
    );

    TestBackend backendWithGoogle() {
      final TestBackend backend = TestBackend();
      backend.google.nextIdToken = 'token-g1';
      backend.authService.googleUsers['token-g1'] = googleUser;
      return backend;
    }

    test('cancel → cancelled, nobody signed in', () async {
      final TestBackend backend = TestBackend(); // no token = cancel

      expect(
        await backend.auth.signInWithGoogle(),
        _authError(AuthError.cancelled),
      );
      expect(backend.authService.currentUser, isNull);
    });

    test('another Google error → googleFailed', () async {
      final TestBackend backend = backendWithGoogle();
      backend.google.failCode = 'clientConfigurationError';

      expect(
        await backend.auth.signInWithGoogle(),
        _authError(AuthError.googleFailed),
      );
    });

    test('new Google user → needsConsent, then completeProfile → ready '
        'with the Google name and privacy defaults', () async {
      final TestBackend backend = backendWithGoogle();
      final SessionViewModel session = backend.session();

      expect(await backend.auth.signInWithGoogle(), isA<Ok<void>>());
      await pumpEventQueue();
      expect(session.status, SessionStatus.needsConsent);
      expect(backend.firestore.writes, isEmpty); // BR-02

      await backend.auth.completeProfile(terms: true, dataProcessing: true);
      await pumpEventQueue();

      final write = backend.firestore.writes.single;
      expect(write.user!['name'], 'Maria');
      expect(write.consent['crash'], isFalse);
      expect(write.consent['tips'], isFalse);
      expect(session.status, SessionStatus.ready);
    });

    test('returning user on the current policy → ready', () async {
      final TestBackend backend = backendWithGoogle();
      backend.firestore.users['g1'] = {
        'name': 'Maria',
        'email': 'maria@example.com',
        'policyVersion': kBasePolicyVersion,
        'settings': {'tips': false, 'crash': false},
      };
      final SessionViewModel session = backend.session();

      await backend.auth.signInWithGoogle();
      await pumpEventQueue();

      expect(session.status, SessionStatus.ready);
    });

    test('returning user on an old policy → needsConsent, '
        'acceptPolicy → ready', () async {
      final TestBackend backend = backendWithGoogle();
      backend.firestore.users['g1'] = {
        'name': 'Maria',
        'email': 'maria@example.com',
        'policyVersion': '2025-01-01',
        'settings': {'tips': true, 'crash': false},
      };
      final SessionViewModel session = backend.session();

      await backend.auth.signInWithGoogle();
      await pumpEventQueue();
      expect(session.status, SessionStatus.needsConsent);

      await backend.users.acceptPolicy(
        uid: 'g1',
        terms: true,
        dataProcessing: true,
      );
      await pumpEventQueue();

      expect(session.status, SessionStatus.ready);
      expect(backend.firestore.writes.single.consent['tips'], isTrue);
    });
  });

  group('signInWithEmail', () {
    test('wrong password and unknown email give the same error', () async {
      final TestBackend backend = TestBackend();
      await _signUp(backend);
      await backend.auth.signOut();

      expect(
        await backend.auth.signInWithEmail(
          email: 'ana@example.com',
          password: 'wrong',
        ),
        _authError(AuthError.wrongCredentials),
      );
      expect(
        await backend.auth.signInWithEmail(
          email: 'nobody@example.com',
          password: 'secret123',
        ),
        _authError(AuthError.wrongCredentials),
      );
    });
  });

  group('resendVerificationEmail', () {
    test('sends the email to the signed-in user', () async {
      final TestBackend backend = TestBackend();
      await _signUp(backend);
      backend.authService.calls.clear();

      expect(await backend.auth.resendVerificationEmail(), isA<Ok<void>>());
      expect(backend.authService.calls, ['sendEmailVerification']);
    });

    test('too many requests → tooManyAttempts', () async {
      final TestBackend backend = TestBackend();
      await _signUp(backend);
      backend.authService.failNext['sendEmailVerification'] =
          'too-many-requests';

      expect(
        await backend.auth.resendVerificationEmail(),
        _authError(AuthError.tooManyAttempts),
      );
    });

    test('offline → offline', () async {
      final TestBackend backend = TestBackend();
      await _signUp(backend);
      backend.authService.failNext['sendEmailVerification'] =
          'network-request-failed';

      expect(
        await backend.auth.resendVerificationEmail(),
        _authError(AuthError.offline),
      );
    });

    test('nobody signed in → unknown', () async {
      final TestBackend backend = TestBackend();

      expect(
        await backend.auth.resendVerificationEmail(),
        _authError(AuthError.unknown),
      );
    });
  });

  test('signOut signs out of Google and Firebase', () async {
    final TestBackend backend = TestBackend();
    final SessionViewModel session = backend.session();
    await _signUp(backend);
    await pumpEventQueue();

    expect(await backend.auth.signOut(), isA<Ok<void>>());
    await pumpEventQueue();

    expect(backend.google.calls, contains('signOut'));
    expect(backend.authService.calls.last, 'signOut');
    expect(session.status, SessionStatus.signedOut);
  });
}
