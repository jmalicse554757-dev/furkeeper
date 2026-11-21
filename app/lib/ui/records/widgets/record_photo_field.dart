import 'dart:io';

import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';

/// "Snap the vet booklet" (prototype v2 page 10): a dashed button, then the
/// picked photos (up to 3, BR-16) with a remove button each.
class RecordPhotoField extends StatelessWidget {
  const RecordPhotoField({
    super.key,
    required this.photos,
    required this.canAdd,
    required this.onAdd,
    required this.onRemove,
  });

  static const String addLabel = 'Snap the vet booklet';
  static const String help = 'Up to 3 photos, saved on this phone.';

  final List<File> photos;
  final bool canAdd;
  final VoidCallback onAdd;
  final ValueChanged<int> onRemove;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (photos.isNotEmpty) ...[
          Wrap(
            spacing: AppSpacing.s8,
            runSpacing: AppSpacing.s8,
            children: [
              for (int i = 0; i < photos.length; i++)
                _Thumb(
                  file: photos[i],
                  number: i + 1,
                  onRemove: () => onRemove(i),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.s16),
        ],
        if (canAdd)
          DashedButton(
            icon: Icons.photo_camera_outlined,
            label: addLabel,
            onPressed: onAdd,
          ),
        const SizedBox(height: AppSpacing.s8),
        Text(
          help,
          style: AppTextStyles.caption.copyWith(color: AppColors.gray),
        ),
      ],
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({
    required this.file,
    required this.number,
    required this.onRemove,
  });

  final File file;
  final int number;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 88,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Semantics(
              image: true,
              label: 'Photo $number',
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.file(
                  file,
                  fit: BoxFit.cover,
                  cacheWidth: 264,
                  errorBuilder: (_, _, _) =>
                      const ColoredBox(color: AppColors.cardGray),
                ),
              ),
            ),
          ),
          Positioned(
            top: -6,
            right: -6,
            child: IconButton(
              tooltip: 'Remove photo $number',
              onPressed: onRemove,
              icon: const CircleAvatar(
                radius: 12,
                backgroundColor: AppColors.ink,
                child: Icon(Icons.close_rounded, size: 16, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A 64 px button with a dashed gray outline (prototype v2 page 10).
class DashedButton extends StatelessWidget {
  const DashedButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      onTap: onPressed,
      excludeSemantics: true,
      child: CustomPaint(
        foregroundPainter: const _DashedBorderPainter(),
        child: Material(
          color: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: SizedBox(
              height: 64,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: AppColors.ink, size: 22),
                  const SizedBox(width: AppSpacing.s16),
                  Flexible(
                    child: Text(
                      label,
                      style: AppTextStyles.body.copyWith(
                        fontWeight: FontWeight.w600,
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

class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = AppColors.dotGray
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final Path border = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(18),
        ).deflate(0.75),
      );
    for (final metric in border.computeMetrics()) {
      double distance = 0;
      while (distance < metric.length) {
        canvas.drawPath(metric.extractPath(distance, distance + 6), paint);
        distance += 10;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) => false;
}
