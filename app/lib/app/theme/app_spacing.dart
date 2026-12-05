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

  /// Android's minimum tap target, app-wide (F27, X6 Dec 5: was 44).
  static const double minTouchTarget = 48;

  /// Drawn size of the round icon buttons (Back, camera, bell). They sit
  /// inside a [minTouchTarget] box so the tap area stays 48.
  static const double roundButton = 44;
  static const double buttonHeight = 52;
}
