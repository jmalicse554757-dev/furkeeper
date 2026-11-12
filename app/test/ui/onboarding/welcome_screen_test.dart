import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/data/repositories/onboarding/onboarding_repository_fake.dart';

import '../../helpers/pump_app.dart';

const String _slide1 = "Your pet's vet booklet, now in your pocket";
const String _slide2 = "We'll nudge you before every due date";
const String _slide3 = 'Find a vet fast, even at 2 AM';

/// First launch: the app settles on Welcome.
Future<(GoRouter, OnboardingRepositoryFake)> _pumpWelcome(
  WidgetTester tester,
) async {
  final repository = OnboardingRepositoryFake();
  final GoRouter router = await pumpApp(
    tester,
    onboardingRepository: repository,
  );
  return (router, repository);
}

Future<void> _tapText(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Next walks through the 3 slides', (tester) async {
    await _pumpWelcome(tester);

    expect(find.text(_slide1), findsOneWidget);
    expect(find.text("Hi, I'm Mochi"), findsOneWidget);

    await _tapText(tester, 'Next');
    expect(find.text(_slide2), findsOneWidget);

    await _tapText(tester, 'Next');
    expect(find.text(_slide3), findsOneWidget);
    expect(find.text('Next'), findsNothing);
    expect(find.text('Create my account'), findsOneWidget);
  });

  testWidgets('swiping also changes the slide', (tester) async {
    await _pumpWelcome(tester);

    await tester.fling(find.text(_slide1), const Offset(-400, 0), 1000);
    await tester.pumpAndSettle();

    expect(find.text(_slide2), findsOneWidget);
  });

  testWidgets('Skip saves the flag and opens Sign up', (tester) async {
    final (_, repository) = await _pumpWelcome(tester);

    await _tapText(tester, 'Skip');

    expect(repository.seen, isTrue);
    expect(find.text('Screen 3'), findsOneWidget);
  });

  testWidgets('Create my account saves the flag and opens Sign up', (
    tester,
  ) async {
    final (_, repository) = await _pumpWelcome(tester);

    await _tapText(tester, 'Next');
    await _tapText(tester, 'Next');
    await _tapText(tester, 'Create my account');

    expect(repository.seen, isTrue);
    expect(find.text('Screen 3'), findsOneWidget);
  });

  testWidgets('Log in saves the flag and opens Log in', (tester) async {
    final (_, repository) = await _pumpWelcome(tester);

    await _tapText(tester, 'Log in');

    expect(repository.seen, isTrue);
    expect(find.text('Screen 13'), findsOneWidget);
  });

  testWidgets('Back from Sign up returns to Welcome', (tester) async {
    final (router, _) = await _pumpWelcome(tester);

    await _tapText(tester, 'Skip');
    router.pop();
    await tester.pumpAndSettle();

    expect(find.text(_slide1), findsOneWidget);
  });

  testWidgets('the dots read "Slide N of 3"', (tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await _pumpWelcome(tester);

    expect(find.bySemanticsLabel('Slide 1 of 3'), findsOneWidget);

    await _tapText(tester, 'Next');

    expect(find.bySemanticsLabel('Slide 2 of 3'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('buttons and links are at least 44 px tall', (tester) async {
    await _pumpWelcome(tester);

    for (final Finder finder in [
      find.widgetWithText(TextButton, 'Skip'),
      find.widgetWithText(TextButton, 'Log in'),
      find.widgetWithText(FilledButton, 'Next'),
    ]) {
      expect(
        tester.getSize(finder).height,
        greaterThanOrEqualTo(AppSpacing.minTouchTarget),
      );
    }
  });

  group('BR-30 reduce motion', () {
    testWidgets('with animations on, Next slides over several frames', (
      tester,
    ) async {
      await _pumpWelcome(tester);

      await tester.tap(find.text('Next'));
      await tester.pump();

      // Mid-animation: slide 1 is still on screen.
      expect(find.text(_slide1), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text(_slide2), findsOneWidget);
    });

    testWidgets('with reduce motion on, Next jumps in one frame', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await _pumpWelcome(tester);

      await tester.tap(find.text('Next'));
      await tester.pump();

      expect(find.text(_slide1), findsNothing);
      expect(find.text(_slide2), findsOneWidget);
    });
  });
}
