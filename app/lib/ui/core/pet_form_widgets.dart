import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/sex.dart';
import 'package:furkeeper/ui/core/buddy_image.dart';
import 'package:furkeeper/utils/date_text.dart';

// Building blocks of the Add pet / Edit pet form (prototype 5). Visual
// sizes follow the prototype; every tap target is at least 44 px.

/// A field label (like AppTextField's): 14/600, #374151.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: AppTextStyles.bodySmall.copyWith(
        color: AppColors.fieldLabel,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

/// Single-choice pills (the species chips): 38 px tall, selected = Teal 700
/// fill with white text (4.5:1), others gray. Tapping the selected one
/// keeps it selected.
class ChoicePills<T> extends StatelessWidget {
  const ChoicePills({
    super.key,
    required this.options,
    required this.labelOf,
    required this.selected,
    required this.onSelected,
  });

  final List<T> options;
  final String Function(T option) labelOf;
  final T? selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.s8,
      children: [
        for (final T option in options)
          _Pill(
            label: labelOf(option),
            selected: option == selected,
            onTap: () => onSelected(option),
          ),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(19),
        // 44 px tap area around the 38 px pill.
        child: SizedBox(
          height: AppSpacing.minTouchTarget,
          child: Center(
            // widthFactor 1: as wide as the pill, not the whole row.
            widthFactor: 1,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
              decoration: BoxDecoration(
                color: selected ? AppColors.teal700 : AppColors.cardGray,
                borderRadius: BorderRadius.circular(19),
              ),
              // No `alignment` here: it would make the pill fill the row.
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  style: AppTextStyles.bodySmall.copyWith(
                    fontWeight: FontWeight.w600,
                    color: selected ? AppColors.white : AppColors.ink,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Two or more options in one 52 px gray track; the selected one is a white
/// pill. Optional: tapping the selected option clears it.
class SegmentedToggle<T> extends StatelessWidget {
  const SegmentedToggle({
    super.key,
    required this.options,
    required this.labelOf,
    required this.selected,
    required this.onChanged,
    this.styleOf,
  });

  final List<T> options;
  final String Function(T option) labelOf;
  final T? selected;

  /// Null = cleared.
  final ValueChanged<T?> onChanged;

  /// Optional icon + tint per option (the Sex toggle). Without it the
  /// selected option is a white pill with a shadow.
  final SegmentStyle Function(T option)? styleOf;

  Widget _segment(T option) {
    final bool isSelected = option == selected;
    final SegmentStyle? style = styleOf?.call(option);
    final Color background = !isSelected
        ? Colors.transparent
        : style?.selectedBackground ?? AppColors.white;
    final Color foreground = !isSelected
        ? AppColors.gray
        : style?.selectedForeground ?? AppColors.ink;
    final IconData? icon = style?.icon;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(10),
        // A tinted pill needs no shadow; the plain white one does.
        boxShadow: isSelected && style == null
            ? const [
                BoxShadow(
                  color: Color(0x14000000),
                  blurRadius: 4,
                  offset: Offset(0, 1),
                ),
              ]
            : null,
      ),
      alignment: Alignment.center,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            // The label already says Male / Female.
            ExcludeSemantics(child: Icon(icon, size: 18, color: foreground)),
            const SizedBox(width: 6),
          ],
          Text(
            labelOf(option),
            style: AppTextStyles.bodySmall.copyWith(
              fontWeight: FontWeight.w600,
              color: foreground,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: AppSpacing.buttonHeight,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.cardGray,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (final T option in options)
            Expanded(
              child: Semantics(
                button: true,
                selected: option == selected,
                inMutuallyExclusiveGroup: true,
                label: labelOf(option),
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(option == selected ? null : option),
                  child: _segment(option),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// How one [SegmentedToggle] option looks when selected.
class SegmentStyle {
  const SegmentStyle({
    required this.icon,
    required this.selectedBackground,
    required this.selectedForeground,
  });

  final IconData icon;
  final Color selectedBackground;

  /// Icon and text color when selected.
  final Color selectedForeground;
}

/// The Sex toggle's look (prototype difference, Nov 17): icons, and a blue
/// or pink tint when selected.
SegmentStyle sexStyle(Sex sex) => switch (sex) {
  Sex.male => const SegmentStyle(
    icon: Icons.male,
    selectedBackground: AppColors.maleTint,
    selectedForeground: AppColors.maleText,
  ),
  Sex.female => const SegmentStyle(
    icon: Icons.female,
    selectedBackground: AppColors.femaleTint,
    selectedForeground: AppColors.femaleText,
  ),
};

/// A small on/off chip ("Not sure"): 30 px visual, 44 px tap area.
class ToggleChip extends StatelessWidget {
  const ToggleChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onChanged,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: selected,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: () => onChanged(!selected),
        borderRadius: BorderRadius.circular(15),
        child: SizedBox(
          height: AppSpacing.minTouchTarget,
          child: Center(
            widthFactor: 1,
            child: Container(
              height: 30,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: selected ? AppColors.veryLightTeal : AppColors.cardGray,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(
                  color: selected ? AppColors.teal700 : AppColors.cardGray,
                ),
              ),
              alignment: Alignment.center,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (selected) ...[
                    const Icon(
                      Icons.check_rounded,
                      size: 16,
                      color: AppColors.teal700,
                    ),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    label,
                    style: AppTextStyles.caption.copyWith(
                      fontWeight: FontWeight.w600,
                      color: selected ? AppColors.teal700 : AppColors.gray,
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

/// A date field that looks like AppTextField: label, 52 px gray box with
/// "Aug 12, 2024" or a placeholder; a clear button when set.
class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    required this.onClear,
    this.placeholder = 'Pick a date',
    this.errorText,
  });

  final String label;
  final DateTime? value;
  final VoidCallback onTap;
  final VoidCallback onClear;
  final String placeholder;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final DateTime? date = value;
    final String? error = errorText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(child: FieldLabel(label)),
        const SizedBox(height: AppSpacing.s8),
        Material(
          color: AppColors.cardGray,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: error == null
                ? BorderSide.none
                : const BorderSide(color: AppColors.red, width: 1.5),
          ),
          clipBehavior: Clip.antiAlias,
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  button: true,
                  label:
                      '$label, ${date == null ? 'not set' : shortDate(date)}',
                  excludeSemantics: true,
                  child: InkWell(
                    onTap: onTap,
                    child: Container(
                      height: AppSpacing.buttonHeight,
                      padding: const EdgeInsets.only(left: AppSpacing.s16),
                      alignment: Alignment.centerLeft,
                      child: Text(
                        date == null ? placeholder : shortDate(date),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.body.copyWith(
                          color: date == null ? AppColors.gray : AppColors.ink,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (date != null)
                IconButton(
                  tooltip: 'Clear $label',
                  onPressed: onClear,
                  icon: const Icon(Icons.close_rounded, size: 20),
                  color: AppColors.gray,
                )
              else
                const Padding(
                  padding: EdgeInsets.only(right: AppSpacing.s16),
                  child: ExcludeSemantics(
                    child: Icon(
                      Icons.calendar_today_outlined,
                      size: 20,
                      color: AppColors.gray,
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: 6),
          Text(
            error,
            style: AppTextStyles.bodySmall.copyWith(color: AppColors.red),
          ),
        ],
      ],
    );
  }
}

/// "Discard changes?" (Discard / Keep editing). True = discard.
Future<bool> confirmDiscardChanges(BuildContext context) async {
  final bool? discard = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Discard changes?'),
      content: const Text("What you've entered won't be saved."),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Keep editing'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: TextButton.styleFrom(foregroundColor: AppColors.red),
          child: const Text('Discard'),
        ),
      ],
    ),
  );
  return discard ?? false;
}
