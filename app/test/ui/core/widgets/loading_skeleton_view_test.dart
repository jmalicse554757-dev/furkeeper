import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_theme.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/ui/core/widgets/app_background.dart';
import 'package:furkeeper/ui/core/widgets/loading_skeleton_view.dart';

import '../../../helpers/pump_app.dart';

Future<void> _pump(
  WidgetTester tester, {
  SkeletonLayout layout = SkeletonLayout.home,
  bool background = true,
}) => tester.pumpWidget(
  MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(
      body: LoadingSkeletonView(layout: layout, background: background),
    ),
  ),
);

double _pawAlpha(WidgetTester tester, int i) =>
    tester.widget<Icon>(find.byKey(ValueKey('skeletonPaw$i'))).color!.a;

void main() {
  testWidgets('Mochi, 4 paws and the message, on the app background', (
    tester,
  ) async {
    await _pump(tester);

    expect(find.text(LoadingSkeletonView.message(null)), findsOneWidget);
    expect(find.byType(SkeletonBlock), findsWidgets);
    expect(find.byIcon(Icons.pets), findsNWidgets(4));
    expect(find.byType(AppBackground), findsOneWidget);
  });

  testWidgets('TalkBack hears only "Loading your pets"', (tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await _pump(tester);

    expect(find.semantics.byPredicate((n) => n.label.isNotEmpty), findsOne);
    expect(
      find.bySemanticsLabel(LoadingSkeletonView.semanticsLabel),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('shimmer moves and the lit paw steps along', (tester) async {
    await _pump(tester);
    expect(find.byType(ShaderMask), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 100));
    final List<double> before = [
      for (int i = 0; i < 4; i++) _pawAlpha(tester, i),
    ];
    await tester.pump(const Duration(milliseconds: 600));
    final List<double> after = [
      for (int i = 0; i < 4; i++) _pawAlpha(tester, i),
    ];
    expect(after, isNot(before));
  });

  testWidgets('reduce motion: no shimmer, paws still (BR-30)', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await _pump(tester);

    expect(find.byType(ShaderMask), findsNothing);
    final List<double> before = [
      for (int i = 0; i < 4; i++) _pawAlpha(tester, i),
    ];
    await tester.pump(const Duration(seconds: 1));
    final List<double> after = [
      for (int i = 0; i < 4; i++) _pawAlpha(tester, i),
    ];
    expect(after, before);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('list and details layouts build; transparent when asked', (
    tester,
  ) async {
    for (final SkeletonLayout layout in SkeletonLayout.values) {
      await _pump(tester, layout: layout, background: false);
      expect(tester.takeException(), isNull);
      expect(find.byType(AppBackground), findsNothing);
    }
  });

  testWidgets('My pets shows the list skeleton while loading', (tester) async {
    final GoRouter router = await pumpApp(
      tester,
      petRepository: PetRepositoryFake(state: const PetsLoading()),
      settle: false,
    );
    // The skeleton shimmers forever: fixed pumps, not pumpAndSettle.
    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    router.go(AppPaths.pets);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final LoadingSkeletonView view = tester.widget(
      find.byType(LoadingSkeletonView),
    );
    expect(view.layout, SkeletonLayout.list);
  });
}
