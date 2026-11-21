import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/ui/home/home_screen.dart';
import 'package:furkeeper/app/config/policy.dart';
import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/onboarding/onboarding_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/ui/core/session/session_viewmodel.dart';
import 'package:furkeeper/ui/dev/screen_gallery_screen.dart';

import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_backend.dart';

/// Every path the router shows, in order.
List<String> _recordPaths(GoRouter router) {
  final List<String> paths = [router.state.matchedLocation];
  router.routerDelegate.addListener(() {
    final String path = router.routerDelegate.currentConfiguration.uri.path;
    if (paths.last != path) paths.add(path);
  });
  return paths;
}

SessionViewModel _session({
  required AuthRepositoryFake auth,
  required UserRepositoryFake users,
  required OnboardingRepositoryFake onboarding,
}) {
  final SessionViewModel session = SessionViewModel(
    authRepository: auth,
    userRepository: users,
    onboardingRepository: onboarding,
  );
  addTearDown(session.dispose);
  return session;
}

/// "Home while signed out" (2E-1 item 1): a signed-out user must never see
/// Home, whatever path the app takes.
void main() {
  for (final (bool seen, String title) in [
    (false, "Your pet's vet booklet, now in your pocket"),
    (true, 'Welcome back'),
  ]) {
    testWidgets('cold start, signed out, onboardingSeen=$seen → '
        '${seen ? 'Log in' : 'Welcome'}, never Home', (tester) async {
      final UserRepositoryFake users = UserRepositoryFake();
      final AuthRepositoryFake auth = AuthRepositoryFake(users: users);
      final OnboardingRepositoryFake onboarding = OnboardingRepositoryFake(
        seen: seen,
      );
      final GoRouter router = await pumpApp(
        tester,
        session: _session(auth: auth, users: users, onboarding: onboarding),
        authRepository: auth,
        userRepository: users,
        onboardingRepository: onboarding,
        settle: false,
      );
      final List<String> paths = _recordPaths(router);
      await tester.pumpAndSettle();

      expect(find.text(title), findsOneWidget);
      expect(paths, isNot(contains(AppPaths.home)));
      expect(find.byType(HomeScreen), findsNothing);
    });
  }

  testWidgets('on Home: ready → loading → signedOut ends on Log in', (
    tester,
  ) async {
    final FakeSession session = FakeSession();
    await pumpApp(tester, session: session);
    expect(find.byType(HomeScreen), findsOneWidget);

    session.status = SessionStatus.loading;
    await tester.pumpAndSettle();
    session.status = SessionStatus.signedOut;
    await tester.pumpAndSettle();

    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
  });

  testWidgets('cold start with an account deleted in the console → Log in, '
      'never Home (Q2)', (tester) async {
    final TestBackend backend = TestBackend();
    backend.firestore.users['u1'] = {
      'name': 'Ana',
      'email': 'ana@example.com',
      'policyVersion': kBasePolicyVersion,
      'settings': {'tips': false, 'crash': false},
    };
    backend.authService.signInDirectly(
      const AppUser(uid: 'u1', email: 'ana@example.com'),
    );
    backend.authService.failNext['reload'] = 'user-not-found';

    final GoRouter router = await pumpApp(
      tester,
      session: backend.session(),
      authRepository: backend.auth,
      userRepository: backend.users,
      onboardingRepository: backend.onboarding,
      settle: false,
    );
    final List<String> paths = _recordPaths(router);
    await tester.pumpAndSettle();

    expect(find.text('Welcome back'), findsOneWidget);
    expect(paths, isNot(contains(AppPaths.home)));
  });

  testWidgets('debug gallery "Sign out (debug)" → Log in (Q3)', (tester) async {
    final UserRepositoryFake users = UserRepositoryFake(
      profiles: {
        'u1': UserProfile(
          name: 'Ana',
          email: 'ana@example.com',
          policyVersion: currentPolicyVersion,
        ),
      },
    );
    final AuthRepositoryFake auth = AuthRepositoryFake(
      users: users,
      signedIn: const AppUser(uid: 'u1', email: 'ana@example.com'),
    );
    final OnboardingRepositoryFake onboarding = OnboardingRepositoryFake(
      seen: true,
    );
    await pumpApp(
      tester,
      session: _session(auth: auth, users: users, onboarding: onboarding),
      authRepository: auth,
      userRepository: users,
      onboardingRepository: onboarding,
    );
    expect(find.byType(HomeScreen), findsOneWidget);

    await tester.tap(find.byTooltip('Screen gallery'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(debugSignOutLabel));
    await tester.pumpAndSettle();

    expect(auth.currentUser, isNull);
    expect(find.text('Welcome back'), findsOneWidget);
  });

  testWidgets('the debug sign-out tile is first in the gallery', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.byTooltip('Screen gallery'));
    await tester.pumpAndSettle();

    final ListTile first = tester.widget<ListTile>(find.byType(ListTile).first);
    expect((first.title! as Text).data, debugSignOutLabel);
  });
}
