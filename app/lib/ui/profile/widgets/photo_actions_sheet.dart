import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_radius.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';

/// What a photo tap chose: a new photo, or removing the saved one.
enum PhotoAction { camera, gallery, remove }

/// Take photo / Choose from gallery (and Remove photo when there is one).
/// Null = the sheet was closed.
Future<PhotoAction?> showPhotoActionsSheet(
  BuildContext context, {
  required bool hasPhoto,
}) {
  return showModalBottomSheet<PhotoAction>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppColors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppRadius.cardLarge),
      ),
    ),
    builder: (context) => SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (PhotoAction action, String label, IconData icon)
              in const [
                (PhotoAction.camera, 'Take photo', Icons.photo_camera_outlined),
                (
                  PhotoAction.gallery,
                  'Choose from gallery',
                  Icons.photo_library_outlined,
                ),
              ])
            _Action(
              label: label,
              icon: icon,
              onTap: () => Navigator.of(context).pop(action),
            ),
          if (hasPhoto)
            _Action(
              label: 'Remove photo',
              icon: Icons.delete_outline,
              color: AppColors.red,
              onTap: () => Navigator.of(context).pop(PhotoAction.remove),
            ),
          const SizedBox(height: AppSpacing.s8),
        ],
      ),
    ),
  );
}

class _Action extends StatelessWidget {
  const _Action({
    required this.label,
    required this.icon,
    required this.onTap,
    this.color = AppColors.ink,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      minVerticalPadding: 14,
      leading: Icon(icon, color: color),
      title: Text(
        label,
        style: AppTextStyles.body.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
      onTap: onTap,
    );
  }
}
