import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/app/config/policy.dart';
import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/ui/core/session/session_viewmodel.dart';

import '../../../helpers/test_backend.dart';

const AppUser _ana = AppUser(uid: 'u1', email: 'ana@example.com');

Map<String, Object?> _profile({String version = kBasePolicyVersion}) => {
  'name': 'Ana',
  'email': 'ana@example.com',
  'policyVersion': version,
  'settings': {'tips': false, 'crash': false},
};

void main() {
  test('signed out → signedOut', () async {
    final SessionViewModel session = TestBackend().session();
    expect(session.status, SessionStatus.loading);

    await pumpEventQueue();

    expect(session.status, SessionStatus.signedOut);
  });

  test('signed in with a current profile → ready', () async {
    final TestBackend backend = TestBackend();
    backend.firestore.users['u1'] = _profile();
    backend.authService.signInDirectly(_ana);

    final SessionViewModel session = backend.session();
    await pumpEventQueue();

    expect(session.status, SessionStatus.ready);
    expect(session.profile!.name, 'Ana');
  });

  test('old policyVersion → needsConsent (BR-05)', () async {
    final TestBackend backend = TestBackend();
    backend.firestore.users['u1'] = _profile(version: '2025-01-01');
    backend.authService.signInDirectly(_ana);

    final SessionViewModel session = backend.session();
    await pumpEventQueue();

    expect(session.status, SessionStatus.needsConsent);
  });

  test('newer policyVersion (accepted in a newer app) → ready (F17)', () async {
    final TestBackend backend = TestBackend();
    backend.firestore.users['u1'] = _profile(version: '2099-01-01');
    backend.authService.signInDirectly(_ana);
    final SessionViewModel session = backend.session();
    await pumpEventQueue();
    expect(session.status, SessionStatus.ready);
  });

  test('acceptPolicy never writes an older version over a newer one', () async {
    final TestBackend backend = TestBackend();
    backend.firestore.users['u1'] = _profile(version: '2099-01-01');
    backend.authService.signInDirectly(_ana);
    final SessionViewModel session = backend.session();
    await pumpEventQueue();
    expect(session.status, SessionStatus.ready);
    await backend.users.acceptPolicy(
      uid: 'u1',
      terms: true,
      dataProcessing: true,
    );
    expect(backend.firestore.writes, isEmpty);
    expect(backend.firestore.users['u1']!['policyVersion'], '2099-01-01');
  });

  group('cache then server (includeMetadataChanges)', () {
    late TestBackend backend;
    late SessionViewModel session;

    setUp(() async {
      backend = TestBackend();
      backend.firestore.emitInitialFromServer = false;
      backend.authService.signInDirectly(_ana);
      session = backend.session();
      await pumpEventQueue();
    });

    test('cache-missing → loading → server-missing → needsConsent', () async {
      backend.firestore.emit('u1', data: null, fromCache: true);
      await pumpEventQueue();
      expect(session.status, SessionStatus.loading);

      backend.firestore.emit('u1', data: null, fromCache: false);
      await pumpEventQueue();
      expect(session.status, SessionStatus.needsConsent);
    });

    test('cache-missing → server-present → ready', () async {
      backend.firestore.emit('u1', data: null, fromCache: true);
      await pumpEventQueue();
      expect(session.status, SessionStatus.loading);

      backend.firestore.emit('u1', data: _profile(), fromCache: false);
      await pumpEventQueue();
      expect(session.status, SessionStatus.ready);
    });
  });

  group('profile stream errors never mean needsConsent', () {
    for (final String code in ['permission-denied', 'unavailable']) {
      test('$code while loading → stays loading, lastError set', () async {
        final TestBackend backend = TestBackend();
        backend.firestore.emitInitialFromServer = false;
        backend.authService.signInDirectly(_ana);
        final SessionViewModel session = backend.session();
        await pumpEventQueue();

        backend.firestore.emitError('u1', code);
        await pumpEventQueue();

        expect(session.status, SessionStatus.loading);
        expect(session.lastError, code);
        expect(backend.firestore.writes, isEmpty);
      });
    }

    test('an error after ready keeps ready', () async {
      final TestBackend backend = TestBackend();
      backend.firestore.users['u1'] = _profile();
      backend.authService.signInDirectly(_ana);
      final SessionViewModel session = backend.session();
      await pumpEventQueue();

      backend.firestore.emitError('u1', 'unavailable');
      await pumpEventQueue();

      expect(session.status, SessionStatus.ready);
      expect(session.lastError, 'unavailable');
    });
  });

  test('ready → signedOut on sign-out', () async {
    final TestBackend backend = TestBackend();
    backend.firestore.users['u1'] = _profile();
    backend.authService.signInDirectly(_ana);
    final SessionViewModel session = backend.session();
    await pumpEventQueue();

    await backend.auth.signOut();
    await pumpEventQueue();

    expect(session.status, SessionStatus.signedOut);
    expect(session.profile, isNull);
  });

  test('onboardingSeen follows the repository', () async {
    final TestBackend backend = TestBackend(onboardingSeen: false);
    final SessionViewModel session = backend.session();
    await pumpEventQueue();
    expect(session.onboardingSeen, isFalse);

    await backend.onboarding.markOnboardingSeen();
    await pumpEventQueue();

    expect(session.onboardingSeen, isTrue);
  });

  test('reloadUser picks up emailVerified (BR-04)', () async {
    final TestBackend backend = TestBackend();
    backend.firestore.users['u1'] = _profile();
    backend.authService.signInDirectly(_ana);
    final SessionViewModel session = backend.session();
    await pumpEventQueue();
    expect(session.emailVerified, isFalse);

    backend.authService.signInDirectly(_ana.copyWith(emailVerified: true));
    await session.reloadUser();

    expect(session.emailVerified, isTrue);
    expect(session.status, SessionStatus.ready);
  });
}
