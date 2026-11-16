import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/data/repositories/onboarding/onboarding_repository_fake.dart';

import 'package:furkeeper/ui/core/session/session_state.dart';

import '../../helpers/fake_session.dart';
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
    session: FakeSession(
      status: SessionStatus.signedOut,
      onboardingSeen: false,
    ),
    onboardingRepository: repository,
  );
  return (router, repository);
}

final Finder _activeDot = find.byKey(const ValueKey('welcomeActiveDot'));

Finder _dot(int index) => find.byKey(ValueKey('welcomeDot$index'));

double _activeDotX(WidgetTester tester) => tester.getTopLeft(_activeDot).dx;

double _dotX(WidgetTester tester, int index) =>
    tester.getTopLeft(_dot(index)).dx;

/// Drags the slides left by [distance] without letting go, and checks the
/// page really moved (so a "dot didn't move" check can't pass by accident).
Future<void> _dragBy(
  WidgetTester tester,
  TestGesture gesture,
  double distance,
) async {
  final double before = tester.getTopLeft(find.text(_slide1)).dx;
  // A small first move gets the drag past the touch slop.
  await gesture.moveBy(const Offset(-20, 0));
  await tester.pump();
  await gesture.moveBy(Offset(-distance + 20, 0));
  await tester.pump();
  expect(tester.getTopLeft(find.text(_slide1)).dx, lessThan(before - 20));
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
    expect(find.text('Create your account'), findsOneWidget);
  });

  testWidgets('Create my account saves the flag and opens Sign up', (
    tester,
  ) async {
    final (_, repository) = await _pumpWelcome(tester);

    await _tapText(tester, 'Next');
    await _tapText(tester, 'Next');
    await _tapText(tester, 'Create my account');

    expect(repository.seen, isTrue);
    expect(find.text('Create your account'), findsOneWidget);
  });

  testWidgets('Log in saves the flag and opens Log in', (tester) async {
    final (_, repository) = await _pumpWelcome(tester);

    await _tapText(tester, 'Log in');

    expect(repository.seen, isTrue);
    expect(find.text('Welcome back'), findsOneWidget);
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

  group('page dots', () {
    testWidgets('the active dot sits on dots 1, 2 and 3 in turn', (
      tester,
    ) async {
      await _pumpWelcome(tester);

      expect(_activeDotX(tester), _dotX(tester, 0));
      await _tapText(tester, 'Next');
      expect(_activeDotX(tester), _dotX(tester, 1));
      await _tapText(tester, 'Next');
      expect(_activeDotX(tester), _dotX(tester, 2));
    });

    testWidgets('dots are 8 px circles, 8 px apart', (tester) async {
      await _pumpWelcome(tester);

      expect(tester.getSize(_activeDot), const Size(8, 8));
      expect(tester.getSize(_dot(0)), const Size(8, 8));
      expect(_dotX(tester, 1) - _dotX(tester, 0), 16);
      expect(_dotX(tester, 2) - _dotX(tester, 1), 16);
    });

    testWidgets('swiping to slide 3 moves the active dot to dot 3', (
      tester,
    ) async {
      await _pumpWelcome(tester);

      await tester.fling(find.text(_slide1), const Offset(-400, 0), 1000);
      await tester.pumpAndSettle();
      await tester.fling(find.text(_slide2), const Offset(-400, 0), 1000);
      await tester.pumpAndSettle();

      expect(find.text(_slide3), findsOneWidget);
      expect(_activeDotX(tester), _dotX(tester, 2));
    });

    testWidgets('mid-swipe, the active dot is between dots and stays round', (
      tester,
    ) async {
      await _pumpWelcome(tester);
      final double pageWidth = tester.getSize(find.byType(PageView)).width;

      final TestGesture gesture = await tester.startGesture(
        tester.getCenter(find.byType(PageView)),
      );
      await _dragBy(tester, gesture, pageWidth / 2);

      expect(_activeDotX(tester), greaterThan(_dotX(tester, 0)));
      expect(_activeDotX(tester), lessThan(_dotX(tester, 1)));
      expect(tester.getSize(_activeDot), const Size(8, 8));

      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('TalkBack can change slides from the dots', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await _pumpWelcome(tester);

      final SemanticsNode first = tester.getSemantics(
        find.bySemanticsLabel('Slide 1 of 3'),
      );
      expect(
        first.getSemanticsData().hasAction(SemanticsAction.increase),
        isTrue,
      );
      expect(
        first.getSemanticsData().hasAction(SemanticsAction.decrease),
        isFalse,
      );

      first.owner!.performAction(first.id, SemanticsAction.increase);
      await tester.pumpAndSettle();
      expect(find.text(_slide2), findsOneWidget);

      final SemanticsNode second = tester.getSemantics(
        find.bySemanticsLabel('Slide 2 of 3'),
      );
      second.owner!.performAction(second.id, SemanticsAction.decrease);
      await tester.pumpAndSettle();
      expect(find.text(_slide1), findsOneWidget);
      semantics.dispose();
    });
  });

  testWidgets('slides run full width with the gutter inside each slide', (
    tester,
  ) async {
    await _pumpWelcome(tester);
    final double screenWidth = tester.getSize(find.byType(Scaffold)).width;

    expect(tester.getSize(find.byType(PageView)).width, screenWidth);
    expect(tester.getTopLeft(find.text(_slide1)).dx, AppSpacing.gutter);
    expect(
      tester.getTopLeft(find.widgetWithText(FilledButton, 'Next')).dx,
      AppSpacing.gutter,
    );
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
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await _pumpWelcome(tester);

      await tester.tap(find.text('Next'));
      await tester.pump();

      expect(find.text(_slide1), findsNothing);
      expect(find.text(_slide2), findsOneWidget);
    });

    testWidgets('with reduce motion on, the active dot jumps in one frame', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await _pumpWelcome(tester);

      await tester.tap(find.text('Next'));
      await tester.pump();

      expect(_activeDotX(tester), _dotX(tester, 1));
    });

    testWidgets('with reduce motion on, a short drag does not slide the dot', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await _pumpWelcome(tester);
      final double pageWidth = tester.getSize(find.byType(PageView)).width;

      final TestGesture gesture = await tester.startGesture(
        tester.getCenter(find.byType(PageView)),
      );
      await _dragBy(tester, gesture, pageWidth * 0.3);

      expect(_activeDotX(tester), _dotX(tester, 0));

      await gesture.up();
      await tester.pumpAndSettle();
    });
  });
}
