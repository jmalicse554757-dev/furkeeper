import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/utils/date_text.dart';
import 'package:furkeeper/utils/pet_summary.dart';

typedef WeightPoint = ({DateTime date, double kg});

/// A simple weight line chart (no chart package): points spaced by date,
/// min and max on the left, first and last date below. Needs 2+ points.
class WeightChart extends StatelessWidget {
  const WeightChart({super.key, required this.points});

  /// Oldest first.
  final List<WeightPoint> points;

  /// What TalkBack reads instead of the drawing.
  static String describe(List<WeightPoint> points) {
    final WeightPoint first = points.first;
    final WeightPoint last = points.last;
    return 'Weight chart: ${weightText(first.kg)} on ${shortDate(first.date)}'
        ' to ${weightText(last.kg)} on ${shortDate(last.date)}, '
        '${points.length} entries';
  }

  @override
  Widget build(BuildContext context) {
    final double min = points.map((p) => p.kg).reduce((a, b) => a < b ? a : b);
    final double max = points.map((p) => p.kg).reduce((a, b) => a > b ? a : b);
    final TextStyle axis = AppTextStyles.caption.copyWith(
      color: AppColors.gray,
    );
    return Semantics(
      label: describe(points),
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 16, 16, 12),
        decoration: BoxDecoration(
          color: const Color(0xFFF9FAFB),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          children: [
            SizedBox(
              height: 140,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(weightText(max), style: axis),
                      Text(weightText(min), style: axis),
                    ],
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: CustomPaint(painter: _LinePainter(points, min, max)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(shortDate(points.first.date), style: axis),
                Text(shortDate(points.last.date), style: axis),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.points, this.min, this.max);

  final List<WeightPoint> points;
  final double min;
  final double max;

  @override
  void paint(Canvas canvas, Size size) {
    final int start = points.first.date.millisecondsSinceEpoch;
    final int span = points.last.date.millisecondsSinceEpoch - start;
    final double range = max - min;
    const double pad = 6;

    Offset at(WeightPoint p) {
      final double x = span == 0
          ? size.width / 2
          : (p.date.millisecondsSinceEpoch - start) / span * size.width;
      final double y = range == 0
          ? size.height / 2
          : pad + (1 - (p.kg - min) / range) * (size.height - 2 * pad);
      return Offset(x, y);
    }

    final Paint grid = Paint()
      ..color = AppColors.divider
      ..strokeWidth = 1;
    for (final double y in [pad, size.height / 2, size.height - pad]) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    final Path line = Path();
    for (int i = 0; i < points.length; i++) {
      final Offset o = at(points[i]);
      i == 0 ? line.moveTo(o.dx, o.dy) : line.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(
      line,
      Paint()
        ..color = AppColors.teal
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    final Paint dot = Paint()..color = AppColors.teal700;
    for (final WeightPoint p in points) {
      canvas.drawCircle(at(p), 4, dot);
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.points != points || old.min != min || old.max != max;
}
