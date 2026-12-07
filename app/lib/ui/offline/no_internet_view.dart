import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/repositories/sync/pending_writes.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/ui/core/widgets/primary_button.dart';
import 'package:furkeeper/ui/core/widgets/secondary_button.dart';
import 'package:furkeeper/utils/buddy_mood.dart';

/// No internet (screen 29, prototype v2, M11): worried Mochi, the changes
/// waiting to sync (BR-38), Try again, and (when signed in) a way to the
/// clinics saved on this phone. A state shown inside another screen, so it
/// has no route.
class NoInternetView extends StatelessWidget {
  const NoInternetView({super.key, required this.onTryAgain, this.onClinics});

  final VoidCallback onTryAgain;

  /// "Emergency? See saved clinics" (hidden when null, e.g. before sign-in).
  final VoidCallback? onClinics;

  static const String title = "You're offline";

  /// P1: names the user's Buddy; "None" → neutral words.
  static String text(String? buddy) => BuddyChoice.words(
    buddy,
    (n) =>
        "$n is trying to fix it. Don't worry, your changes are saved on this "
        'phone and will sync later.',
    none:
        "We're trying to fix it. Don't worry, your changes are saved on this "
        'phone and will sync later.',
  );
  static const String tryAgain = 'Try again';
  static const String clinics = 'Emergency? See saved clinics';

  @override
  Widget build(BuildContext context) {
    List<PendingWrite> waiting;
    try {
      waiting = context.watch<PendingWrites>().waiting;
    } on ProviderNotFoundException {
      waiting = const []; // shown outside the app (dev gallery, tests)
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.gutter,
        AppSpacing.s48,
        AppSpacing.gutter,
        AppSpacing.s32,
      ),
      children: [
        const Center(
          // BR-27: hidden when the user chose "None" (BuddyScope).
          child: BuddyImage(height: 150, worried: true),
        ),
        const SizedBox(height: AppSpacing.s24),
        Semantics(
          header: true,
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: AppTextStyles.display.copyWith(fontSize: 28),
          ),
        ),
        const SizedBox(height: AppSpacing.s8),
        Text(
          text(BuddyScope.of(context)),
          textAlign: TextAlign.center,
          style: AppTextStyles.body.copyWith(color: AppColors.gray),
        ),
        if (waiting.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.s32),
          Text(
            'WAITING TO SYNC (${waiting.length})',
            style: AppTextStyles.caption.copyWith(
              color: AppColors.gray,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
            ),
          ),
          for (final PendingWrite w in waiting)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  Expanded(child: Text(w.label, style: AppTextStyles.title)),
                  Text(
                    'Saved on phone',
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.amber,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
        ],
        const SizedBox(height: AppSpacing.s32),
        PrimaryButton(label: tryAgain, onPressed: onTryAgain),
        if (onClinics != null) ...[
          const SizedBox(height: AppSpacing.s16),
          SecondaryButton(label: clinics, onPressed: onClinics),
        ],
      ],
    );
  }
}
