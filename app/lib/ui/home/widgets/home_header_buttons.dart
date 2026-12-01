import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';

// Home header buttons (prototype v2 page 6).

/// A 40 px round header button with a 48 px tap area.
class HeaderCircleButton extends StatelessWidget {
  const HeaderCircleButton({
    super.key,
    required this.label,
    required this.icon,
    required this.background,
    required this.color,
    required this.onTap,
    this.dot = false,
  });

  /// A small coral dot at the top right (unread, M5).
  final bool dot;

  final String label;
  final IconData icon;
  final Color background;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: dot ? '$label, new' : label,
      onTap: onTap,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: AppSpacing.a11yTouchTarget / 2,
        child: SizedBox.square(
          dimension: AppSpacing.a11yTouchTarget,
          child: Center(
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: background,
                shape: BoxShape.circle,
              ),
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  Icon(icon, size: 20, color: color),
                  if (dot)
                    Positioned(
                      top: 6,
                      right: 7,
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: AppColors.coral,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.white,
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The SOS pill → the vet map (emergency vets come in M6).
class SosPill extends StatelessWidget {
  const SosPill({super.key, this.height = 40});

  final double height;

  @override
  Widget build(BuildContext context) {
    // BR-22: Open 24/7 on, verified first, by distance.
    void open() =>
        context.goNamed(AppRouteNames.vets, queryParameters: {'sos': '1'});
    return Semantics(
      button: true,
      label: 'SOS, find a vet',
      onTap: open,
      excludeSemantics: true,
      child: InkWell(
        onTap: open,
        borderRadius: BorderRadius.circular(height / 2),
        child: SizedBox(
          height: AppSpacing.a11yTouchTarget,
          child: Center(
            child: Container(
              height: height,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(height / 2),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: AppColors.red,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'SOS',
                    style: AppTextStyles.bodySmall.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppColors.red,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
