import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/data/repositories/buddy/buddy_tips_repository.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/ui/core/widgets/buddy_tip.dart';
import 'package:furkeeper/utils/buddy_mood.dart';

import '../../../helpers/fake_local_prefs.dart';

Future<void> _pump(
  WidgetTester tester,
  BuddyTipsRepository repo, {
  String? buddy,
}) async {
  await tester.pumpWidget(
    Provider<BuddyTipsRepository>.value(
      value: repo,
      child: MaterialApp(
        home: BuddyScope(
          buddy: buddy,
          child: const Scaffold(body: BuddyTip(screen: BuddyTips.home)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final String homeTip = BuddyTips.textFor(BuddyTips.home, null)!;

  testWidgets('BR-28: shows once per screen and closes with ✕', (tester) async {
    final FakeLocalPrefsService prefs = FakeLocalPrefsService();
    final BuddyTipsRepository repo = BuddyTipsRepository(prefs: prefs);
    await _pump(tester, repo);
    expect(find.text(homeTip), findsOneWidget);
    expect(prefs.values[BuddyTipsRepository.seenKey], [BuddyTips.home]);

    await tester.tap(find.byTooltip(BuddyTip.closeLabel));
    await tester.pumpAndSettle();
    expect(find.text(homeTip), findsNothing);

    // Next visit: already seen.
    await tester.pumpWidget(const SizedBox());
    await _pump(tester, repo);
    expect(find.text(homeTip), findsNothing);
  });

  testWidgets('tips switched off, or Buddy "None": no tip', (tester) async {
    final FakeLocalPrefsService off = FakeLocalPrefsService()
      ..values[BuddyTipsRepository.tipsOnKey] = false;
    await _pump(tester, BuddyTipsRepository(prefs: off));
    expect(find.text(homeTip), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await _pump(
      tester,
      BuddyTipsRepository(prefs: FakeLocalPrefsService()),
      buddy: BuddyChoice.none,
    );
    expect(find.text(homeTip), findsNothing);
  });

  test('the switch is on by default and stays on this phone', () async {
    final FakeLocalPrefsService prefs = FakeLocalPrefsService();
    final BuddyTipsRepository repo = BuddyTipsRepository(prefs: prefs);
    expect(await repo.tipsOn(), isTrue);
    await repo.setTipsOn(false);
    expect(await repo.tipsOn(), isFalse);
    expect(await repo.shouldShow(BuddyTips.vetMap), isFalse);
    expect(prefs.values[BuddyTipsRepository.tipsOnKey], isFalse);
  });

  test('every Phase 1 tip has words', () {
    expect(BuddyTips.screens, [
      BuddyTips.home,
      BuddyTips.vetMap,
      BuddyTips.addRecord,
    ]);
    for (final String s in BuddyTips.screens) {
      expect(BuddyTips.textFor(s, BuddyChoice.mochi), isNotEmpty);
    }
    expect(BuddyTips.textFor('unknown', BuddyChoice.mochi), isNull);
  });

  test('textFor fills {buddy} with the chosen Buddy; the slot never shows', () {
    for (final String buddy in BuddyChoice.buddies) {
      for (final String s in BuddyTips.screens) {
        expect(BuddyTips.textFor(s, buddy), isNot(contains('{buddy}')));
      }
      expect(
        BuddyTips.textFor(BuddyTips.home, buddy),
        startsWith("Hi! I'm ${BuddyChoice.nameOf(buddy)}."),
      );
    }
  });
}
