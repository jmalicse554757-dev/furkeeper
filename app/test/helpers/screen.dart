import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Loads the bundled Plus Jakarta Sans so widget tests lay text out with the
/// real font (fix/small-screen-text): clipping and overflow depend on real
/// glyph widths, which the test fallback font does not have.
Future<void> loadAppFonts() async {
  final FontLoader loader = FontLoader('PlusJakartaSans');
  const String dir = 'assets/fonts/plus_jakarta_sans';
  for (final String file in const [
    'PlusJakartaSans-Regular.ttf',
    'PlusJakartaSans-Medium.ttf',
    'PlusJakartaSans-SemiBold.ttf',
    'PlusJakartaSans-Bold.ttf',
    'PlusJakartaSans-ExtraBold.ttf',
  ]) {
    loader.addFont(
      File('$dir/$file').readAsBytes().then(
        (List<int> bytes) => ByteData.view(Uint8List.fromList(bytes).buffer),
      ),
    );
  }
  await loader.load();
}

/// A small phone at [textScale]: Freebuff's 360×640 screen pack. Call before
/// pumping; [resetScreen] is registered to undo it after the test.
Future<void> useScreen(
  WidgetTester tester, {
  double textScale = 1,
  Size size = const Size(360, 640),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });
}

/// Fails if the last frame overflowed (RenderFlex/paragraph overflow throws in
/// debug, so the exception sits in the test's pending queue).
void expectNoOverflow(WidgetTester tester) {
  expect(
    tester.takeException(),
    isNull,
    reason: 'a widget overflowed at this screen size / text scale',
  );
}
