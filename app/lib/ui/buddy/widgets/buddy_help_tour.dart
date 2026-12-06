import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';

/// A presentational step of the Buddy's four-part quick tour.
class BuddyHelpTour extends StatelessWidget {
  const BuddyHelpTour({
    super.key,
    required this.step,
    required this.text,
    required this.ringLeft,
    required this.nextLabel,
    required this.skipLabel,
    required this.gotItLabel,
    required this.onNext,
    required this.onSkip,
    required this.onGotIt,
  }) : assert(step >= 0 && step < 4);

  final int step;
  final String text;
  final String nextLabel;
  final String skipLabel;
  final String gotItLabel;

  /// Horizontal offset of the highlighted +, ? or flag button, in logical px.
  final double ringLeft;

  final VoidCallback onNext;
  final VoidCallback onSkip;
  final VoidCallback onGotIt;

  @override
  Widget build(BuildContext context) {
    final bool lastStep = step == 3;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          key: const Key('buddyHelpTourCard'),
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(15, 13, 15, 8),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(18),
            boxShadow: const [
              BoxShadow(
                color: Color(0x1F112427),
                blurRadius: 24,
                offset: Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(
                  text,
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (!lastStep)
                    TextButton(
                      onPressed: onSkip,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        foregroundColor: AppColors.gray,
                        textStyle: AppTextStyles.bodySmall.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      child: Text(skipLabel),
                    ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: lastStep ? onGotIt : onNext,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      backgroundColor: AppColors.teal700,
                      foregroundColor: AppColors.white,
                      textStyle: AppTextStyles.bodySmall.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      shape: const StadiumBorder(),
                    ),
                    child: Text(lastStep ? gotItLabel : nextLabel),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (!lastStep)
          Positioned(
            key: const Key('buddyHelpRingPositioned'),
            left: ringLeft,
            bottom: -52,
            child: IgnorePointer(
              child: Container(
                key: const Key('buddyHelpTourRing'),
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.teal, width: 2),
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
