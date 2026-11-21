import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/app/theme/app_colors.dart';

double _contrast(Color a, Color b) {
  final double la = a.computeLuminance();
  final double lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  test('secondary text is #4B5563 (Nov 17)', () {
    expect(AppColors.gray, const Color(0xFF4B5563));
  });

  test('secondary text reaches WCAG AA 4.5:1 on every light background', () {
    for (final Color background in [
      AppColors.white,
      AppColors.cardGray,
      AppColors.buttonGray,
      const Color(0xFFF6F7F8), // My pets / Home page
      AppColors.veryLightTeal,
    ]) {
      expect(
        _contrast(AppColors.gray, background),
        greaterThanOrEqualTo(4.5),
        reason: background.toString(),
      );
    }
  });
}
