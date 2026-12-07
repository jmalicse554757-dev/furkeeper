import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/utils/buddy_mood.dart';

/// A simple preview picker. Choosing a Buddy only calls the supplied callback.
class BuddyPicker extends StatelessWidget {
  const BuddyPicker({
    super.key,
    required this.buddies,
    required this.selectedId,
    required this.onSelected,
  });

  final List<BuddyProfile> buddies;
  final String selectedId;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 104,
    child: ListView.separated(
      key: const Key('buddyPicker'),
      scrollDirection: Axis.horizontal,
      itemCount: buddies.length,
      separatorBuilder: (context, index) => const SizedBox(width: 8),
      itemBuilder: (context, index) {
        final BuddyProfile buddy = buddies[index];
        final bool selected = buddy.id == selectedId;
        return Semantics(
          button: true,
          selected: selected,
          inMutuallyExclusiveGroup: true,
          enabled: true,
          label: buddy.name,
          onTap: () => onSelected(buddy.id),
          child: ExcludeSemantics(
            child: Material(
              color: selected ? AppColors.veryLightTeal : AppColors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: selected ? AppColors.teal700 : AppColors.divider,
                  width: selected ? 2 : 1,
                ),
              ),
              child: InkWell(
                key: Key('buddyPreview-${buddy.id}'),
                borderRadius: BorderRadius.circular(18),
                onTap: () => onSelected(buddy.id),
                child: SizedBox(
                  width: 76,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      BuddyImage(height: 52, brand: true, buddy: buddy.id),
                      const SizedBox(height: 2),
                      Text(
                        buddy.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.caption.copyWith(
                          color: AppColors.ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}
