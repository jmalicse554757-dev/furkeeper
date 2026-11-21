import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/auth/consent_screen.dart';
import 'package:furkeeper/ui/auth/sign_up_draft.dart';
import 'package:furkeeper/ui/core/widgets/google_button.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/ui/legal/legal_screen.dart';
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

FilledButton _filled(WidgetTester tester, String label) =>
    tester.widget<FilledButton>(find.widgetWithText(FilledButton, label));

void main() {
  group('Sign up (3)', () {
    testWidgets('fields, labels, autofill, no prefilled values', (
      tester,
    ) async {
      await _open(tester, AppPaths.signUp);

      expect(find.text('Create your account'), findsOneWidget);
      expect(find.text('Step 1 of 2'), findsOneWidget);
      expect(find.text(Validators.passwordHelp), findsOneWidget);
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
      // The helper is replaced by the same text as an error.
      expect(find.text(Validators.passwordHelp), findsOneWidget);
      expect(find.text('Create your account'), findsOneWidget);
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

  group('Consent (4)', () {
    SignUpDraft withDraft() =>
        SignUpDraft()
          ..set(name: 'Ana', email: 'ana@example.com', password: 'secret123');

    testWidgets('a) email sign-up texts; Create account disabled until '
        'both ticks', (tester) async {
      await _open(tester, AppPaths.consent, draft: withDraft());

      expect(
        find.text("Step 2 of 2 · Here's what we do with your data."),
        findsOneWidget,
      );
      expect(_filled(tester, 'Create account').onPressed, isNull);
      expect(find.text(ConsentScreen.tickBoth), findsOneWidget);

      await _tap(tester, find.byType(Checkbox).first);
      await tester.pump();
      expect(_filled(tester, 'Create account').onPressed, isNull);

      await _tap(tester, find.byType(Checkbox).last);
      await tester.pump();
      expect(_filled(tester, 'Create account').onPressed, isNotNull);
      expect(find.text(ConsentScreen.tickBoth), findsNothing);
    });

    testWidgets('boxes start unticked; the whole row toggles', (tester) async {
      await _open(tester, AppPaths.consent, draft: withDraft());

      for (final Checkbox box in tester.widgetList<Checkbox>(
        find.byType(Checkbox),
      )) {
        expect(box.value, isFalse);
      }
      await tester.tap(
        find.textContaining('Data Privacy Act of 2012', findRichText: true),
      );
      await tester.pump();
      expect(
        tester.widgetList<Checkbox>(find.byType(Checkbox)).last.value,
        isTrue,
      );
    });

    testWidgets('b) new Google user text; Back signs out', (tester) async {
      final UserRepositoryFake users = UserRepositoryFake();
      final AuthRepositoryFake auth = AuthRepositoryFake(
        users: users,
        signedIn: const AppUser(uid: 'g1', email: 'maria@example.com'),
      );
      await _open(
        tester,
        AppPaths.consent,
        session: FakeSession(status: SessionStatus.needsConsent),
        auth: auth,
        users: users,
      );

      expect(find.text("Here's what we do with your data."), findsOneWidget);
      expect(find.text('Create account'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Back'));
      await tester.pumpAndSettle();
      expect(auth.currentUser, isNull);
    });

    testWidgets('c) new policy text and button', (tester) async {
      await _open(
        tester,
        AppPaths.consent,
        session: FakeSession(
          status: SessionStatus.needsConsent,
          hasProfile: true,
        ),
      );

      expect(
        find.text(
          'We updated our Terms and Privacy Policy. Please review to continue.',
        ),
        findsOneWidget,
      );
      expect(find.text('Accept and continue'), findsOneWidget);
    });

    testWidgets('an error shows above the button', (tester) async {
      final UserRepositoryFake users = UserRepositoryFake();
      final AuthRepositoryFake auth = AuthRepositoryFake(users: users)
        ..failNext = AuthError.offline;
      await _open(
        tester,
        AppPaths.consent,
        draft: withDraft(),
        auth: auth,
        users: users,
      );
      await _tap(tester, find.byType(Checkbox).first);
      await _tap(tester, find.byType(Checkbox).last);
      await tester.pump();

      await _tap(tester, find.text('Create account'));
      await tester.pumpAndSettle();

      expect(find.text(AuthError.offline.message!), findsOneWidget);
    });

    testWidgets('busy state blocks a second tap', (tester) async {
      final UserRepositoryFake users = UserRepositoryFake();
      final AuthRepositoryFake auth = AuthRepositoryFake(users: users)
        ..gate = Completer<void>();
      await _open(
        tester,
        AppPaths.consent,
        draft: withDraft(),
        auth: auth,
        users: users,
      );
      await _tap(tester, find.byType(Checkbox).first);
      await _tap(tester, find.byType(Checkbox).last);
      await tester.pump();

      await _tap(tester, find.text('Create account'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.byType(FilledButton), warnIfMissed: false);
      await tester.pump();

      auth.gate!.complete();
      await tester.pumpAndSettle();
      expect(auth.calls['signUpWithEmail'], 1);
    });

    testWidgets('Terms link opens the Terms page', (tester) async {
      await _open(tester, AppPaths.consent, draft: withDraft());

      await tester.tapOnText(find.textRange.ofSubstring('Terms'));
      await tester.pumpAndSettle();

      expect(find.text(LegalScreen.draftBanner), findsOneWidget);
    });
  });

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

  group('Forgot password (14)', () {
    Future<void> sendFor(WidgetTester tester, String email) async {
      await tester.enterText(_field('Email'), email);
      await _tap(tester, find.text('Send reset link'));
      await tester.pumpAndSettle();
    }

    Future<void> endCooldown(WidgetTester tester) async {
      await tester.pump(const Duration(seconds: 61));
    }

    testWidgets('Sent state never confirms the account', (tester) async {
      final UserRepositoryFake users = UserRepositoryFake();
      final AuthRepositoryFake auth = AuthRepositoryFake(users: users)
        ..failNext = AuthError.wrongCredentials; // like user-not-found
      await _open(tester, AppPaths.forgotPassword, auth: auth, users: users);

      await sendFor(tester, 'nobody@example.com');

      expect(find.text('Check your email'), findsOneWidget);
      expect(
        find.text(
          'If an account exists for nobody@example.com, we sent a link to '
          'set a new password.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('hour'), findsNothing);
      await endCooldown(tester);
    });

    testWidgets('offline stays on Ask with a message', (tester) async {
      final UserRepositoryFake users = UserRepositoryFake();
      final AuthRepositoryFake auth = AuthRepositoryFake(users: users)
        ..failNext = AuthError.offline;
      await _open(tester, AppPaths.forgotPassword, auth: auth, users: users);

      await sendFor(tester, 'ana@example.com');

      expect(find.text('Send reset link'), findsOneWidget);
      expect(find.text(AuthError.offline.message!), findsOneWidget);
    });

    testWidgets('Resend has a 60 s cooldown, then "Sent again"', (
      tester,
    ) async {
      final UserRepositoryFake users = UserRepositoryFake();
      final AuthRepositoryFake auth = AuthRepositoryFake(users: users);
      await _open(tester, AppPaths.forgotPassword, auth: auth, users: users);
      await sendFor(tester, 'ana@example.com');

      expect(find.text('Resend in 60 s'), findsOneWidget);
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Resend'))
            .onPressed,
        isNull,
      );

      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Resend in 59 s'), findsOneWidget);

      await tester.pump(const Duration(seconds: 59));
      await _tap(tester, find.widgetWithText(TextButton, 'Resend'));
      await tester.pumpAndSettle();

      expect(find.text('Sent again · Resend in 60 s'), findsOneWidget);
      expect(auth.calls['sendPasswordReset'], 2);
      await endCooldown(tester);
    });

    testWidgets('BR-30: no fly-in with reduce motion', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await _open(tester, AppPaths.forgotPassword);

      await tester.enterText(_field('Email'), 'ana@example.com');
      await _tap(tester, find.text('Send reset link'));
      await tester.pump();
      await tester.pump();

      final Opacity opacity = tester.widget<Opacity>(
        find.descendant(
          of: find.byKey(const ValueKey('sentIcon')),
          matching: find.byType(Opacity),
        ),
      );
      expect(opacity.opacity, 1);
      await endCooldown(tester);
    });
  });

  group('Legal pages', () {
    for (final (String path, String title) in [
      (AppPaths.legalTerms, 'Terms'),
      (AppPaths.legalPrivacy, 'Privacy Policy'),
    ]) {
      testWidgets('$title shows the DRAFT banner and text', (tester) async {
        await _open(tester, path, session: FakeSession());
        // The first asset read needs a moment of real time.
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();

        expect(find.text(title), findsWidgets);
        expect(find.text(LegalScreen.draftBanner), findsOneWidget);
        expect(find.textContaining('Phase 1 school project'), findsWidgets);
        expect(find.textContaining('{policyVersion}'), findsNothing);
      });
    }
  });

  testWidgets('the Google G asset loads', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: GoogleMark())),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(GoogleMark)), const Size(20, 20));
  });
}
