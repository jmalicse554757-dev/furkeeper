// Renders the Android launcher icons from assets/brand/furkeeper_logo.svg.
//
// Run from app/ when the logo changes:
//   flutter test tool/render_launcher_icons.dart
//
// It lives in tool/, so the normal `flutter test` (test/ only) and CI skip it.
// No icon package: flutter_launcher_icons failed the package check
// (no release in over a year), and it needs PNG input anyway.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

const String _logoAsset = 'assets/brand/furkeeper_logo.svg';
const String _resDir = 'android/app/src/main/res';

/// Centre of the logo ring, in SVG units (viewBox 0 0 200 200).
const Offset _logoCentre = Offset(100, 104);

/// Farthest drawn point from [_logoCentre] (the heart's top-right edge),
/// in SVG units, with a little margin.
const double _logoRadius = 120;

const Map<String, double> _densities = {
  'mdpi': 1,
  'hdpi': 1.5,
  'xhdpi': 2,
  'xxhdpi': 3,
  'xxxhdpi': 4,
};

// Adaptive icon: 108 dp layers; everything inside the 66 dp safe circle.
const double _adaptiveSizeDp = 108;
const double _safeRadiusDp = 33;

// Legacy icon (API 24-25): 48 dp, logo on a white rounded square.
const double _legacySizeDp = 48;
const double _legacyLogoRadiusDp = 21;
const double _legacyCornerDp = 10;

/// White becomes transparent, every colour becomes solid: A' = 3A - R - G - B.
/// The white outlines between ring, dog, cat and heart turn into gaps, so the
/// themed (monochrome) icon keeps its shapes. Android only uses the alpha;
/// black just makes the file easy to check by eye.
const List<double> _monochromeMatrix = [
  0, 0, 0, 0, 0, //
  0, 0, 0, 0, 0, //
  0, 0, 0, 0, 0, //
  -1, -1, -1, 3, 0, //
];

void main() {
  testWidgets('render launcher icons', (tester) async {
    await tester.runAsync(() async {
      final PictureInfo logo = await vg.loadPicture(
        const SvgAssetLoader(_logoAsset),
        null,
      );

      for (final MapEntry<String, double> density in _densities.entries) {
        final String mipmap = '$_resDir/mipmap-${density.key}';
        final double px = density.value;

        await _write(
          '$mipmap/ic_launcher_foreground.png',
          await _render(
            logo,
            sizePx: (_adaptiveSizeDp * px).round(),
            logoRadiusPx: _safeRadiusDp * px,
          ),
        );
        await _write(
          '$mipmap/ic_launcher_monochrome.png',
          await _render(
            logo,
            sizePx: (_adaptiveSizeDp * px).round(),
            logoRadiusPx: _safeRadiusDp * px,
            monochrome: true,
          ),
        );
        await _write(
          '$mipmap/ic_launcher.png',
          await _render(
            logo,
            sizePx: (_legacySizeDp * px).round(),
            logoRadiusPx: _legacyLogoRadiusDp * px,
            whiteCornerRadiusPx: _legacyCornerDp * px,
          ),
        );
      }
      logo.picture.dispose();
    });
  });
}

Future<Uint8List> _render(
  PictureInfo logo, {
  required int sizePx,
  required double logoRadiusPx,
  bool monochrome = false,
  double? whiteCornerRadiusPx,
}) async {
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  final Canvas canvas = Canvas(recorder);
  final double size = sizePx.toDouble();

  if (whiteCornerRadiusPx != null) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, size, size),
        Radius.circular(whiteCornerRadiusPx),
      ),
      Paint()..color = const Color(0xFFFFFFFF),
    );
  }

  canvas.save();
  canvas.translate(size / 2, size / 2);
  final double scale = logoRadiusPx / _logoRadius;
  canvas.scale(scale);
  canvas.translate(-_logoCentre.dx, -_logoCentre.dy);
  if (monochrome) {
    canvas.saveLayer(
      null,
      Paint()..colorFilter = const ColorFilter.matrix(_monochromeMatrix),
    );
  }
  canvas.drawPicture(logo.picture);
  if (monochrome) canvas.restore();
  canvas.restore();

  final ui.Image image = await recorder.endRecording().toImage(sizePx, sizePx);
  final ByteData? bytes = await image.toByteData(
    format: ui.ImageByteFormat.png,
  );
  image.dispose();
  return bytes!.buffer.asUint8List();
}

Future<void> _write(String path, Uint8List bytes) async {
  final File file = File(path);
  await file.parent.create(recursive: true);
  await file.writeAsBytes(bytes);
  // ignore: avoid_print
  print('wrote $path (${bytes.length} bytes)');
}
