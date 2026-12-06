import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/ui/core/widgets/app_assets.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/utils/buddy_mood.dart';
import 'package:furkeeper/utils/care_status.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  String? buddy,
  bool reduceMotion = false,
}) => tester.pumpWidget(
  MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: BuddyScope(
        buddy: buddy,
        child: Center(child: child),
      ),
    ),
  ),
);

String? _asset(WidgetTester tester) {
  final SvgPicture svg = tester.widget(find.byType(SvgPicture));
  return (svg.bytesLoader as SvgAssetLoader).assetName;
}

void main() {
  tearDown(() => BuddyImage.motion = false);

  testWidgets('each state shows its own Mochi; worried for offline', (
    tester,
  ) async {
    const Map<BuddyState, String> art = {
      BuddyState.idle: AppAssets.mochiHello,
      BuddyState.remind: AppAssets.mochiRemind,
      BuddyState.party: AppAssets.mochiParty,
      BuddyState.sleep: AppAssets.mochiSleep,
    };
    for (final MapEntry<BuddyState, String> e in art.entries) {
      await _pump(tester, BuddyImage(state: e.key));
      expect(_asset(tester), e.value);
    }
    await _pump(tester, const BuddyImage(worried: true));
    expect(_asset(tester), AppAssets.mochiWorried);
  });

  testWidgets('BR-27: "None" hides Mochi, except brand screens', (
    tester,
  ) async {
    await _pump(tester, const BuddyImage(), buddy: BuddyChoice.none);
    expect(find.byType(SvgPicture), findsNothing);
    await _pump(tester, const BuddyImage(brand: true), buddy: BuddyChoice.none);
    expect(find.byType(SvgPicture), findsOneWidget);
    await _pump(tester, const BuddyImage(), buddy: BuddyChoice.mochi);
    expect(find.byType(SvgPicture), findsOneWidget);
  });

  testWidgets('BR-30: animated moves; reduce motion keeps Mochi still', (
    tester,
  ) async {
    BuddyImage.motion = true;
    const BuddyImage mochi = BuddyImage(
      state: BuddyState.party,
      animated: true,
    );
    await _pump(tester, mochi);
    final Finder moving = find.descendant(
      of: find.byType(BuddyImage),
      matching: find.byType(Transform),
    );
    expect(moving, findsWidgets);
    final Matrix4 before = tester.widget<Transform>(moving.first).transform;
    await tester.pump(const Duration(milliseconds: 350));
    final Matrix4 after = tester.widget<Transform>(moving.first).transform;
    expect(after, isNot(equals(before)));

    await _pump(tester, mochi, reduceMotion: true);
    expect(moving, findsNothing);
  });

  testWidgets('decoration only: screen readers skip Mochi', (tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await _pump(tester, const BuddyImage());
    expect(
      tester.widget<SvgPicture>(find.byType(SvgPicture)).excludeFromSemantics,
      isTrue,
    );
    semantics.dispose();
  });

  group('P1a: every Buddy', () {
    testWidgets('each Buddy × state shows its own art', (tester) async {
      for (final String b in BuddyChoice.buddies) {
        for (final BuddyState st in BuddyState.values) {
          await _pump(tester, BuddyImage(state: st), buddy: b);
          final String pose = st == BuddyState.idle ? 'hello' : st.name;
          expect(_asset(tester), 'assets/buddy/${b}_$pose.svg');
        }
        await _pump(tester, const BuddyImage(worried: true), buddy: b);
        expect(_asset(tester), 'assets/buddy/${b}_worried.svg');
      }
    });

    testWidgets('BR-29: overdue → remind for every Buddy', (tester) async {
      final DateTime noon = DateTime(2026, 12, 6, 12);
      final BuddyState state = BuddyMood.pick(
        now: noon,
        items: [
          CareItem(
            pet: const Pet(id: 'p1', name: 'Kaido', species: Species.dog),
            status: CareStatus.overdue,
            record: PetRecord(
              id: 'r1',
              petId: 'p1',
              type: RecordType.deworming,
              title: 'Deworming',
              dateGiven: DateTime(2026, 8, 1),
              nextDue: DateTime(2026, 12, 1),
            ),
          ),
        ],
        // Just marked done: still never "all done" while overdue.
        lastDoneAt: noon.subtract(const Duration(seconds: 2)),
      );
      expect(state, BuddyState.remind);
      for (final String b in BuddyChoice.buddies) {
        await _pump(tester, BuddyImage(state: state), buddy: b);
        expect(_asset(tester), 'assets/buddy/${b}_remind.svg', reason: b);
      }
    });

    testWidgets('BR-30: every party dance stops with reduce motion', (
      tester,
    ) async {
      BuddyImage.motion = true;
      final Finder moving = find.descendant(
        of: find.byType(BuddyImage),
        matching: find.byType(Transform),
      );
      for (final String b in BuddyChoice.buddies) {
        const BuddyImage party = BuddyImage(
          state: BuddyState.party,
          animated: true,
        );
        await _pump(tester, party, buddy: b);
        expect(moving, findsWidgets, reason: b);
        await tester.pump(const Duration(milliseconds: 300));
        await _pump(tester, party, buddy: b, reduceMotion: true);
        expect(moving, findsNothing, reason: b);
        expect(tester.hasRunningAnimations, isFalse, reason: b);
      }
    });

    testWidgets('announce: TalkBack reads "<Name>, your Buddy"', (
      tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      for (final BuddyProfile b in BuddyProfile.all) {
        await _pump(tester, const BuddyImage(announce: true), buddy: b.id);
        expect(
          find.bySemanticsLabel('${b.name}, your Buddy'),
          findsOneWidget,
          reason: b.name,
        );
      }
      await _pump(
        tester,
        const BuddyImage(announce: true),
        buddy: BuddyChoice.none,
      );
      expect(find.bySemanticsLabel(RegExp('your Buddy')), findsNothing);
      semantics.dispose();
    });

    testWidgets('the buddy argument beats the user choice (cards)', (
      tester,
    ) async {
      await _pump(
        tester,
        const BuddyImage(brand: true, buddy: BuddyChoice.pip),
        buddy: BuddyChoice.none,
      );
      expect(_asset(tester), 'assets/buddy/pip_hello.svg');
    });
  });
}
