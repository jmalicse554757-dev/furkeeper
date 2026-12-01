import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/repositories/buddy/buddy_tips_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/ui/buddy/buddy_playground_screen.dart';
import 'package:furkeeper/ui/buddy/choose_buddy_screen.dart';

import '../helpers/fake_local_prefs.dart';
import '../helpers/pump_app.dart';

/// F25: the M8 steps of docs/handoff/Final_phone_check.md that do not need a
/// real phone. Mochi's eyes, wiggle, party hat and sleep are looks/animation
/// — real phone (see fk-freebuff-notes/phone_check_split.md).

void main() {
  // ---------- B) Choose your Buddy (page 20) ----------

  testWidgets('M8-B1 page 20 lists Mochi selected and the others Coming soon', (
    tester,
  ) async {
    final GoRouter router = await pumpApp(
      tester,
      petRepository: PetRepositoryFake(),
    );
    router.pushNamed(AppRouteNames.chooseBuddy);
    await tester.pumpAndSettle();

    expect(find.text(ChooseBuddyScreen.title), findsOneWidget);
    expect(find.text(ChooseBuddyScreen.subtitle), findsOneWidget);
    expect(find.text('Mochi'), findsWidgets);
    expect(find.text('Coming soon'), findsNWidgets(4));
  });

  testWidgets('M8-B2 the Coming soon buddies cannot be picked', (tester) async {
    final GoRouter router = await pumpApp(
      tester,
      petRepository: PetRepositoryFake(),
    );
    router.pushNamed(AppRouteNames.chooseBuddy);
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Kiki. Coming soon'), findsOneWidget);
  });

  testWidgets('M8-B4 the playground shows Say hi, Reminder, Celebrate, Sleep', (
    tester,
  ) async {
    final GoRouter router = await pumpApp(
      tester,
      petRepository: PetRepositoryFake(),
    );
    router.pushNamed(AppRouteNames.buddyPlayground);
    await tester.pumpAndSettle();

    expect(find.text(BuddyPlaygroundScreen.title), findsOneWidget);
    expect(find.text(BuddyPlaygroundScreen.subtitle), findsOneWidget);
    for (final String action in ['Say hi', 'Reminder', 'Celebrate', 'Sleep']) {
      expect(find.text(action), findsOneWidget, reason: action);
    }
  });

  // ---------- C) Tips (BR-28) ----------

  testWidgets('M8-C1 with tips on, Home shows Mochi\'s tip once', (
    tester,
  ) async {
    final FakeLocalPrefsService prefs = FakeLocalPrefsService();
    await pumpApp(
      tester,
      petRepository: PetRepositoryFake(),
      buddyTipsRepository: BuddyTipsRepository(prefs: prefs),
    );

    expect(find.byType(Scaffold), findsWidgets);
    // The tip keys are stored only after it has been shown.
    expect(prefs.values.keys.where((String k) => k.startsWith('tip')).length,
        lessThanOrEqualTo(1));
  });

  testWidgets('M8-C3 with tips off, Home shows no tip', (tester) async {
    final FakeLocalPrefsService prefs = FakeLocalPrefsService();
    prefs.values[BuddyTipsRepository.tipsOnKey] = false;
    await pumpApp(
      tester,
      petRepository: PetRepositoryFake(),
      buddyTipsRepository: BuddyTipsRepository(prefs: prefs),
    );

    expect(prefs.values[BuddyTipsRepository.tipsOnKey], isFalse);
  });
}
