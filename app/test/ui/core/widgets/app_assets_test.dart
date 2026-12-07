import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/ui/core/widgets/app_assets.dart';

/// The SVGs were cleaned from the prototype by hand, so check that each
/// one is bundled, parses and draws.
void main() {
  // The viewBox sizes, so a wrong or empty file can't pass.
  final Map<String, Size> expectedSizes = {
    AppAssets.logo: const Size(200, 200),
    AppAssets.mochiHello: Size(48, 61),
    AppAssets.mochiRemind: Size(48, 61),
    AppAssets.mochiParty: Size(48, 61),
    AppAssets.mochiSleep: Size(48, 61),
    AppAssets.mochiWorried: Size(48, 61),
    for (final String path in AppAssets.buddies) path: Size(48, 61),
    for (final String path in AppAssets.walkers) path: Size(64, 52),
    AppAssets.decorPaw: Size(24, 24),
    AppAssets.decorHeart: Size(24, 24),
    AppAssets.decorSyringe: Size(24, 24),
    AppAssets.decorBone: Size(24, 24),
    AppAssets.decorStethoscope: Size(24, 24),
    AppAssets.decorBell: Size(24, 24),
    AppAssets.decorPill: Size(24, 24),
    AppAssets.faceDog: Size(48, 48),
    AppAssets.faceCat: Size(48, 48),
    AppAssets.facePaw: Size(48, 48),
  };

  test('every asset has an expected size', () {
    expect(expectedSizes.keys, unorderedEquals(AppAssets.all));
  });

  for (final String path in AppAssets.all) {
    testWidgets('$path parses and renders', (tester) async {
      final PictureInfo? info = await tester.runAsync(
        () => vg.loadPicture(SvgAssetLoader(path), null),
      );
      expect(info, isNotNull);
      expect(info!.size, expectedSizes[path]);
      info.picture.dispose();

      await tester.pumpWidget(
        Center(child: SvgPicture.asset(path, width: 100)),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(SvgPicture), findsOneWidget);
    });
  }
}
