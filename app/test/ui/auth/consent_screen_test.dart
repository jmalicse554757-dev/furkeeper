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
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/ui/legal/legal_screen.dart';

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
}
