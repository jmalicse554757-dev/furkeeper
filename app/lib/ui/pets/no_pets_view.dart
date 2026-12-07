import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/utils/buddy_mood.dart';

/// "No pets yet" (screen 17, prototype v2 page 19): Mochi on a dashed line,
/// the invite text, "Add a pet" and the care guide link. A state inside
/// Home and My pets, so it has no route. The greeting is Home's (3E).
class NoPetsView extends StatelessWidget {
  const NoPetsView({
    super.key,
    required this.onAddPet,
    required this.onOpenGuide,
  });

  final VoidCallback onAddPet;
  final VoidCallback onOpenGuide;

  /// P1: names the user's Buddy; "None" → neutral words.
  static String title(String? buddy) => BuddyChoice.words(
    buddy,
    (n) => '$n is waiting for a friend',
    none: 'No pets yet',
  );
  static const String body =
      "Add your first pet and we'll keep track of vaccines, deworming and "
      'vet visits for you.';
  static const String addLabel = 'Add a pet';
  static const String guideLabel = 'New to pets? Read the care guide';

  @override
  Widget build(BuildContext context) {
    // Home and My pets already scroll it. Shown on its own with a fixed
    // height (big text, small phone), it scrolls itself (AUDIT M2).
    return LayoutBuilder(
      builder: (context, constraints) {
        final Widget content = _content(context);
        return constraints.hasBoundedHeight
            ? SingleChildScrollView(child: content)
            : content;
      },
    );
  }

  Widget _content(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Mochi still for now; walking along the line comes in M8.
        const Align(
          alignment: Alignment(-0.3, 0),
          child: BuddyImage(height: 96),
        ),
        const SizedBox(height: AppSpacing.s8),
        const ExcludeSemantics(
          child: CustomPaint(
            size: Size(double.infinity, 2),
            painter: DashedLinePainter(),
          ),
        ),
        const SizedBox(height: AppSpacing.s24),
        Semantics(
          header: true,
          child: Text(
            title(BuddyScope.of(context)),
            textAlign: TextAlign.center,
            style: AppTextStyles.headline.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 12),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 300),
            child: Text(
              body,
              textAlign: TextAlign.center,
              style: AppTextStyles.body.copyWith(
                fontSize: 15,
                color: AppColors.gray,
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.s32),
        Center(
          child: SizedBox(
            height: 56,
            child: FilledButton.icon(
              onPressed: onAddPet,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 28),
              ),
              icon: const Icon(Icons.add_rounded),
              label: const Text(addLabel),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.s24),
        Center(
          child: TextButton(
            onPressed: onOpenGuide,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.teal700,
              minimumSize: const Size(
                AppSpacing.minTouchTarget,
                AppSpacing.minTouchTarget,
              ),
              textStyle: AppTextStyles.body.copyWith(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                decoration: TextDecoration.underline,
                decorationColor: AppColors.teal700,
              ),
            ),
            child: const Text(guideLabel),
          ),
        ),
      ],
    );
  }
}

/// The 2 px #E5E7EB dashed line Mochi stands on.
class DashedLinePainter extends CustomPainter {
  const DashedLinePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = AppColors.divider
      ..strokeWidth = 2;
    const double dash = 6;
    const double gap = 5;
    final double y = size.height / 2;
    for (double x = 0; x < size.width; x += dash + gap) {
      canvas.drawLine(Offset(x, y), Offset(x + dash, y), paint);
    }
  }

  @override
  bool shouldRepaint(DashedLinePainter oldDelegate) => false;
}
