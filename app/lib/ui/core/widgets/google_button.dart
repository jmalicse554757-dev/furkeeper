import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/ui/core/widgets/app_assets.dart';

/// "Continue with Google", following Google's sign-in branding guidelines
/// (Light theme): white fill, 1 px #747775 border, #1F1F1F text, and the
/// official G at its fixed 20 dp size on white. Font stays Plus Jakarta Sans
/// (Decisions Log 2026-11-13).
class GoogleButton extends StatelessWidget {
  const GoogleButton({super.key, required this.onPressed, this.busy = false});

  static const String label = 'Continue with Google';

  final VoidCallback? onPressed;

  /// Shows a spinner in place of the G and ignores taps.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        onPressed: busy ? null : onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: AppColors.white,
          disabledBackgroundColor: AppColors.white,
          foregroundColor: AppColors.googleText,
          disabledForegroundColor: AppColors.googleText,
          minimumSize: const Size(
            AppSpacing.minTouchTarget,
            AppSpacing.buttonHeight,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          side: const BorderSide(color: AppColors.googleStroke),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: AppTextStyles.body.copyWith(fontWeight: FontWeight.w600),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (busy)
              const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: AppColors.googleStroke,
                ),
              )
            else
              const GoogleMark(),
            const SizedBox(width: 10),
            const Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
          ],
        ),
      ),
    );
  }
}

/// Google's official G: the centre 20×20 dp of the 40×40 dp Light tile,
/// shown through a clip so the file stays byte-for-byte as Google ships it.
class GoogleMark extends StatelessWidget {
  const GoogleMark({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 20,
      child: ClipRect(
        child: OverflowBox(
          minWidth: 40,
          maxWidth: 40,
          minHeight: 40,
          maxHeight: 40,
          child: Image.asset(
            AppAssets.googleG,
            width: 40,
            height: 40,
            excludeFromSemantics: true,
          ),
        ),
      ),
    );
  }
}
