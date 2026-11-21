import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/ui/auth/sign_up_draft.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/ui/core/session/session_viewmodel.dart';
import 'package:furkeeper/utils/result.dart';

import '../../../helpers/pump_app.dart';
import '../../../helpers/test_backend.dart';
import '../../../helpers/track.dart';

/// Every account action gives up after 30 s with AuthError.timeout
/// (Decisions Log 2026-11-16). Fake time: nothing really waits.
void main() {
  const Duration almost = Duration(seconds: 29);
  const Duration rest = Duration(seconds: 1);

  void expectTimeout(Track<Result<void>> action) {
    expect(action.done, isTrue);
    expect(
      action.value,
      isA<Error<void>>().having(
        (e) => (e.error as AuthException).error,
        'error',
        AuthError.timeout,
      ),
    );
  }

  Future<Result<void>> signUp(TestBackend backend) =>
      backend.auth.signUpWithEmail(
        name: 'Ana Cruz',
        email: 'ana@example.com',
        password: 'secret123',
        terms: true,
        dataProcessing: true,
      );

  testWidgets('message text', (tester) async {
    expect(
      AuthError.timeout.message,
      'This is taking too long. Check your connection and try again.',
    );
  });

  testWidgets('sign up stuck creating the account → timeout at 30 s', (
    tester,
  ) async {
    final TestBackend backend = TestBackend();
    backend.authService.hang.add('createUser');
    final Track<Result<void>> action = Track(signUp(backend));

    await tester.pump(almost);
    expect(action.done, isFalse);
    await tester.pump(rest);
    expectTimeout(action);
    expect(backend.firestore.writes, isEmpty);
  });

  testWidgets('sign up stuck on the batch → timeout; no verification email; '
      'still signed in, so the retry path takes over', (tester) async {
    final TestBackend backend = TestBackend();
    backend.firestore.hangWrites = true;
    final Track<Result<void>> action = Track(signUp(backend));

    await tester.pump(almost);
    expect(action.done, isFalse);
    await tester.pump(rest);
    expectTimeout(action);
    expect(backend.authService.calls, ['createUser', 'updateDisplayName']);
    expect(backend.auth.currentUser, isNotNull);
  });

  testWidgets('sign up stuck on the verification email → timeout; '
      'account and profile kept', (tester) async {
    final TestBackend backend = TestBackend();
    backend.authService.hang.add('sendEmailVerification');
    final Track<Result<void>> action = Track(signUp(backend));

    await tester.pump(const Duration(seconds: 30));
    expectTimeout(action);
    // The account and profile exist; only the email is unconfirmed.
    expect(backend.firestore.users, hasLength(1));
  });

  testWidgets('completeProfile stuck → timeout', (tester) async {
    final TestBackend backend = TestBackend();
    backend.authService.signInDirectly(
      const AppUser(uid: 'g1', email: 'maria@example.com'),
    );
    backend.firestore.hangWrites = true;
    final Track<Result<void>> action = Track(
      backend.auth.completeProfile(terms: true, dataProcessing: true),
    );

    await tester.pump(almost);
    expect(action.done, isFalse);
    await tester.pump(rest);
    expectTimeout(action);
  });

  testWidgets('log in stuck → timeout', (tester) async {
    final TestBackend backend = TestBackend();
    backend.authService.hang.add('signIn');
    final Track<Result<void>> action = Track(
      backend.auth.signInWithEmail(
        email: 'ana@example.com',
        password: 'secret123',
      ),
    );

    await tester.pump(almost);
    expect(action.done, isFalse);
    await tester.pump(rest);
    expectTimeout(action);
  });

  testWidgets('Google: time in the account picker is not counted', (
    tester,
  ) async {
    final TestBackend backend = TestBackend();
    backend.google.pickerGate = Completer<void>();
    backend.google.nextIdToken = 'token-1';
    backend.authService.googleUsers['token-1'] = const AppUser(
      uid: 'g1',
      email: 'maria@example.com',
    );
    final Track<Result<void>> action = Track(backend.auth.signInWithGoogle());

    await tester.pump(const Duration(seconds: 45)); // still choosing
    expect(action.done, isFalse);
    backend.google.pickerGate!.complete();
    await tester.pump();

    expect(action.done, isTrue);
    expect(action.value, isA<Ok<void>>());
  });

  testWidgets('Google: the Firebase step stuck → timeout', (tester) async {
    final TestBackend backend = TestBackend();
    backend.google.nextIdToken = 'token-1';
    backend.authService.hang.add('signInWithGoogle');
    final Track<Result<void>> action = Track(backend.auth.signInWithGoogle());

    await tester.pump(almost);
    expect(action.done, isFalse);
    await tester.pump(rest);
    expectTimeout(action);
  });

  testWidgets('password reset stuck → timeout', (tester) async {
    final TestBackend backend = TestBackend();
    backend.authService.hang.add('sendPasswordReset');
    final Track<Result<void>> action = Track(
      backend.auth.sendPasswordReset('ana@example.com'),
    );

    await tester.pump(almost);
    expect(action.done, isFalse);
    await tester.pump(rest);
    expectTimeout(action);
  });

  testWidgets('resend verification stuck → timeout', (tester) async {
    final TestBackend backend = TestBackend();
    backend.authService.signInDirectly(
      const AppUser(uid: 'u1', email: 'ana@example.com'),
    );
    backend.authService.hang.add('sendEmailVerification');
    final Track<Result<void>> action = Track(
      backend.auth.resendVerificationEmail(),
    );

    await tester.pump(almost);
    expect(action.done, isFalse);
    await tester.pump(rest);
    expectTimeout(action);
  });

  testWidgets('acceptPolicy stuck → timeout', (tester) async {
    final TestBackend backend = TestBackend();
    backend.firestore.users['u1'] = {
      'name': 'Ana',
      'email': 'ana@example.com',
      'createdAt': DateTime(2026, 1, 1),
      'policyVersion': '2026-01-01',
      'settings': {
        'remindAt': '08:00',
        'quietFrom': '22:00',
        'quietTo': '07:00',
        'buddy': 'mochi',
        'tips': false,
        'crash': false,
      },
    };
    // Load the latest profile (a stream: real time, then back to fake).
    await tester.runAsync(() => backend.users.watchProfile('u1').first);
    backend.firestore.hangWrites = true;
    final Track<Result<void>> action = Track(
      backend.users.acceptPolicy(uid: 'u1', terms: true, dataProcessing: true),
    );

    await tester.pump(almost);
    expect(action.done, isFalse);
    await tester.pump(rest);
    expectTimeout(action);
  });

  testWidgets('Log in screen: busy until 30 s, then the message and the '
      'button works again', (tester) async {
    final TestBackend backend = TestBackend();
    final SessionViewModel session = backend.session();
    backend.authService.hang.add('signIn');
    await pumpApp(
      tester,
      session: session,
      signUpDraft: SignUpDraft(),
      authRepository: backend.auth,
      userRepository: backend.users,
      onboardingRepository: backend.onboarding,
    );
    expect(session.status, SessionStatus.signedOut);
    expect(find.text('Welcome back'), findsOneWidget);

    Finder field(String label) => find.descendant(
      of: find
          .ancestor(of: find.text(label), matching: find.byType(Column))
          .first,
      matching: find.byType(TextField),
    );
    await tester.enterText(field('Email'), 'ana@example.com');
    await tester.enterText(field('Password'), 'secret123');
    final Finder logIn = find.text('Log in');
    await tester.ensureVisible(logIn);
    await tester.pump();
    await tester.tap(logIn);
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pump(almost);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text(AuthError.timeout.message!), findsNothing);

    await tester.pump(rest);
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text(AuthError.timeout.message!), findsOneWidget);
    expect(find.text('Log in'), findsOneWidget);
  });
}
