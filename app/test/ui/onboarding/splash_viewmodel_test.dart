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

  test('the Splash never waits longer than the read timeout', () {
    expect(
      SplashViewModel.defaultReadTimeout,
      lessThanOrEqualTo(const Duration(milliseconds: 1500)),
    );
    expect(
      SplashViewModel.defaultMinDisplay,
      lessThanOrEqualTo(SplashViewModel.defaultReadTimeout),
    );
  });
}
