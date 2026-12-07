import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/auth/sign_up_draft.dart';
import 'package:furkeeper/ui/core/widgets/google_button.dart';
import 'package:furkeeper/ui/core/widgets/password_checklist.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/utils/validators.dart';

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
  group('Sign up (3)', () {
    testWidgets('fields, labels, autofill, no prefilled values', (
      tester,
    ) async {
      await _open(tester, AppPaths.signUp);

      expect(find.text('Create your account'), findsOneWidget);
      expect(find.text('Step 1 of 2'), findsOneWidget);
      // B2: the live checklist replaces the helper sentence.
      expect(find.byType(PasswordChecklist), findsOneWidget);
      expect(find.text(Validators.passwordHelp), findsNothing);
      for (final String label in ['Full name', 'Email', 'Password']) {
        expect(
          _editable(tester, label).controller.text,
          isEmpty,
          reason: label,
        );
        expect(_editable(tester, label).autofillHints, isNotEmpty);
      }
      expect(find.text(GoogleButton.label), findsOneWidget);
    });

    testWidgets('Show/Hide toggles the password and its label', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await _open(tester, AppPaths.signUp);

      expect(_editable(tester, 'Password').obscureText, isTrue);
      expect(find.bySemanticsLabel('Show password'), findsOneWidget);

      await tester.tap(find.text('Show'));
      await tester.pump();

      expect(_editable(tester, 'Password').obscureText, isFalse);
      expect(find.bySemanticsLabel('Hide password'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('client checks show under each field', (tester) async {
      await _open(tester, AppPaths.signUp);
      await tester.enterText(_field('Full name'), '   ');
      await tester.enterText(_field('Email'), 'nope');
      await tester.enterText(_field('Password'), 'short');

      await _tap(tester, find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.text('Please enter your name.'), findsOneWidget);
      expect(find.text('Please check your email address.'), findsOneWidget);
      // The policy sentence shows as the error under the field.
      expect(find.text(Validators.passwordHelp), findsOneWidget);
      expect(find.text('Create your account'), findsOneWidget);
    });

    testWidgets('B2: the checklist ticks as you type', (tester) async {
      await _open(tester, AppPaths.signUp);
      expect(find.bySemanticsLabel('8+ characters, not yet'), findsOneWidget);
      expect(find.bySemanticsLabel('A lowercase letter, not yet'), findsOne);
      expect(find.bySemanticsLabel('A number, not yet'), findsOneWidget);
      await tester.enterText(_field('Password'), 'abc');
      await tester.pump();
      expect(find.bySemanticsLabel('A lowercase letter, done'), findsOne);
      expect(find.bySemanticsLabel('8+ characters, not yet'), findsOneWidget);
      await tester.enterText(_field('Password'), 'abcdefg1');
      await tester.pump();
      for (final String c in ['8+ characters', 'A lowercase letter', 'A number']) {
        expect(find.bySemanticsLabel('$c, done'), findsOneWidget, reason: c);
      }
      expect(find.text(Validators.passwordHelp), findsNothing);
    });

    testWidgets('name is capped at 50 UTF-16 units, like the Rules', (
      tester,
    ) async {
      await _open(tester, AppPaths.signUp);
      await tester.enterText(_field('Full name'), 'a' * 60);
      expect(_editable(tester, 'Full name').controller.text, 'a' * 50);

      // 🐶 counts as 2 in the Rules: typing 60 leaves 25.
      await tester.enterText(_field('Full name'), '');
      await tester.enterText(_field('Full name'), '🐶' * 60);
      expect(_editable(tester, 'Full name').controller.text, '🐶' * 25);
    });

    testWidgets('Continue saves the draft and opens Consent, no Auth call', (
      tester,
    ) async {
      final SignUpDraft draft = SignUpDraft();
      final UserRepositoryFake users = UserRepositoryFake();
      final AuthRepositoryFake auth = AuthRepositoryFake(users: users);
      await _open(
        tester,
        AppPaths.signUp,
        draft: draft,
        auth: auth,
        users: users,
      );

      await tester.enterText(_field('Full name'), 'Ana Cruz');
      await tester.enterText(_field('Email'), 'ana@example.com');
      await tester.enterText(_field('Password'), 'secret123');
      await _tap(tester, find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.text('Your privacy'), findsOneWidget);
      expect(draft.hasDraft, isTrue);
      expect(auth.calls, isEmpty);
    });
  });
}
