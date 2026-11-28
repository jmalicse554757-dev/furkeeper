import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/utils/buddy_mood.dart';

class FeedbackFaceCard extends StatelessWidget {
  const FeedbackFaceCard({
    super.key,
    required this.rating,
    required this.label,
    required this.state,
    required this.worried,
    required this.selected,
    required this.onTap,
  });
  final int rating;
  final String label;
  final BuddyState state;
  final bool worried;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    inMutuallyExclusiveGroup: true,
    label: '$rating out of 5, $label',
    onTap: onTap,
    excludeSemantics: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        constraints: const BoxConstraints(minHeight: 92),
        margin: const EdgeInsets.only(right: 4),
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        decoration: BoxDecoration(
          color: selected ? AppColors.veryLightTeal : AppColors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? AppColors.teal700 : AppColors.divider,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            BuddyImage(height: 42, state: state, worried: worried),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              style: AppTextStyles.caption.copyWith(
                fontSize: 10,
                color: AppColors.ink,
              ),
            ),
            if (rating == 5)
              const Icon(Icons.favorite, size: 12, color: AppColors.coral),
          ],
        ),
      ),
    ),
  );
}
