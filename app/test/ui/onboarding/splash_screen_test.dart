import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/ui/onboarding/widgets/buddy_parade.dart';
import 'package:furkeeper/ui/home/home_screen.dart';
import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';

import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/signed_in_account.dart';

const String _welcomeSlide1 = "Your pet's vet booklet, now in your pocket";

/// A session that stays loading, so the Splash stays up.
FakeSession _loading() => FakeSession(status: SessionStatus.loading);

/// Lets the Splash finish so no timer or listener is left running.
Future<void> _finish(WidgetTester tester, FakeSession session) async {
  session.status = SessionStatus.signedOut;
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows the logo, name, tagline and the parade caption', (
    tester,
  ) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    final FakeSession session = _loading();
    await pumpApp(tester, session: session, settle: false);

    expect(find.bySemanticsLabel('FurKeeper logo'), findsOneWidget);
    expect(find.text('FurKeeper', findRichText: true), findsOneWidget);
    expect(find.text("Your pet's health, always on time."), findsOneWidget);
    expect(find.text(BuddyParade.caption), findsOneWidget);

    await _finish(tester, session);
    semantics.dispose();
  });

  testWidgets('P1b: screen readers read the parade caption once', (
    tester,
  ) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    final FakeSession session = _loading();
    await pumpApp(tester, session: session, settle: false);
    await tester.pump();

    // Every label in the whole semantics tree.
    final List<String> labels = [];
    void visit(SemanticsNode node) {
      if (node.label.isNotEmpty) labels.add(node.label);
      node.visitChildren((child) {
        visit(child);
        return true;
      });
    }

    SemanticsNode root = tester.getSemantics(find.byType(Scaffold).first);
    while (root.parent != null) {
      root = root.parent!;
    }
    visit(root);
    final String all = labels.join(' | ');
    expect(BuddyParade.caption.allMatches(all), hasLength(1));
    // The walkers themselves add nothing (no extra "Mochi", "Kiki", …).
    for (final String name in ['Mochi', 'Kiki', 'Bun', 'Pip', 'Shelly']) {
      expect(RegExp(name).allMatches(all), hasLength(1), reason: name);
    }

    await _finish(tester, session);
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
      final FakeSession session = _loading();
      await pumpApp(tester, session: session, settle: false);

      expect(opacity(tester), 0);
      await tester.pump(const Duration(milliseconds: 200));
      expect(opacity(tester), allOf(greaterThan(0), lessThan(1)));
      await tester.pump(const Duration(milliseconds: 200));
      expect(opacity(tester), 1);

      await _finish(tester, session);
    });

    testWidgets('BR-30: no fade with reduce motion', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final FakeSession session = _loading();
      await pumpApp(tester, session: session, settle: false);

      expect(opacity(tester), 1);

      await _finish(tester, session);
    });
  });

  group('where the Splash goes', () {
    testWidgets('first launch, signed out → Welcome', (tester) async {
      await pumpApp(
        tester,
        session: FakeSession(
          status: SessionStatus.signedOut,
          onboardingSeen: false,
        ),
      );
      expect(find.text(_welcomeSlide1), findsOneWidget);
    });

    testWidgets('signed out after Welcome → Log in', (tester) async {
      await pumpApp(
        tester,
        session: FakeSession(status: SessionStatus.signedOut),
      );
      expect(find.text('Welcome back'), findsOneWidget);
    });

    testWidgets('needsConsent → Consent', (tester) async {
      await pumpApp(
        tester,
        session: FakeSession(status: SessionStatus.needsConsent),
      );
      expect(find.text('Your privacy'), findsOneWidget);
    });

    testWidgets('ready → Home', (tester) async {
      await pumpApp(tester, session: FakeSession());
      expect(find.byType(HomeScreen), findsOneWidget);
    });
  });

  testWidgets('a loading session keeps the Splash up, then moves on', (
    tester,
  ) async {
    final FakeSession session = _loading();
    await pumpApp(tester, session: session, settle: false);

    await tester.pump(const Duration(seconds: 10));
    expect(find.text(BuddyParade.caption), findsOneWidget);

    session.status = SessionStatus.ready;
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('leaving the Splash early does not navigate later', (
    tester,
  ) async {
    final FakeSession session = _loading();
    final account = signedInAccount();
    final GoRouter router = await pumpApp(
      tester,
      session: session,
      settle: false,
      authRepository: account.auth,
      userRepository: account.users,
    );

    router.go(AppPaths.profile);
    await tester.pumpAndSettle();
    session.status = SessionStatus.ready;
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Welcome to FurKeeper'), findsOneWidget);
  });
}
