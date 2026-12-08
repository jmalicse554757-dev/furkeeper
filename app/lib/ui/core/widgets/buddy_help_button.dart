import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/ui/buddy/buddy_help_sheet.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/utils/buddy_help.dart';
import 'package:furkeeper/utils/buddy_mood.dart';

/// D6: the small Buddy help button in a main tab's top bar (Home, Pets,
/// Vets, Profile): a 40 px circle in a 48 px tap area. Shows the Buddy's
/// face, or a "?" when the Buddy is hidden (None, BR-27).
class BuddyHelpButton extends StatelessWidget {
  const BuddyHelpButton({super.key, required this.screen, this.onDark = false});

  static const String label = 'Help';

  final HelpScreen screen;

  /// On the teal Profile band.
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final bool hidden = BuddyChoice.isHidden(BuddyScope.of(context));
    void open() => showBuddyHelp(context, screen);
    return Semantics(
      button: true,
      label: label,
      onTap: open,
      excludeSemantics: true,
      child: InkResponse(
        onTap: open,
        radius: AppSpacing.minTouchTarget / 2,
        child: SizedBox.square(
          dimension: AppSpacing.minTouchTarget,
          child: Center(
            child: Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: onDark
                    ? AppColors.white.withValues(alpha: 0.16)
                    : AppColors.veryLightTeal,
                shape: BoxShape.circle,
              ),
              child: hidden
                  ? Icon(
                      Icons.help_outline_rounded,
                      size: 22,
                      color: onDark ? AppColors.white : AppColors.teal,
                    )
                  : const BuddyImage(height: 30),
            ),
          ),
        ),
      ),
    );
  }
}
