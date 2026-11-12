import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/repositories/onboarding/onboarding_repository.dart';
import 'package:furkeeper/data/repositories/onboarding/onboarding_repository_fake.dart';
import 'package:furkeeper/ui/onboarding/splash_viewmodel.dart';

import 'onboarding_test_helpers.dart';

SplashViewModel _viewModel(
  OnboardingRepository repository, {
  Duration readTimeout = SplashViewModel.defaultReadTimeout,
}) {
  final viewModel = SplashViewModel(
    onboardingRepository: repository,
    minDisplay: Duration.zero,
    readTimeout: readTimeout,
  );
  addTearDown(viewModel.dispose);
  return viewModel;
}

void main() {
  test('first launch goes to Welcome', () async {
    final viewModel = _viewModel(OnboardingRepositoryFake());

    await viewModel.start.execute();

    expect(viewModel.start.completed, isTrue);
    expect(viewModel.destination, SplashDestination.welcome);
  });

  test('onboarding already seen goes to Home', () async {
    final viewModel = _viewModel(OnboardingRepositoryFake(seen: true));

    await viewModel.start.execute();

    expect(viewModel.destination, SplashDestination.home);
  });

  test('a read error goes to Welcome', () async {
    final viewModel = _viewModel(FailingOnboardingRepository());

    await viewModel.start.execute();

    expect(viewModel.start.completed, isTrue);
    expect(viewModel.destination, SplashDestination.welcome);
  });

  test('a stuck read times out and goes to Welcome', () async {
    final viewModel = _viewModel(
      HangingOnboardingRepository(),
      readTimeout: const Duration(milliseconds: 20),
    );

    await viewModel.start.execute();

    expect(viewModel.start.completed, isTrue);
    expect(viewModel.destination, SplashDestination.welcome);
  });

  test('timing: 2.0 s minimum, 1.2 s read timeout, never above 2.5 s', () {
    expect(SplashViewModel.defaultMinDisplay, const Duration(seconds: 2));
    expect(
      SplashViewModel.defaultReadTimeout,
      const Duration(milliseconds: 1200),
    );
    expect(SplashViewModel.maxTotal, const Duration(milliseconds: 2500));

    // The read and the minimum display run side by side.
    final Duration longest =
        SplashViewModel.defaultMinDisplay > SplashViewModel.defaultReadTimeout
        ? SplashViewModel.defaultMinDisplay
        : SplashViewModel.defaultReadTimeout;
    expect(longest, lessThanOrEqualTo(SplashViewModel.maxTotal));
  });

  // testWidgets gives a fake clock, so the exact timing can be checked.
  testWidgets('a fast read still waits the full 2.0 s', (tester) async {
    final viewModel = SplashViewModel(
      onboardingRepository: OnboardingRepositoryFake(seen: true),
    );
    addTearDown(viewModel.dispose);

    unawaited(viewModel.start.execute());
    await tester.pump(const Duration(milliseconds: 1999));
    expect(viewModel.start.completed, isFalse);

    await tester.pump(const Duration(milliseconds: 1));
    expect(viewModel.start.completed, isTrue);
    expect(viewModel.destination, SplashDestination.home);
  });

  testWidgets('a stuck read ends at 2.0 s, not later', (tester) async {
    final viewModel = SplashViewModel(
      onboardingRepository: HangingOnboardingRepository(),
    );
    addTearDown(viewModel.dispose);

    unawaited(viewModel.start.execute());
    await tester.pump(const Duration(milliseconds: 1999));
    expect(viewModel.start.completed, isFalse);

    await tester.pump(const Duration(milliseconds: 1));
    expect(viewModel.start.completed, isTrue);
    expect(viewModel.destination, SplashDestination.welcome);
  });
}
