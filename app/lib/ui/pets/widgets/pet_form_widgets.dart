import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/sex.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/ui/core/widgets/form_widgets.dart';

// Pet-only parts of the Add pet / Edit pet form (prototype 5).

/// The Sex toggle (prototype layout; colors are a prototype difference,
/// Nov 17): the selected pill is blue for Male, pink for Female.
SegmentStyle sexStyle(Sex sex) => switch (sex) {
  Sex.male => const SegmentStyle(
    selectedBackground: AppColors.maleTint,
    selectedForeground: AppColors.maleText,
  ),
  Sex.female => const SegmentStyle(
    selectedBackground: AppColors.femaleTint,
    selectedForeground: AppColors.femaleText,
  ),
};

/// The pet photo circle (80 px, gray, camera icon) or the photo itself.
class PhotoCircle extends StatelessWidget {
  const PhotoCircle({
    super.key,
    required this.image,
    required this.onTap,
    this.size = 80,
  });

  /// Null shows the camera icon.
  final ImageProvider? image;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ImageProvider? photo = image;
    return Semantics(
      button: true,
      label: photo == null ? 'Add pet photo' : 'Change pet photo',
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: AppColors.cardGray,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox.square(
            dimension: size,
            child: photo == null
                ? const Icon(
                    Icons.photo_camera_outlined,
                    size: 28,
                    color: AppColors.gray,
                  )
                : Image(image: photo, fit: BoxFit.cover),
          ),
        ),
      ),
    );
  }
}

/// Mochi (still, 36×46, decorative) with a speech bubble.
class MochiBubble extends StatelessWidget {
  const MochiBubble(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        const SizedBox(width: 36, child: BuddyImage(height: 46)),
        const SizedBox(width: AppSpacing.s8),
        Flexible(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: const BoxDecoration(
              color: AppColors.cardGray,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(14),
                topRight: Radius.circular(14),
                bottomRight: Radius.circular(14),
                bottomLeft: Radius.circular(4),
              ),
            ),
            child: Text(
              text,
              style: AppTextStyles.bodySmall.copyWith(
                fontWeight: FontWeight.w600,
                color: AppColors.fieldLabel,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
