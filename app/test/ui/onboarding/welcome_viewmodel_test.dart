import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/repositories/onboarding/onboarding_repository_fake.dart';
import 'package:furkeeper/ui/onboarding/welcome_viewmodel.dart';

import '../../helpers/onboarding_test_helpers.dart';

void main() {
  test('finish sets the onboarding flag', () async {
    final repository = OnboardingRepositoryFake();
    final viewModel = WelcomeViewModel(onboardingRepository: repository);
    addTearDown(viewModel.dispose);

    await viewModel.finish.execute();

    expect(viewModel.finish.completed, isTrue);
    expect(repository.seen, isTrue);
  });

  test('finish still ends when saving fails', () async {
    final viewModel = WelcomeViewModel(
      onboardingRepository: FailingOnboardingRepository(),
    );
    addTearDown(viewModel.dispose);

    await viewModel.finish.execute();

    expect(viewModel.finish.running, isFalse);
    expect(viewModel.finish.error, isTrue);
  });

  test('tracks the slide and knows the last one', () {
    final viewModel = WelcomeViewModel(
      onboardingRepository: OnboardingRepositoryFake(),
    );
    addTearDown(viewModel.dispose);
    int notifications = 0;
    viewModel.addListener(() => notifications++);

    expect(viewModel.slide, 0);
    expect(viewModel.isLastSlide, isFalse);

    viewModel.onSlideChanged(2);
    viewModel.onSlideChanged(2);

    expect(viewModel.isLastSlide, isTrue);
    expect(notifications, 1);
  });
}
