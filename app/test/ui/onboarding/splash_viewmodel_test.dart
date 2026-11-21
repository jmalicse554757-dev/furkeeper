import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/ui/core/session/session_viewmodel.dart';
import 'package:furkeeper/ui/onboarding/splash_viewmodel.dart';

import '../../helpers/fake_session.dart';
import '../../helpers/onboarding_test_helpers.dart';

SplashViewModel _viewModel(FakeSession session, {Duration? minDisplay}) {
  final SplashViewModel viewModel = SplashViewModel(
    session: session,
    minDisplay: minDisplay ?? Duration.zero,
  );
  addTearDown(viewModel.dispose);
  return viewModel;
}

void main() {
  group('destinations', () {
    final Map<String, (FakeSession, SplashDestination)> cases = {
      'ready → Home': (FakeSession(), SplashDestination.home),
      'needsConsent → Consent': (
        FakeSession(status: SessionStatus.needsConsent),
        SplashDestination.consent,
      ),
      'signed out, Welcome seen → Log in': (
        FakeSession(status: SessionStatus.signedOut),
        SplashDestination.logIn,
      ),
      'signed out, first launch → Welcome': (
        FakeSession(status: SessionStatus.signedOut, onboardingSeen: false),
        SplashDestination.welcome,
      ),
    };

    cases.forEach((name, testCase) {
      test(name, () async {
        final SplashViewModel viewModel = _viewModel(testCase.$1);

        await viewModel.start.execute();

        expect(viewModel.start.completed, isTrue);
        expect(viewModel.destination, testCase.$2);
      });
    });
  });

  test('the minimum display is 2 s', () {
    expect(SplashViewModel.defaultMinDisplay, const Duration(seconds: 2));
  });

  // testWidgets gives a fake clock, so the exact timing can be checked.
  testWidgets('a known session still waits the full 2.0 s', (tester) async {
    final SplashViewModel viewModel = _viewModel(
      FakeSession(),
      minDisplay: SplashViewModel.defaultMinDisplay,
    );

    unawaited(viewModel.start.execute());
    await tester.pump(const Duration(milliseconds: 1999));
    expect(viewModel.start.completed, isFalse);

    await tester.pump(const Duration(milliseconds: 1));
    expect(viewModel.start.completed, isTrue);
    expect(viewModel.destination, SplashDestination.home);
  });

  testWidgets('waits for the session after the 2 s', (tester) async {
    final FakeSession session = FakeSession(status: SessionStatus.loading);
    final SplashViewModel viewModel = _viewModel(
      session,
      minDisplay: SplashViewModel.defaultMinDisplay,
    );

    unawaited(viewModel.start.execute());
    await tester.pump(const Duration(seconds: 10));
    expect(viewModel.start.completed, isFalse);

    session.status = SessionStatus.needsConsent;
    await tester.pump();

    expect(viewModel.start.completed, isTrue);
    expect(viewModel.destination, SplashDestination.consent);
  });

  testWidgets('closing the Splash while waiting stops listening', (
    tester,
  ) async {
    final FakeSession session = FakeSession(status: SessionStatus.loading);
    final SplashViewModel viewModel = SplashViewModel(
      session: session,
      minDisplay: Duration.zero,
    );
    unawaited(viewModel.start.execute());
    await tester.pump();

    viewModel.dispose();
    session.status = SessionStatus.ready;
    // Move the fake clock so the 0 ms minimum-display timer runs too.
    await tester.pump(const Duration(milliseconds: 1));

    expect(tester.takeException(), isNull);
    expect(session.isListenedTo, isFalse);
  });

  testWidgets('a stuck onboarding read is treated as "not seen" after 1.2 s', (
    tester,
  ) async {
    final UserRepositoryFake users = UserRepositoryFake();
    final SessionViewModel session = SessionViewModel(
      authRepository: AuthRepositoryFake(users: users),
      userRepository: users,
      onboardingRepository: HangingOnboardingRepository(),
    );
    addTearDown(session.dispose);

    await tester.pump(const Duration(milliseconds: 1199));
    expect(session.status, SessionStatus.loading);

    await tester.pump(const Duration(milliseconds: 1));
    expect(session.status, SessionStatus.signedOut);
    expect(session.onboardingSeen, isFalse);
  });

  testWidgets('a failing onboarding read is treated as "not seen"', (
    tester,
  ) async {
    final UserRepositoryFake users = UserRepositoryFake();
    final SessionViewModel session = SessionViewModel(
      authRepository: AuthRepositoryFake(users: users),
      userRepository: users,
      onboardingRepository: FailingOnboardingRepository(),
    );
    addTearDown(session.dispose);
    await tester.pump();

    expect(session.status, SessionStatus.signedOut);
    expect(session.onboardingSeen, isFalse);
  });
}
