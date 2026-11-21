import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/auth/sign_up_draft.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';

import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

/// Opens [location] with the given session and fakes.
Future<GoRouter> _open(
  WidgetTester tester,
  String location, {
  FakeSession? session,
  SignUpDraft? draft,
  AuthRepositoryFake? auth,
  UserRepositoryFake? users,
}) async {
  final GoRouter router = await pumpApp(
    tester,
    session: session ?? FakeSession(status: SessionStatus.signedOut),
    signUpDraft: draft,
    authRepository: auth,
    userRepository: users,
  );
  router.go(location);
  await tester.pumpAndSettle();
  return router;
}

Finder _field(String label) => find.descendant(
  of: find.ancestor(of: find.text(label), matching: find.byType(Column)).first,
  matching: find.byType(TextField),
);

EditableText _editable(WidgetTester tester, String label) =>
    tester.widget<EditableText>(
      find.descendant(of: _field(label), matching: find.byType(EditableText)),
    );

/// Scrolls [finder] into view, then taps it (the account pages are taller
/// than the 800×600 test screen).
Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
}

void main() {
  group('Log in (13)', () {
    testWidgets('fields, no prefilled values, Mochi header', (tester) async {
      await _open(tester, AppPaths.logIn);

      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.text('Mochi missed you.'), findsOneWidget);
      expect(_editable(tester, 'Email').controller.text, isEmpty);
      expect(_editable(tester, 'Password').controller.text, isEmpty);
      expect(_editable(tester, 'Password').obscureText, isTrue);
    });

    testWidgets('wrong credentials → exact message (BR-03)', (tester) async {
      await _open(tester, AppPaths.logIn);
      await tester.enterText(_field('Email'), 'ana@example.com');
      await tester.enterText(_field('Password'), 'wrong123');

      await _tap(tester, find.widgetWithText(FilledButton, 'Log in'));
      await tester.pumpAndSettle();

      expect(find.text('Email or password is wrong.'), findsOneWidget);
    });

    testWidgets('busy state blocks a second tap', (tester) async {
      final UserRepositoryFake users = UserRepositoryFake();
      final AuthRepositoryFake auth = AuthRepositoryFake(users: users)
        ..gate = Completer<void>();
      await _open(tester, AppPaths.logIn, auth: auth, users: users);
      await tester.enterText(_field('Email'), 'ana@example.com');
      await tester.enterText(_field('Password'), 'secret123');

      await _tap(tester, find.widgetWithText(FilledButton, 'Log in'));
      await tester.pump();
      await tester.tap(find.byType(FilledButton), warnIfMissed: false);
      await tester.pump();

      auth.gate!.complete();
      await tester.pumpAndSettle();
      expect(auth.calls['signInWithEmail'], 1);
    });

    testWidgets('links: Forgot password and Create account', (tester) async {
      await _open(tester, AppPaths.logIn);

      await _tap(tester, find.text('Forgot password?'));
      await tester.pumpAndSettle();
      expect(find.text('Send reset link'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Back to log in'));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Create account'));
      await tester.pumpAndSettle();
      expect(find.text('Create your account'), findsOneWidget);
    });

    testWidgets('Forgot password is pre-filled with the trimmed email', (
      tester,
    ) async {
      final UserRepositoryFake users = UserRepositoryFake();
      final AuthRepositoryFake auth = AuthRepositoryFake(users: users);
      await _open(tester, AppPaths.logIn, auth: auth, users: users);
      await tester.enterText(_field('Email'), '  ana@example.com  ');

      await _tap(tester, find.text('Forgot password?'));
      await tester.pumpAndSettle();

      expect(find.text('Send reset link'), findsOneWidget);
      expect(_editable(tester, 'Email').controller.text, 'ana@example.com');
      // Nothing is sent until the user taps "Send reset link".
      expect(auth.calls['sendPasswordReset'] ?? 0, 0);
      expect(find.text('Check your email'), findsNothing);
    });

    testWidgets('Forgot password is empty when Log in had no email', (
      tester,
    ) async {
      await _open(tester, AppPaths.logIn);

      await _tap(tester, find.text('Forgot password?'));
      await tester.pumpAndSettle();

      expect(find.text('Send reset link'), findsOneWidget);
      expect(_editable(tester, 'Email').controller.text, isEmpty);
    });

    testWidgets('the pre-filled email can still be changed', (tester) async {
      final UserRepositoryFake users = UserRepositoryFake();
      final AuthRepositoryFake auth = AuthRepositoryFake(users: users);
      await _open(tester, AppPaths.logIn, auth: auth, users: users);
      await tester.enterText(_field('Email'), 'ana@example.com');
      await _tap(tester, find.text('Forgot password?'));
      await tester.pumpAndSettle();

      await tester.enterText(_field('Email'), 'new@example.com');
      await _tap(tester, find.text('Send reset link'));
      await tester.pumpAndSettle();

      expect(auth.calls['sendPasswordReset'], 1);
      expect(
        find.text(
          'If an account exists for new@example.com, we sent a link to '
          'set a new password.',
        ),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 61)); // end the cooldown
    });
  });
}
