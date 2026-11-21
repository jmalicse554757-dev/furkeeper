import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/ui/home/home_screen.dart';
import 'package:furkeeper/app/config/policy.dart';
import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/onboarding/onboarding_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/ui/auth/sign_up_draft.dart';
import 'package:furkeeper/ui/auth/verify_email_sheet.dart';
import 'package:furkeeper/ui/core/widgets/google_button.dart';
import 'package:furkeeper/ui/core/session/session_viewmodel.dart';

import '../helpers/pump_app.dart';

/// The real session and router over in-memory repositories: whole user
/// journeys, no network.
class _App {
  _App({
    bool onboardingSeen = false,
    Map<String, UserProfile>? profiles,
    AppUser? signedIn,
  }) {
    users = UserRepositoryFake(profiles: profiles);
    auth = AuthRepositoryFake(users: users, signedIn: signedIn);
    onboarding = OnboardingRepositoryFake(seen: onboardingSeen);
    session = SessionViewModel(
      authRepository: auth,
      userRepository: users,
      onboardingRepository: onboarding,
    );
    addTearDown(session.dispose);
  }

  late final UserRepositoryFake users;
  late final AuthRepositoryFake auth;
  late final OnboardingRepositoryFake onboarding;
  late final SessionViewModel session;
  final SignUpDraft draft = SignUpDraft();

  Future<void> pump(WidgetTester tester) => pumpApp(
    tester,
    session: session,
    signUpDraft: draft,
    authRepository: auth,
    userRepository: users,
    onboardingRepository: onboarding,
  );
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _field(String label) => find.descendant(
  of: find.ancestor(of: find.text(label), matching: find.byType(Column)).first,
  matching: find.byType(TextField),
);

Future<void> _tickBothAndSubmit(WidgetTester tester, String button) async {
  await _tap(tester, find.byType(Checkbox).first);
  await _tap(tester, find.byType(Checkbox).last);
  await _tap(tester, find.text(button));
}

void main() {
  testWidgets('Welcome → Sign up → Consent → Add pet + Verify your email; '
      'draft gone', (tester) async {
    final _App app = _App();
    await app.pump(tester);
    expect(
      find.text("Your pet's vet booklet, now in your pocket"),
      findsOneWidget,
    );

    await _tap(tester, find.text('Skip'));
    expect(find.text('Create your account'), findsOneWidget);

    await tester.enterText(_field('Full name'), 'Ana Cruz');
    await tester.enterText(_field('Email'), 'ana@example.com');
    await tester.enterText(_field('Password'), 'secret123');
    await _tap(tester, find.text('Continue'));
    expect(
      find.text("Step 2 of 2 · Here's what we do with your data."),
      findsOneWidget,
    );

    await _tickBothAndSubmit(tester, 'Create account');

    expect(find.text('Add your first pet'), findsOneWidget);
    expect(find.text(VerifyEmailSheet.title), findsOneWidget);
    expect(
      find.textContaining('ana@example.com', findRichText: true),
      findsOneWidget,
    );
    expect(find.byType(SnackBar), findsNothing); // the old snackbar is gone
    expect(app.draft.hasDraft, isFalse);
    expect(app.draft.finishing, isFalse);
    final UserProfile profile = app.users.profileOf(app.auth.currentUser!.uid)!;
    expect(profile.name, 'Ana Cruz');
    expect(profile.settings.tips, isFalse);
    expect(profile.settings.crash, isFalse);

    await _tap(tester, find.text(VerifyEmailSheet.okLabel));
    expect(find.text(VerifyEmailSheet.title), findsNothing);
    expect(find.text('Add your first pet'), findsOneWidget);
  });

  testWidgets('email sign-up whose batch failed: the retry sends the '
      'verification email and shows the sheet', (tester) async {
    final _App app = _App(onboardingSeen: true);
    await app.pump(tester);
    await _tap(tester, find.text('Create account')); // from Log in
    await tester.enterText(_field('Full name'), 'Ana Cruz');
    await tester.enterText(_field('Email'), 'ana@example.com');
    await tester.enterText(_field('Password'), 'secret123');
    await _tap(tester, find.text('Continue'));

    app.users.failNextWrite = AuthError.offline;
    await _tickBothAndSubmit(tester, 'Create account');
    expect(find.text(AuthError.offline.message!), findsOneWidget);
    expect(app.auth.currentUser, isNotNull); // account made, no profile

    await _tap(tester, find.text('Create account'));

    expect(find.text('Add your first pet'), findsOneWidget);
    expect(find.text(VerifyEmailSheet.title), findsOneWidget);
    expect(app.auth.calls['completeProfile'], 1);
    expect(app.auth.calls['resendVerificationEmail'], 1);
  });

  testWidgets('Back from Consent keeps the typed values', (tester) async {
    final _App app = _App(onboardingSeen: true);
    await app.pump(tester);
    await _tap(tester, find.text('Create account')); // from Log in
    await tester.enterText(_field('Full name'), 'Ana Cruz');
    await tester.enterText(_field('Email'), 'ana@example.com');
    await tester.enterText(_field('Password'), 'secret123');
    await _tap(tester, find.text('Continue'));

    await _tap(tester, find.bySemanticsLabel('Back'));

    expect(find.text('Create your account'), findsOneWidget);
    expect(find.text('Ana Cruz'), findsOneWidget);
    expect(find.text('ana@example.com'), findsOneWidget);
  });

  testWidgets('Google new user → Consent (b) → Add pet', (tester) async {
    final _App app = _App(onboardingSeen: true);
    app.auth.googleAccount = const AppUser(
      uid: 'g1',
      email: 'maria@example.com',
      displayName: 'Maria',
    );
    await app.pump(tester);
    expect(find.text('Welcome back'), findsOneWidget);

    await _tap(tester, find.text(GoogleButton.label));
    expect(find.text("Here's what we do with your data."), findsOneWidget);

    await _tickBothAndSubmit(tester, 'Create account');

    expect(find.text('Add your first pet'), findsOneWidget);
    expect(find.text(VerifyEmailSheet.title), findsNothing);
    expect(app.auth.calls['resendVerificationEmail'], isNull);
    expect(app.users.profileOf('g1')!.name, 'Maria');
  });

  testWidgets('Log in → Home', (tester) async {
    final _App app = _App(onboardingSeen: true);
    await app.auth.signUpWithEmail(
      name: 'Ana',
      email: 'ana@example.com',
      password: 'secret123',
      terms: true,
      dataProcessing: true,
    );
    await app.auth.signOut();
    await app.pump(tester);
    expect(find.text('Welcome back'), findsOneWidget);

    await tester.enterText(_field('Email'), 'ana@example.com');
    await tester.enterText(_field('Password'), 'secret123');
    await _tap(tester, find.widgetWithText(FilledButton, 'Log in'));

    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('policy change → Consent (c) → Home (BR-05)', (tester) async {
    final _App app = _App(
      onboardingSeen: true,
      signedIn: const AppUser(uid: 'u1', email: 'ana@example.com'),
      profiles: {
        'u1': const UserProfile(
          name: 'Ana',
          email: 'ana@example.com',
          policyVersion: '2025-01-01',
        ),
      },
    );
    await app.pump(tester);
    expect(
      find.text(
        'We updated our Terms and Privacy Policy. Please review to continue.',
      ),
      findsOneWidget,
    );

    await _tickBothAndSubmit(tester, 'Accept and continue');

    expect(find.byType(HomeScreen), findsOneWidget);
    expect(app.users.profileOf('u1')!.policyVersion, kBasePolicyVersion);
  });

  testWidgets('Consent (b) → Back → signed out → Log in', (tester) async {
    final _App app = _App(onboardingSeen: true);
    app.auth.googleAccount = const AppUser(
      uid: 'g1',
      email: 'maria@example.com',
    );
    await app.pump(tester);
    await _tap(tester, find.text(GoogleButton.label));
    expect(find.text('Your privacy'), findsOneWidget);

    await _tap(tester, find.bySemanticsLabel('Back'));

    expect(find.text('Welcome back'), findsOneWidget);
    expect(app.auth.currentUser, isNull);
  });
}
