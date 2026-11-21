import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'package:furkeeper/ui/core/widgets/app_assets.dart';

/// The soft teal page background (prototype v2: Home, My pets, No pets
/// yet, Loading): page color → glow circles → faint line icons → [child].
///
/// Decoration only: it's excluded from semantics and never takes taps. The
/// icons sit in the margins and header; they're left out in high contrast.
/// Positions come from the 390×844 prototype and scale with the width.
class AppBackground extends StatelessWidget {
  const AppBackground({
    super.key,
    this.icons = true,
    this.page = Colors.white,
    required this.child,
  });

  final bool icons;
  final Color page;
  final Widget child;

  /// The prototype's frame width; everything scales by width / this.
  static const double designWidth = 390;

  /// Icon stroke color: Teal 700 at 13 %.
  static const Color iconColor = Color(0x210F766E);

  @override
  Widget build(BuildContext context) {
    final bool showIcons = icons && !MediaQuery.highContrastOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final double scale = constraints.maxWidth.isFinite
            ? constraints.maxWidth / designWidth
            : 1;
        return Stack(
          children: [
            Positioned.fill(child: ColoredBox(color: page)),
            Positioned.fill(
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: CustomPaint(painter: GlowPainter(scale)),
                ),
              ),
            ),
            if (showIcons)
              Positioned.fill(
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: Stack(
                      clipBehavior: Clip.hardEdge,
                      children: [
                        for (final _Decor d in _decor)
                          Positioned(
                            left: d.x * scale,
                            top: d.y * scale,
                            child: Transform.rotate(
                              angle: d.degrees * math.pi / 180,
                              child: SvgPicture.asset(
                                d.asset,
                                width: d.size * scale,
                                height: d.size * scale,
                                colorFilter: const ColorFilter.mode(
                                  iconColor,
                                  BlendMode.srcIn,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            child,
          ],
        );
      },
    );
  }
}

/// One faint icon: top-left at ([x], [y]) on the 390×844 frame.
class _Decor {
  const _Decor(this.asset, this.x, this.y, this.size, this.degrees);

  final String asset;
  final double x;
  final double y;
  final double size;
  final double degrees;
}

/// Margins and header only (prototype v2 page 7), never behind text.
const List<_Decor> _decor = [
  _Decor(AppAssets.decorHeart, 250, 24, 30, -14),
  _Decor(AppAssets.decorSyringe, 196, 106, 28, 28),
  _Decor(AppAssets.decorPaw, 4, 150, 30, -18),
  _Decor(AppAssets.decorStethoscope, 360, 306, 30, 16),
  _Decor(AppAssets.decorHeart, 2, 398, 28, 8),
  _Decor(AppAssets.decorBell, 360, 508, 32, -12),
  _Decor(AppAssets.decorHeart, 2, 590, 30, -8),
  _Decor(AppAssets.decorBone, 6, 690, 30, 22),
  _Decor(AppAssets.decorPill, 338, 704, 34, -22),
];

/// One glow: center, radius and gradient stops (prototype v2).
class Glow {
  const Glow(this.center, this.radius, this.colors, this.stops);

  final Offset center;
  final double radius;
  final List<Color> colors;
  final List<double> stops;
}

/// The 4 radial glows of the 390×844 frame, fading to transparent.
const List<Glow> appGlows = [
  Glow(
    Offset(350, 30),
    210,
    [Color(0x8C2DD4BF), Color(0x385EEAD4), Color(0x005EEAD4)], // 55 %, 22 %
    [0, 0.55, 1],
  ),
  Glow(
    Offset(10, 250),
    150,
    [Color(0x5934D399), Color(0x0034D399)], // 35 %
    [0, 1],
  ),
  Glow(
    Offset(400, 640),
    170,
    [Color(0x3814B8A6), Color(0x0014B8A6)], // 22 %
    [0, 1],
  ),
  Glow(
    Offset(-10, 760),
    120,
    [Color(0x5934D399), Color(0x0034D399)], // 35 %
    [0, 1],
  ),
];

class GlowPainter extends CustomPainter {
  const GlowPainter(this.scale);

  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    for (final Glow glow in appGlows) {
      final Offset center = glow.center * scale;
      final double radius = glow.radius * scale;
      final Paint paint = Paint()
        ..shader = RadialGradient(
          colors: glow.colors,
          stops: glow.stops,
        ).createShader(Rect.fromCircle(center: center, radius: radius));
      canvas.drawCircle(center, radius, paint);
    }
  }

  @override
  bool shouldRepaint(GlowPainter oldDelegate) => oldDelegate.scale != scale;
}
