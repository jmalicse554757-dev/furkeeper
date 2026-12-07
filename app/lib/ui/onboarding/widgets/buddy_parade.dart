import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'package:furkeeper/ui/core/widgets/app_assets.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/utils/buddy_mood.dart';

/// Splash parade (screen 1, P1b; prototype Main.dc.html): the 5 Buddies walk
/// back and forth on a dashed line. Brand art: shows for everyone, "None"
/// included. Decoration only (screen readers skip it; the words below say
/// who they are). Reduce motion (BR-30) → the 5 Buddies stand still, spread
/// along the line. Never delays Splash: it only draws.
class BuddyParade extends StatefulWidget {
  const BuddyParade({super.key});

  static const double height = 52;

  /// Walker size (prototype: 44 × 36 px).
  static const Size walkerSize = Size(44, 36);

  /// The words under the line (prototype).
  static const String caption =
      'Mochi, Kiki, Bun, Pip and Shelly are ready to help.';

  /// One there-and-back walk per Buddy and where it starts (prototype
  /// `animation-duration` and negative `animation-delay`).
  static const Map<String, (Duration, Duration)> walks = {
    BuddyChoice.mochi: (Duration(seconds: 12), Duration.zero),
    BuddyChoice.kiki: (Duration(seconds: 15), Duration(milliseconds: 1300)),
    BuddyChoice.bun: (Duration(seconds: 11), Duration(milliseconds: 2600)),
    BuddyChoice.pip: (Duration(seconds: 13), Duration(milliseconds: 3900)),
    BuddyChoice.shelly: (Duration(seconds: 28), Duration(milliseconds: 5400)),
  };

  /// Where a walker is at [phase] (0–1 of its walk): x as a share of the
  /// way across, and whether it faces left (prototype `fk-walk`: out in
  /// 48 %, turn, back in 48 %, turn).
  static (double, bool) walkAt(double phase) {
    final double p = phase % 1;
    if (p < 0.48) return (p / 0.48, false);
    if (p < 0.5) return (1, false);
    if (p < 0.98) return (1 - (p - 0.5) / 0.48, true);
    return (0, false);
  }

  @override
  State<BuddyParade> createState() => _BuddyParadeState();
}

class _BuddyParadeState extends State<BuddyParade>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final ValueNotifier<Duration> _elapsed = ValueNotifier(Duration.zero);

  void _tick(Duration elapsed) => _elapsed.value = elapsed;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool still =
        !BuddyImage.motion ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (still && _ticker.isActive) _ticker.stop();
    if (!still && !_ticker.isActive) _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _elapsed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool still = !_ticker.isActive;
    return ExcludeSemantics(
      child: SizedBox(
        height: BuddyParade.height,
        width: double.infinity,
        child: CustomPaint(
          painter: const _DashedLine(),
          child: LayoutBuilder(
            builder: (context, box) {
              final double travel = math.max(
                0,
                box.maxWidth - BuddyParade.walkerSize.width - 8,
              );
              final List<String> ids = BuddyChoice.buddies;
              return ValueListenableBuilder<Duration>(
                valueListenable: _elapsed,
                builder: (context, elapsed, _) => Stack(
                  children: [
                    for (int i = 0; i < ids.length; i++)
                      _walker(ids[i], i, travel, elapsed, still),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _walker(
    String id,
    int index,
    double travel,
    Duration elapsed,
    bool still,
  ) {
    final Widget art = SvgPicture.asset(
      AppAssets.buddy(id, 'walk'),
      key: Key('parade_$id'),
      width: BuddyParade.walkerSize.width,
      height: BuddyParade.walkerSize.height,
      excludeFromSemantics: true,
    );
    if (still) {
      // Spread along the line, all facing right.
      return Positioned(
        left: travel * index / (BuddyChoice.buddies.length - 1),
        bottom: 0,
        child: art,
      );
    }
    final (Duration walk, Duration start) = BuddyParade.walks[id]!;
    final double phase = (elapsed + start).inMicroseconds / walk.inMicroseconds;
    final (double x, bool left) = BuddyParade.walkAt(phase);
    return Positioned(
      left: travel * x,
      bottom: _bob(id, elapsed),
      child: Transform.flip(flipX: left, child: art),
    );
  }

  /// A little step bounce per Buddy (prototype side-view rigs: trot, prowl,
  /// hop, waddle, crawl), in px.
  static double _bob(String id, Duration elapsed) {
    final double s = elapsed.inMicroseconds / 1e6;
    double wave(double period) => (1 - math.cos(s / period * 2 * math.pi)) / 2;
    return switch (id) {
      BuddyChoice.mochi => 1.6 * wave(0.22),
      BuddyChoice.kiki => 1.2 * wave(0.45),
      BuddyChoice.bun => 8 * math.max(0, math.sin(s / 0.8 * 2 * math.pi)),
      BuddyChoice.pip => 1.4 * wave(0.15),
      _ => 0.5 * wave(1.8),
    };
  }
}

/// The prototype's 2 px #E5E7EB dashed bottom line.
class _DashedLine extends CustomPainter {
  const _DashedLine();

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = const Color(0xFFE5E7EB)
      ..strokeWidth = 2;
    final double y = size.height - 1;
    for (double x = 0; x < size.width; x += 10) {
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + 6, size.width), y),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DashedLine old) => false;
}
