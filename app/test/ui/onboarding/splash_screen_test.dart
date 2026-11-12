import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/repositories/onboarding/onboarding_repository_fake.dart';

import '../../helpers/pump_app.dart';
import 'onboarding_test_helpers.dart';

void main() {
  testWidgets('shows the logo, name, tagline and Mochi', (tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await pumpApp(
      tester,
      onboardingRepository: HangingOnboardingRepository(),
      settle: false,
    );

    expect(find.bySemanticsLabel('FurKeeper logo'), findsOneWidget);
    expect(find.text('FurKeeper', findRichText: true), findsOneWidget);
    expect(find.text("Your pet's health, always on time."), findsOneWidget);
    expect(find.text('Mochi is ready to help.'), findsOneWidget);

    // Let the read time out so no timer is left running.
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    semantics.dispose();
  });

  group('fade-in', () {
    double opacity(WidgetTester tester) => tester
        .widget<Opacity>(
          find
              .descendant(
                of: find.byKey(const ValueKey('splashFade')),
                matching: find.byType(Opacity),
              )
              .first,
        )
        .opacity;

    testWidgets('fades in over 400 ms', (tester) async {
      await pumpApp(
        tester,
        onboardingRepository: HangingOnboardingRepository(),
        settle: false,
      );

      expect(opacity(tester), 0);
      await tester.pump(const Duration(milliseconds: 200));
      expect(opacity(tester), allOf(greaterThan(0), lessThan(1)));
      await tester.pump(const Duration(milliseconds: 200));
      expect(opacity(tester), 1);

      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    });

    testWidgets('BR-30: no fade with reduce motion', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await pumpApp(
        tester,
        onboardingRepository: HangingOnboardingRepository(),
        settle: false,
      );

      expect(opacity(tester), 1);

      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    });
  });

  testWidgets('first launch goes to Welcome', (tester) async {
    await pumpApp(tester, onboardingRepository: OnboardingRepositoryFake());

    expect(
      find.text("Your pet's vet booklet, now in your pocket"),
      findsOneWidget,
    );
  });

  testWidgets('onboarding already seen goes to Home', (tester) async {
    await pumpApp(
      tester,
      onboardingRepository: OnboardingRepositoryFake(seen: true),
    );

    expect(find.text('Screen 6'), findsOneWidget);
  });

  testWidgets('a stuck read still leaves the Splash for Welcome', (
    tester,
  ) async {
    await pumpApp(
      tester,
      onboardingRepository: HangingOnboardingRepository(),
      settle: false,
    );

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    expect(
      find.text("Your pet's vet booklet, now in your pocket"),
      findsOneWidget,
    );
  });

  testWidgets('leaving the Splash early does not navigate later', (
    tester,
  ) async {
    final GoRouter router = await pumpApp(
      tester,
      onboardingRepository: HangingOnboardingRepository(),
      settle: false,
    );

    router.go(AppPaths.profile);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Screen 11'), findsOneWidget);
  });
}
