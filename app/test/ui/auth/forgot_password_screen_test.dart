import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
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

/// Scrolls [finder] into view, then taps it (the account pages are taller
/// than the 800×600 test screen).
Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
}

void main() {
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
}
