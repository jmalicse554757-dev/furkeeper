import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_radius.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';

/// The FurKeeper Material 3 theme. Light only for now.
abstract final class AppTheme {
  static const Size _buttonMinimumSize = Size(
    AppSpacing.s48,
    AppSpacing.buttonHeight,
  );

  static const EdgeInsets _buttonPadding = EdgeInsets.symmetric(
    horizontal: AppSpacing.s24,
  );

  static ThemeData get light {
    // A plain seed shifts the hues, so the brand colors are pinned on top.
    final ColorScheme colorScheme =
        ColorScheme.fromSeed(seedColor: AppColors.teal).copyWith(
          primary: AppColors.teal700,
          onPrimary: AppColors.white,
          primaryContainer: AppColors.veryLightTeal,
          onPrimaryContainer: AppColors.teal900,
          secondary: AppColors.teal,
          onSecondary: AppColors.white,
          tertiary: AppColors.coral,
          onTertiary: AppColors.ink,
          error: AppColors.red,
          onError: AppColors.white,
          surface: AppColors.white,
          onSurface: AppColors.ink,
          onSurfaceVariant: AppColors.gray,
          surfaceTint: Colors.transparent,
          outline: AppColors.gray,
        );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      fontFamily: AppTextStyles.fontFamily,
      textTheme: AppTextStyles.textTheme,
      scaffoldBackgroundColor: AppColors.white,
      iconTheme: const IconThemeData(color: AppColors.teal),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.white,
        foregroundColor: AppColors.ink,
        titleTextStyle: AppTextStyles.title,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.white,
        indicatorColor: AppColors.veryLightTeal,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? AppColors.teal
                : AppColors.gray,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => AppTextStyles.caption.copyWith(
            color: states.contains(WidgetState.selected)
                ? AppColors.teal
                : AppColors.gray,
          ),
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.cardGray,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.cardMedium),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: _buttonMinimumSize,
          padding: _buttonPadding,
          shape: const StadiumBorder(),
          textStyle: AppTextStyles.button,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: _buttonMinimumSize,
          padding: _buttonPadding,
          shape: const StadiumBorder(),
          textStyle: AppTextStyles.button,
        ).copyWith(side: WidgetStateProperty.resolveWith(_outlineFor)),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.teal700,
          minimumSize: const Size(
            AppSpacing.minTouchTarget,
            AppSpacing.minTouchTarget,
          ),
          textStyle: AppTextStyles.button,
        ),
      ),
    );
  }

  static BorderSide _outlineFor(Set<WidgetState> states) {
    final Color color = states.contains(WidgetState.disabled)
        ? AppColors.gray.withValues(alpha: 0.4)
        : AppColors.teal700;
    return BorderSide(color: color, width: 1.5);
  }
}
