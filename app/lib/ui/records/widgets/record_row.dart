import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/utils/care_status.dart';

/// The dot color of a status: red overdue, amber due soon, green up to
/// date, gray otherwise (prototype v2 page 8).
Color statusDotColor(CareStatus? status) => switch (status) {
  CareStatus.overdue => const Color(0xFFDC2626),
  CareStatus.dueSoon => const Color(0xFFF59E0B),
  CareStatus.upcoming => const Color(0xFF16A34A),
  _ => AppColors.dotGray,
};

/// The subtitle color: red overdue, amber due soon, gray otherwise.
Color statusTextColor(CareStatus? status) => switch (status) {
  CareStatus.overdue => AppColors.red,
  CareStatus.dueSoon => AppColors.amber,
  _ => AppColors.gray,
};

/// A Pet details record row: status dot, title, colored subtitle, chevron.
class RecordRow extends StatelessWidget {
  const RecordRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.status,
    required this.onTap,
    this.trailing,
  });

  final String title;
  final String subtitle;
  final CareStatus? status;
  final VoidCallback onTap;

  /// Right-side text (e.g. "12.5 kg"), before the chevron.
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final String? right = trailing;
    return Semantics(
      button: true,
      label: [title, subtitle, ?right].join(', '),
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 72),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.divider)),
          ),
          child: Row(
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: statusDotColor(status),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: AppSpacing.s16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.title.copyWith(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: AppTextStyles.body.copyWith(
                        fontSize: 15,
                        color: statusTextColor(status),
                      ),
                    ),
                  ],
                ),
              ),
              if (right != null) ...[
                const SizedBox(width: AppSpacing.s8),
                Text(
                  right,
                  style: AppTextStyles.body.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              const SizedBox(width: AppSpacing.s8),
              const Icon(Icons.chevron_right_rounded, color: AppColors.gray),
            ],
          ),
        ),
      ),
    );
  }
}
