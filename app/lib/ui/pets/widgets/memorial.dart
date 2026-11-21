import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/pet.dart';

// The memorial look (BR-10): My pets section heading and the banner.

/// "In loving memory" above the memorial pets (BR-10): a small coral heart,
/// 15/700 secondary text. The list adds the gap above it.
class MemorialHeading extends StatelessWidget {
  const MemorialHeading({super.key});

  static const String text = 'In loving memory';

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Row(
        children: [
          const ExcludeSemantics(
            child: Icon(
              Icons.favorite_rounded,
              size: 16,
              color: AppColors.coral,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            text,
            style: AppTextStyles.body.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.gray,
            ),
          ),
        ],
      ),
    );
  }
}

/// The memorial banner under the name (BR-10): coral heart, "In loving
/// memory of {name}" and, with a birthday, "{born} – {memorial year}".
class MemorialBanner extends StatelessWidget {
  const MemorialBanner({super.key, required this.pet});

  final Pet pet;

  /// "2019 – 2026"; null without a birthday. The memorial year comes from
  /// passedAwayAt (now, while that server time is still pending).
  static String? years(Pet pet) {
    final DateTime? born = pet.birthday;
    if (born == null) return null;
    final int memorial = (pet.passedAwayAt ?? DateTime.now()).year;
    return '${born.year} – $memorial';
  }

  @override
  Widget build(BuildContext context) {
    final String? span = years(pet);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.buttonGray,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const ExcludeSemantics(
            child: Icon(
              Icons.favorite_rounded,
              size: 18,
              color: AppColors.coral,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'In loving memory of ${pet.name}',
                  style: AppTextStyles.bodySmall.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.fieldLabel,
                  ),
                ),
                if (span != null)
                  Text(
                    span,
                    style: AppTextStyles.bodySmall.copyWith(
                      fontSize: 13,
                      color: AppColors.gray,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
