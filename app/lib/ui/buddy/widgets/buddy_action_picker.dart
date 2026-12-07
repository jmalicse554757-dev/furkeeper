import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';

/// One label/value pair supplied by the caller (usually the Playground VM).
class BuddyActionOption<T> {
  const BuddyActionOption({required this.value, required this.label});

  final T value;
  final String label;
}

/// Displays eight ordered Playground actions without owning app state.
class BuddyActionPicker<T> extends StatelessWidget {
  const BuddyActionPicker({
    super.key,
    required this.actions,
    required this.selected,
    required this.onSelected,
  }) : assert(actions.length == 8);

  final List<BuddyActionOption<T>> actions;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) => GridView.count(
    key: const Key('buddyActionPicker'),
    crossAxisCount: 4,
    crossAxisSpacing: 8,
    mainAxisSpacing: 8,
    mainAxisExtent: 48,
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    children: [
      for (final (int index, BuddyActionOption<T> option) in actions.indexed)
        _BuddyActionButton<T>(
          index: index,
          option: option,
          selected: option.value == selected,
          onTap: () => onSelected(option.value),
        ),
    ],
  );
}

class _BuddyActionButton<T> extends StatelessWidget {
  const _BuddyActionButton({
    required this.index,
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final int index;
  final BuddyActionOption<T> option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: option.label,
    onTap: onTap,
    child: ExcludeSemantics(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key('buddyAction-$index'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Ink(
            decoration: BoxDecoration(
              color: selected ? AppColors.veryLightTeal : AppColors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? AppColors.teal700 : AppColors.divider,
                width: 2,
              ),
            ),
            child: Center(
              child: Text(
                option.label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.caption.copyWith(
                  color: AppColors.ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
