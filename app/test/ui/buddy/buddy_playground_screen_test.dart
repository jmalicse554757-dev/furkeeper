import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/ui/buddy/buddy_playground_screen.dart';
import 'package:furkeeper/ui/buddy/buddy_playground_viewmodel.dart';

import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

void main() {
  void phone(WidgetTester tester) {
    tester.view
      ..physicalSize = const Size(1170, 2532)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  Future<void> scrollTo(WidgetTester tester, Finder target) =>
      tester.scrollUntilVisible(
        target,
        180,
        scrollable: find
            .descendant(
              of: find.byType(BuddyPlaygroundScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );

  Future<(GoRouter, BuddyPlaygroundViewModel)> open(
    WidgetTester tester, {
    PetRepositoryFake? pets,
    FakeSession? session,
  }) async {
    phone(tester);
    final GoRouter router = await pumpApp(
      tester,
      petRepository: pets,
      session: session,
    );
    router.pushNamed(AppRouteNames.buddyPlayground);
    await tester.pumpAndSettle();
    final BuddyPlaygroundViewModel vm = Provider.of<BuddyPlaygroundViewModel>(
      tester.element(find.byType(BuddyPlaygroundScreen)),
      listen: false,
    );
    return (router, vm);
  }

  testWidgets('actions call the ViewModel and demo notice uses its copy', (
    tester,
  ) async {
    final (_, BuddyPlaygroundViewModel vm) = await open(tester);
    await scrollTo(tester, find.byKey(const Key('buddySpeechBubble')));
    expect(find.text(vm.bubbleText), findsOneWidget);

    await scrollTo(tester, find.byKey(const Key('buddyAction-2')));
    await tester.tap(find.byKey(const Key('buddyAction-2')));
    await tester.pumpAndSettle();
    expect(vm.action, BuddyAction.remind);
    await scrollTo(tester, find.text(vm.ctaLabel!));
    expect(find.text(vm.ctaLabel!), findsOneWidget);

    await tester.tap(find.text(vm.ctaLabel!));
    await tester.pumpAndSettle();
    expect(vm.showDemoNotice, isTrue);
    expect(find.text(BuddyPlaygroundViewModel.demoNotice), findsOneWidget);
  });

  testWidgets('help tour displays ViewModel copy and runs CTA callbacks', (
    tester,
  ) async {
    final (_, BuddyPlaygroundViewModel vm) = await open(tester);
    await scrollTo(tester, find.byKey(const Key('buddyAction-7')));
    await tester.tap(find.byKey(const Key('buddyAction-7')));
    await tester.pumpAndSettle();
    await scrollTo(tester, find.text(BuddyPlaygroundViewModel.tour[0]));
    expect(find.text(BuddyPlaygroundViewModel.tour[0]), findsOneWidget);

    await tester.tap(find.text(vm.ctaLabel!));
    await tester.pumpAndSettle();
    await scrollTo(tester, find.text(BuddyPlaygroundViewModel.tour[1]));
    expect(find.text(BuddyPlaygroundViewModel.tour[1]), findsOneWidget);
    expect(
      BuddyPlaygroundViewModel.tour[1],
      'Tap ? for quick answers, like your next anti-rabies date. (2/4)',
    );

    await tester.tap(find.text(vm.ctaLaterLabel!));
    await tester.pumpAndSettle();
    expect(vm.action, BuddyAction.walk);
  });

  testWidgets('quick answers sheet opens routeName links from the ViewModel', (
    tester,
  ) async {
    final (GoRouter router, BuddyPlaygroundViewModel _) = await open(tester);
    await scrollTo(
      tester,
      find.byKey(const Key('buddyShortcut-quick-answers')),
    );
    await tester.tap(find.byKey(const Key('buddyShortcut-quick-answers')));
    await tester.pumpAndSettle();

    expect(find.text(BuddyPlaygroundScreen.quickAnswersLabel), findsOneWidget);
    expect(find.text('Pet care guide'), findsOneWidget);
    expect(find.text('Vet map'), findsOneWidget);
    await tester.tap(find.text('Pet care guide'));
    await tester.pumpAndSettle();
    expect(
      router.routerDelegate.currentConfiguration.last.matchedLocation,
      AppPaths.guide,
    );
  });

  testWidgets('data error shows ViewModel copy and exposes retry', (
    tester,
  ) async {
    final PetRepositoryFake pets = PetRepositoryFake();
    final (GoRouter _, BuddyPlaygroundViewModel vm) = await open(
      tester,
      pets: pets,
    );
    pets.setState(const PetsFailed(PetException(PetError.unknown)));
    await tester.pumpAndSettle();
    await scrollTo(tester, find.byKey(const Key('buddyDataError')));

    expect(find.text(BuddyPlaygroundViewModel.errorText), findsOneWidget);
    final Finder retry = find.byKey(const Key('buddyDataRetry'));
    expect(retry, findsOneWidget);
    expect(tester.widget<IconButton>(retry).onPressed, isNotNull);
    expect(vm.error, isNotNull);
  });

  testWidgets('copies the system reduce-motion setting into the ViewModel', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    final (_, BuddyPlaygroundViewModel vm) = await open(tester);
    await tester.pump();
    expect(vm.reduceMotion, isTrue);
  });

  testWidgets('bottom bar routes to add record and report problem', (
    tester,
  ) async {
    final (GoRouter router, BuddyPlaygroundViewModel _) = await open(tester);
    await scrollTo(tester, find.byKey(const Key('buddyShortcut-add-record')));
    await tester.tap(find.byKey(const Key('buddyShortcut-add-record')));
    await tester.pumpAndSettle();
    expect(
      router.routerDelegate.currentConfiguration.last.matchedLocation,
      AppPaths.addRecord,
    );

    router.pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('buddyShortcut-report-a-problem')));
    await tester.pumpAndSettle();
    expect(
      router.routerDelegate.currentConfiguration.last.matchedLocation,
      AppPaths.reportProblem,
    );
  });
}
