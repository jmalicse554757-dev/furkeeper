import 'dart:math';

import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';

/// D8: a short confetti fall (about 2 s) over the celebration card. A tap
/// anywhere skips it. Reduce motion on (BR-30): nothing is drawn at all.
/// Decoration only: hidden from screen readers.
class Confetti extends StatefulWidget {
  const Confetti({super.key});

  static const Duration duration = Duration(milliseconds: 2000);

  /// The paint layer (tests check it's gone with reduce motion).
  static const Key paintKey = Key('confettiPaint');

  @override
  State<Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<Confetti>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: Confetti.duration,
  )..addStatusListener(_onStatus);
  bool _done = false;
  bool _started = false;

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) _skip();
  }

  void _skip() {
    if (_done || !mounted) return;
    _controller.stop();
    setState(() => _done = true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _done = true;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_done) return const SizedBox.shrink();
    return ExcludeSemantics(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _skip,
        child: CustomPaint(
          key: Confetti.paintKey,
          size: Size.infinite,
          painter: _ConfettiPainter(_controller),
        ),
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.progress) : super(repaint: progress);

  final Animation<double> progress;

  static const List<Color> _colors = [
    AppColors.teal,
    AppColors.coral,
    Color(0xFFFBBF24),
    Color(0xFF60A5FA),
  ];

  // Same pieces every time (no flicker between frames).
  static final List<(double, double, double, double)> _pieces = () {
    final Random r = Random(8);
    return [
      for (int i = 0; i < 60; i++)
        (r.nextDouble(), r.nextDouble() * 0.5, r.nextDouble(), r.nextDouble()),
    ];
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final double t = progress.value;
    final Paint paint = Paint();
    for (int i = 0; i < _pieces.length; i++) {
      final (double x, double delay, double spin, double drift) = _pieces[i];
      final double fall = ((t - delay) / (1 - delay)).clamp(0.0, 1.0);
      if (fall == 0) continue;
      final Offset at = Offset(
        size.width * x + sin(fall * pi * 2 + drift * 6) * 16,
        -12 + (size.height + 24) * fall,
      );
      paint.color = _colors[i % _colors.length].withValues(
        alpha: 1 - fall * 0.6,
      );
      canvas
        ..save()
        ..translate(at.dx, at.dy)
        ..rotate(spin * pi * 2 + fall * pi * 4)
        ..drawRect(const Rect.fromLTWH(-4, -2, 8, 4), paint)
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => false;
}
