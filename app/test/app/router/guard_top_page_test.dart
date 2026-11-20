import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/ui/home/home_screen.dart';
import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/onboarding/onboarding_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/auth/sign_up_draft.dart';
import 'package:furkeeper/ui/auth/verify_email_sheet.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/ui/core/session/session_viewmodel.dart';

import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

/// go_router keeps the BASE page's location for pushed pages, so the guards
/// must look at the top page (2E finding: a pushed /consent was judged as
/// /log-in, and a ready user was sent Home before Add pet).
void main() {
  group('pushed pages are judged as the top page', () {
    for (final String base in [AppPaths.logIn, AppPaths.welcome]) {
      testWidgets('$base → push sign-up → push consent; ready while '
          'finishing → stays on Consent → Add pet', (tester) async {
        final FakeSession session = FakeSession(
          status: SessionStatus.signedOut,
        );
        final SignUpDraft draft = SignUpDraft()
          ..set(name: 'Ana', email: 'ana@example.com', password: 'secret123');
        final GoRouter router = await pumpApp(
          tester,
          session: session,
          signUpDraft: draft,
        );
        router.go(base);
        await tester.pumpAndSettle();
        router.pushNamed(AppRouteNames.signUp);
        await tester.pumpAndSettle();
        router.pushNamed(AppRouteNames.consent);
        await tester.pumpAndSettle();
        expect(find.text('Your privacy'), findsOneWidget);

        draft.finishing = true; // Create account is running
        session.status = SessionStatus.ready; // profile arrived first
        await tester.pumpAndSettle();

        expect(find.text('Your privacy'), findsOneWidget);
        expect(find.byType(HomeScreen), findsNothing);

        router.goNamed(AppRouteNames.addPet);
        draft.clear();
        await tester.pumpAndSettle();
        expect(find.text('Add a pet'), findsOneWidget); // no extra: normal mode
      });
    }

    // go_router checks a push when it happens; the base-location problem is
    // in LATER refreshes. So: push Consent with a draft, then lose the draft.
    // Base /log-in, target /welcome: go_router ignores a redirect to the
    // base page's own path, so the target must differ from the base.
    testWidgets('signed out + pushed /consent, draft cleared later → '
        'redirected', (tester) async {
      final SignUpDraft draft = SignUpDraft()
        ..set(name: 'Ana', email: 'ana@example.com', password: 'secret123');
      final GoRouter router = await pumpApp(
        tester,
        session: FakeSession(
          status: SessionStatus.signedOut,
          onboardingSeen: false,
        ),
        signUpDraft: draft,
      );
      router.go(AppPaths.logIn);
      await tester.pumpAndSettle();
      router.pushNamed(AppRouteNames.consent);
      await tester.pumpAndSettle();
      expect(find.text('Your privacy'), findsOneWidget);

      draft.clear();
      await tester.pumpAndSettle();

      expect(find.text('Your privacy'), findsNothing);
      expect(
        find.text("Your pet's vet booklet, now in your pocket"),
        findsOneWidget,
      );
    });

    testWidgets('ready + pushed /sign-up over /log-in → Home', (tester) async {
      final FakeSession session = FakeSession(status: SessionStatus.signedOut);
      final GoRouter router = await pumpApp(tester, session: session);
      router.go(AppPaths.logIn);
      await tester.pumpAndSettle();
      router.pushNamed(AppRouteNames.signUp);
      await tester.pumpAndSettle();

      session.status = SessionStatus.ready;
      await tester.pumpAndSettle();

      expect(find.byType(HomeScreen), findsOneWidget);
    });
  });

  group('real order: profile saved before Create account returns', () {
    Finder field(String label) => find.descendant(
      of: find
          .ancestor(of: find.text(label), matching: find.byType(Column))
          .first,
      matching: find.byType(TextField),
    );

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pump();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    for (final bool seen in [true, false]) {
      final String base = seen ? '/log-in' : '/welcome';
      testWidgets('from $base: ends on Add pet with the verify snackbar', (
        tester,
      ) async {
        final UserRepositoryFake users = UserRepositoryFake();
        final AuthRepositoryFake auth = AuthRepositoryFake(users: users)
          ..gateAfterProfile = Completer<void>();
        final OnboardingRepositoryFake onboarding = OnboardingRepositoryFake(
          seen: seen,
        );
        final SessionViewModel session = SessionViewModel(
          authRepository: auth,
          userRepository: users,
          onboardingRepository: onboarding,
        );
        addTearDown(session.dispose);
        final SignUpDraft draft = SignUpDraft();
        await pumpApp(
          tester,
          session: session,
          signUpDraft: draft,
          authRepository: auth,
          userRepository: users,
          onboardingRepository: onboarding,
        );

        // Log in → Create account, or Welcome → Skip: both PUSH Sign up.
        await tap(tester, find.text(seen ? 'Create account' : 'Skip'));
        await tester.enterText(field('Full name'), 'Ana Cruz');
        await tester.enterText(field('Email'), 'ana@example.com');
        await tester.enterText(field('Password'), 'secret123');
        await tap(tester, find.text('Continue'));
        await tap(tester, find.byType(Checkbox).first);
        await tap(tester, find.byType(Checkbox).last);

        // Busy spinner runs while held, so pump frames instead of settling.
        final Finder create = find.text('Create account');
        await tester.ensureVisible(create);
        await tester.pump();
        await tester.tap(create);
        for (int i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        // Profile saved, session ready, verification email still "sending".
        expect(session.status, SessionStatus.ready);
        expect(find.text('Your privacy'), findsOneWidget);
        expect(find.byType(HomeScreen), findsNothing);

        auth.gateAfterProfile!.complete();
        await tester.pumpAndSettle();

        expect(find.text('Add your first pet'), findsOneWidget);
        expect(find.text(VerifyEmailSheet.title), findsOneWidget);
        expect(draft.hasDraft, isFalse);
        expect(draft.finishing, isFalse);
      });
    }
  });
}
