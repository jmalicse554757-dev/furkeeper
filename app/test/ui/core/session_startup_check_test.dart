import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/app/config/policy.dart';
import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/ui/core/session/session_viewmodel.dart';

import '../../helpers/test_backend.dart';

const AppUser _ana = AppUser(uid: 'u1', email: 'ana@example.com');

/// A user remembered from last time, with a current profile.
TestBackend _rememberedUser() {
  final TestBackend backend = TestBackend();
  backend.firestore.users['u1'] = {
    'name': 'Ana',
    'email': 'ana@example.com',
    'policyVersion': kBasePolicyVersion,
    'settings': {'tips': false, 'crash': false},
  };
  backend.authService.signInDirectly(_ana);
  return backend;
}

List<SessionStatus> _record(SessionViewModel session) {
  final List<SessionStatus> seen = [session.status];
  session.addListener(() {
    if (seen.last != session.status) seen.add(session.status);
  });
  return seen;
}

void main() {
  group('startup account check (Q2)', () {
    for (final String code in [
      'user-not-found', // deleted in the console
      'user-disabled',
      'user-token-expired',
      'invalid-user-token',
    ]) {
      test('$code → signed out, never ready', () async {
        final TestBackend backend = _rememberedUser();
        backend.authService.failNext['reload'] = code;
        final SessionViewModel session = backend.session();
        final List<SessionStatus> seen = _record(session);

        await pumpEventQueue();

        expect(session.status, SessionStatus.signedOut);
        expect(seen, isNot(contains(SessionStatus.ready)));
        expect(backend.authService.currentUser, isNull);
        expect(backend.google.calls, contains('signOut'));
      });
    }

    test('offline → nothing changes (ready)', () async {
      final TestBackend backend = _rememberedUser();
      backend.authService.failNext['reload'] = 'network-request-failed';
      final SessionViewModel session = backend.session();

      await pumpEventQueue();

      expect(session.status, SessionStatus.ready);
      expect(backend.authService.currentUser, isNotNull);
    });

    test('a valid account → ready after one reload', () async {
      final TestBackend backend = _rememberedUser();
      final SessionViewModel session = backend.session();

      await pumpEventQueue();

      expect(session.status, SessionStatus.ready);
      expect(
        backend.authService.calls.where((c) => c == 'reload'),
        hasLength(1),
      );
    });

    test('signed out at start → no reload, and none after a later '
        'sign-in', () async {
      final TestBackend backend = TestBackend();
      backend.firestore.users['u1'] = {
        'name': 'Ana',
        'email': 'ana@example.com',
        'policyVersion': kBasePolicyVersion,
        'settings': {'tips': false, 'crash': false},
      };
      final SessionViewModel session = backend.session();
      await pumpEventQueue();

      backend.authService.signInDirectly(_ana);
      await pumpEventQueue();

      expect(session.status, SessionStatus.ready);
      expect(backend.authService.calls, isNot(contains('reload')));
    });

    testWidgets('a stuck reload holds the Splash at most 3 s', (
      tester,
    ) async {
      final TestBackend backend = _rememberedUser();
      backend.authService.reloadGate = Completer<void>();
      final SessionViewModel session = backend.session();
      await tester.pump();
      expect(session.status, SessionStatus.loading);

      await tester.pump(const Duration(milliseconds: 2999));
      expect(session.status, SessionStatus.loading);

      await tester.pump(const Duration(milliseconds: 1));
      expect(session.status, SessionStatus.ready);

      backend.authService.reloadGate!.complete(); // late answer: no change
      await tester.pump();
      expect(session.status, SessionStatus.ready);
    });
  });
}
