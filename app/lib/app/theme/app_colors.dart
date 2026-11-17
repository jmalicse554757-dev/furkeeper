import 'package:flutter/material.dart';

/// Every FurKeeper brand color.
abstract final class AppColors {
  /// Icons, active tab, large headings (24 px+) and decoration.
  static const Color teal = Color(0xFF0D9488);

  /// Primary button fill, secondary button outline/text, text links,
  /// and "done / up to date" states.
  static const Color teal700 = Color(0xFF0F766E);

  static const Color teal900 = Color(0xFF134E4A);
  static const Color coral = Color(0xFFFB7185);
  static const Color veryLightTeal = Color(0xFFF0FDFA);
  static const Color cardGray = Color(0xFFF5F6F7);
  static const Color ink = Color(0xFF111827);

  /// Secondary text (and gray icons). #4B5563 since Nov 17: #6B7280 was
  /// 4.47:1 on #F5F6F7, below WCAG AA 4.5:1 (now about 7:1).
  static const Color gray = Color(0xFF4B5563);

  /// Due soon.
  static const Color amber = Color(0xFFB45309);

  /// Overdue, emergency and delete only.
  static const Color red = Color(0xFFB91C1C);

  static const Color white = Color(0xFFFFFFFF);

  /// Light coral circle behind the reminders art (prototype screen 2).
  static const Color lightCoral = Color(0xFFFFF1F2);

  /// Inactive page dots.
  static const Color dotGray = Color(0xFFD1D5DB);

  /// Form field labels.
  static const Color fieldLabel = Color(0xFF374151);

  /// Round Back button background, light dividers.
  static const Color buttonGray = Color(0xFFF3F4F6);

  /// Divider lines ("or").
  static const Color divider = Color(0xFFE5E7EB);

  /// Sex toggle, selected (Joshua, Nov 17; a prototype difference).
  /// Text and icon on their background: ≥ 4.5:1.
  static const Color maleTint = Color(0xFFDBEAFE);
  static const Color maleText = Color(0xFF1D4ED8);
  static const Color femaleTint = Color(0xFFFCE7F3);
  static const Color femaleText = Color(0xFFBE185D);

  /// Google sign-in button, Light theme (Google branding guidelines).
  static const Color googleStroke = Color(0xFF747775);
  static const Color googleText = Color(0xFF1F1F1F);
}
