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
    this.count = 0,
  });

  /// A small coral dot at the top right (unread, M5).
  final bool dot;

  /// B8: an unread count badge at the top right ("9+" max). Takes the place
  /// of [dot] when above 0; the badge text and the TalkBack label use it.
  final int count;

  final String label;
  final IconData icon;
  final Color background;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool showCount = count > 0;
    final String semanticsLabel = showCount
        ? '$label, $count unread'
        : dot
        ? '$label, new'
        : label;
    return Semantics(
      button: true,
      label: semanticsLabel,
      onTap: onTap,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: AppSpacing.minTouchTarget / 2,
        child: SizedBox.square(
          dimension: AppSpacing.minTouchTarget,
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
                  if (showCount)
                    Positioned(top: -4, right: -4, child: _CountBadge(count))
                  else if (dot)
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

/// B8: the coral unread-count pill, "9+" above 9. Text scaling is clamped so
/// it stays inside the 40 px circle at 200% (the count is in the semantics).
class _CountBadge extends StatelessWidget {
  const _CountBadge(this.count);

  final int count;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        constraints: const BoxConstraints(minWidth: 16),
        height: 16,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: AppColors.coral,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.white, width: 1.5),
        ),
        alignment: Alignment.center,
        child: Text(
          count > 9 ? '9+' : '$count',
          textScaler: const TextScaler.linear(1),
          style: const TextStyle(
            color: AppColors.white,
            fontSize: 10,
            height: 1,
            fontWeight: FontWeight.w800,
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
          height: AppSpacing.minTouchTarget,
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
