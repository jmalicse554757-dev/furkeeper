/// Spacing and size constants, on the 8 px grid.
abstract final class AppSpacing {
  static const double s8 = 8;
  static const double s16 = 16;
  static const double s24 = 24;
  static const double s32 = 32;
  static const double s40 = 40;
  static const double s48 = 48;

  /// Left and right padding of every screen.
  static const double gutter = 24;

  static const double minTouchTarget = 44;

  /// Android's minimum tap target (F27). The 40/44 px circles keep their
  /// drawn size and get this much room to be tapped.
  static const double a11yTouchTarget = 48;
  static const double buttonHeight = 52;
}
