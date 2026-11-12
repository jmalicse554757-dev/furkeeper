import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/router/route_guards.dart';
import 'package:furkeeper/app/theme/app_theme.dart';
import 'package:furkeeper/ui/dev/screen_gallery_screen.dart';

import '../../helpers/pump_app.dart';

class _FakeGuards implements RouteGuards {
  const _FakeGuards({required this.isSignedIn, required this.hasConsented});

  @override
  final bool isSignedIn;

  @override
  final bool hasConsented;
}

/// Screens that are built (no longer placeholders) and a text each shows.
const Map<int, String> _builtScreenText = {
  1: "Your pet's health, always on time.",
  2: "Your pet's vet booklet, now in your pocket",
};

Future<GoRouter> _pumpApp(
  WidgetTester tester, {
  RouteGuards guards = const StubRouteGuards(),
  bool includeDevRoutes = true,
}) {
  return pumpApp(tester, guards: guards, includeDevRoutes: includeDevRoutes);
}

Future<void> _tapTab(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label)),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('every route builds', () {
    final Iterable<GalleryEntry> routes = [
      ...galleryScreens,
      ...galleryExtras,
    ].where((entry) => entry.routeName != null);

    for (final GalleryEntry entry in routes) {
      testWidgets(entry.name, (tester) async {
        final GoRouter router = await _pumpApp(tester);

        router.go(
          router.namedLocation(entry.routeName!, pathParameters: entry.params),
        );
        await tester.pump();

        // Checked on the first frame: the Splash moves on by itself.
        final String? builtText = _builtScreenText[entry.number];
        if (builtText != null) {
          expect(find.text(builtText), findsWidgets);
        }

        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        if (builtText == null) {
          expect(find.text(entry.name), findsWidgets);
          if (entry.number != null) {
            expect(find.text('Screen ${entry.number}'), findsOneWidget);
          }
        }
      });
    }
  });

  group('every state widget builds', () {
    final Iterable<GalleryEntry> states = galleryScreens.where(
      (entry) => entry.stateView != null,
    );

    for (final GalleryEntry entry in states) {
      testWidgets(entry.name, (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(body: entry.stateView),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.text('Screen ${entry.number}'), findsOneWidget);
      });
    }
  });

  testWidgets('the tabs switch', (tester) async {
    await _pumpApp(tester);
    expect(find.text('Screen 6'), findsOneWidget);

    await _tapTab(tester, 'Pets');
    expect(find.text('Bantay'), findsOneWidget);
    expect(find.text('Muning'), findsOneWidget);
    expect(find.text('Screen 6'), findsNothing);

    await _tapTab(tester, 'Vets');
    expect(find.text('Screen 9'), findsOneWidget);

    await _tapTab(tester, 'Profile');
    expect(find.text('Screen 11'), findsOneWidget);

    await _tapTab(tester, 'Home');
    expect(find.text('Screen 6'), findsOneWidget);
  });

  testWidgets('a tab keeps its place after switching away', (tester) async {
    final GoRouter router = await _pumpApp(tester);

    router.go('${AppPaths.pets}/demo');
    await tester.pumpAndSettle();
    expect(find.text('Screen 7'), findsOneWidget);

    await _tapTab(tester, 'Home');
    await _tapTab(tester, 'Pets');
    expect(find.text('Screen 7'), findsOneWidget);
  });

  test('the gallery lists screens 1 to 32 in order', () {
    expect(
      galleryScreens.map((entry) => entry.number),
      List<int>.generate(32, (index) => index + 1),
    );
  });

  testWidgets('the gallery opens from Home', (tester) async {
    await _pumpApp(tester);

    await tester.tap(find.byTooltip('Screen gallery'));
    await tester.pumpAndSettle();

    expect(find.text('Screen gallery'), findsOneWidget);
  });

  testWidgets('the gallery route is missing without dev routes', (
    tester,
  ) async {
    final GoRouter router = await _pumpApp(tester, includeDevRoutes: false);

    router.go(AppPaths.gallery);
    await tester.pumpAndSettle();

    expect(find.text('Screen gallery'), findsNothing);
  });

  testWidgets('a signed-out user goes to Welcome', (tester) async {
    await _pumpApp(
      tester,
      guards: const _FakeGuards(isSignedIn: false, hasConsented: false),
    );

    expect(find.text(_builtScreenText[2]!), findsOneWidget);
  });

  testWidgets('a user without consent goes to Privacy consent', (tester) async {
    await _pumpApp(
      tester,
      guards: const _FakeGuards(isSignedIn: true, hasConsented: false),
    );

    expect(find.text('Screen 4'), findsOneWidget);
  });
}
