import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/ui/core/widgets/app_assets.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/utils/buddy_mood.dart';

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
}
