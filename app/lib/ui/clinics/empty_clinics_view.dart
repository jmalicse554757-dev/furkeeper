import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/ui/core/widgets/app_background.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/ui/core/widgets/primary_button.dart';
import 'package:furkeeper/ui/core/widgets/secondary_button.dart';
import 'package:furkeeper/utils/buddy_mood.dart';

/// No clinics found (screen 18, prototype v2 page 20): Mochi with a
/// magnifier, the reason, Clear filters, "Search Google Maps for '…'" (M8)
/// and "Know a clinic? Suggest it".
/// [compact] = inside the Vet map list sheet (no page background).
class EmptyClinicsView extends StatelessWidget {
  const EmptyClinicsView({
    super.key,
    this.text = defaultText,
    this.onClearFilters,
    this.onSuggest,
    this.googleQuery,
    this.onSearchGoogle,
    this.compact = false,
  });

  /// P1: names the user's Buddy; "None" → neutral words.
  static String title(String? buddy) => BuddyChoice.words(
    buddy,
    (n) => "$n couldn't sniff one out",
    none: 'No clinics found',
  );
  static const String defaultText =
      'No clinic near you matches these filters yet. Try removing a filter.';
  static const String suggestLabel = 'Know a clinic? Suggest it';

  /// "Search Google Maps for 'Bark Clinic'" (M8; long text is shortened).
  static String googleLabel(String query) {
    final String q = query.characters.length > 40
        ? '${query.characters.take(39)}…'
        : query;
    return "Search Google Maps for '$q'";
  }

  final String text;
  final VoidCallback? onClearFilters;
  final VoidCallback? onSuggest;

  /// With [onSearchGoogle]: shows "Search Google Maps for '…'" (M8).
  final String? googleQuery;
  final VoidCallback? onSearchGoogle;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final Widget body = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 0 : AppSpacing.gutter,
        vertical: AppSpacing.s16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: compact ? 140 : 220,
              height: compact ? 140 : 220,
              decoration: const BoxDecoration(
                color: AppColors.buttonGray,
                shape: BoxShape.circle,
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  BuddyImage(height: compact ? 80 : 120),
                  const Positioned(
                    right: 24,
                    bottom: 24,
                    child: ExcludeSemantics(
                      child: Icon(
                        Icons.search_rounded,
                        size: 40,
                        color: AppColors.teal,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.s24),
          Semantics(
            header: true,
            child: Text(
              title(BuddyScope.of(context)),
              textAlign: TextAlign.center,
              style: AppTextStyles.headline.copyWith(fontSize: 24),
            ),
          ),
          const SizedBox(height: AppSpacing.s8),
          Text(
            text,
            textAlign: TextAlign.center,
            style: AppTextStyles.body.copyWith(color: AppColors.gray),
          ),
          if (onClearFilters != null) ...[
            const SizedBox(height: AppSpacing.s24),
            SizedBox(
              height: 52,
              child: PrimaryButton(
                label: 'Clear filters',
                onPressed: onClearFilters,
              ),
            ),
          ],
          if (googleQuery != null && onSearchGoogle != null) ...[
            const SizedBox(height: AppSpacing.s8),
            SecondaryButton(
              label: googleLabel(googleQuery!),
              icon: Icons.open_in_new_rounded,
              onPressed: onSearchGoogle,
            ),
          ],
          if (onSuggest != null)
            TextButton(
              onPressed: onSuggest,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.teal700,
                minimumSize: const Size.fromHeight(AppSpacing.minTouchTarget),
                textStyle: AppTextStyles.body.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: const Text(suggestLabel),
            ),
        ],
      ),
    );
    if (compact) return body;
    return AppBackground(
      child: Center(child: SingleChildScrollView(child: body)),
    );
  }
}
