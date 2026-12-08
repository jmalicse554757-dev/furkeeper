import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/buddy/buddy_voice_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/ui/buddy/buddy_help_sheet.dart';
import 'package:furkeeper/ui/core/widgets/buddy_help_button.dart';
import 'package:furkeeper/utils/buddy_help.dart';

import '../../helpers/fake_local_prefs.dart';
import '../../helpers/fake_voice.dart';
import '../../helpers/pump_app.dart';

final Pet _kaido = Pet(
  id: 'p1',
  name: 'Kaido',
  species: Species.dog,
  createdAt: DateTime(2026, 1, 1),
);

const Map<HelpScreen, String> _paths = {
  HelpScreen.home: '/home',
  HelpScreen.pets: '/pets',
  HelpScreen.vets: '/vets',
  HelpScreen.profile: '/profile',
};

Future<(GoRouter, FakeTtsService)> _app(WidgetTester tester) async {
  final FakeTtsService tts = FakeTtsService();
  final GoRouter router = await pumpApp(
    tester,
    petRepository: PetRepositoryFake(pets: [_kaido]),
    buddyVoiceRepository: BuddyVoiceRepository(
      prefs: FakeLocalPrefsService(),
      tts: tts,
      sound: FakeSoundModeService(),
    ),
  );
  return (router, tts);
}

Future<void> _openFrom(
  WidgetTester tester,
  GoRouter router,
  HelpScreen screen,
) async {
  router.go(_paths[screen]!);
  await _settle(tester);
  await tester.tap(find.byType(BuddyHelpButton));
  await _settle(tester);
}

/// Profile keeps a spinner going in tests, so no pumpAndSettle there.
Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void _phone(WidgetTester tester, double scale) {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

void main() {
  for (final HelpScreen screen in HelpScreen.values) {
    testWidgets('${screen.name}: the help button opens that screen\'s Q&As', (
      tester,
    ) async {
      final (GoRouter router, _) = await _app(tester);
      await _openFrom(tester, router, screen);
      expect(find.byType(BuddyHelpSheet), findsOneWidget);
      for (final HelpQa qa in BuddyHelp.forScreen(screen)) {
        expect(find.text(qa.question), findsOneWidget);
      }
      // Another screen's questions are not there.
      final HelpScreen other =
          HelpScreen.values[(screen.index + 1) % HelpScreen.values.length];
      expect(
        find.text(BuddyHelp.forScreen(other).first.question),
        findsNothing,
      );
      await tester.dragUntilVisible(
        find.text(BuddyHelp.emergency),
        find.byType(BuddyHelpSheet),
        const Offset(0, -200),
      );
      expect(find.text(BuddyHelp.emergency), findsOneWidget);
    });
  }

  testWidgets('tapping the Buddy on Home opens the Home help', (tester) async {
    await _app(tester);
    await tester.tap(find.byKey(const Key('homeBuddy')));
    await tester.pumpAndSettle();
    expect(
      find.text(BuddyHelp.forScreen(HelpScreen.home).first.question),
      findsOneWidget,
    );
  });

  testWidgets('emergency line → Vets with SOS on', (tester) async {
    final (GoRouter router, _) = await _app(tester);
    await _openFrom(tester, router, HelpScreen.pets);
    await tester.ensureVisible(find.text(BuddyHelp.emergency));
    await tester.tap(find.text(BuddyHelp.emergency));
    await tester.pumpAndSettle();
    expect(find.byType(BuddyHelpSheet), findsNothing);
    final Uri uri = router.routerDelegate.currentConfiguration.uri;
    expect(uri.path, '/vets');
    expect(uri.queryParameters['sos'], '1');
  });

  testWidgets('Read aloud speaks; closing the sheet stops it', (tester) async {
    final (GoRouter router, FakeTtsService tts) = await _app(tester);
    await _openFrom(tester, router, HelpScreen.vets);
    await tester.ensureVisible(find.text(BuddyHelp.readAloudLabel));
    await tester.tap(find.text(BuddyHelp.readAloudLabel));
    await tester.pumpAndSettle();
    expect(tts.spoken.single, BuddyHelp.spokenText(HelpScreen.vets));
    expect(find.text(BuddyHelp.stopLabel), findsOneWidget);
    final int before = tts.stops;
    await tester.tapAt(const Offset(10, 10)); // the barrier
    await tester.pumpAndSettle();
    expect(find.byType(BuddyHelpSheet), findsNothing);
    expect(tts.stops, greaterThan(before));
  });

  testWidgets('leaving the app stops reading (foreground only)', (
    tester,
  ) async {
    final (GoRouter router, FakeTtsService tts) = await _app(tester);
    await _openFrom(tester, router, HelpScreen.home);
    await tester.ensureVisible(find.text(BuddyHelp.readAloudLabel));
    await tester.tap(find.text(BuddyHelp.readAloudLabel));
    await tester.pumpAndSettle();
    final int before = tts.stops;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(tts.stops, greaterThan(before));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text(BuddyHelp.readAloudLabel), findsOneWidget);
  });

  for (final HelpScreen screen in HelpScreen.values) {
    testWidgets('200% text at 360x640 (${screen.name}): no overflow', (
      tester,
    ) async {
      _phone(tester, 2);
      final (GoRouter router, _) = await _app(tester);
      await _openFrom(tester, router, screen);
      expect(tester.takeException(), isNull);
      await tester.dragUntilVisible(
        find.text(BuddyHelp.emergency),
        find.byType(BuddyHelpSheet),
        const Offset(0, -200),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('TalkBack: help button, header, Q&As, buttons, emergency link', (
    tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final (GoRouter router, _) = await _app(tester);
    router.go('/vets');
    await _settle(tester);
    expect(
      tester.getSemantics(find.byType(BuddyHelpButton)),
      isSemantics(label: 'Help', isButton: true, hasTapAction: true),
    );
    await _openFrom(tester, router, HelpScreen.vets);
    expect(
      tester.getSemantics(find.text(BuddyHelp.title)),
      isSemantics(isHeader: true),
    );
    final HelpQa first = BuddyHelp.forScreen(HelpScreen.vets).first;
    expect(
      find.bySemanticsLabel('${first.question}\n${first.answer}'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel(BuddyHelp.readAloudLabel), findsOneWidget);
    expect(find.bySemanticsLabel(BuddyHelp.contactLabel), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel(BuddyHelp.emergency)),
      isSemantics(isLink: true, hasTapAction: true),
    );
    handle.dispose();
  });
}
