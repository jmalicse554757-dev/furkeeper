import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/ui/core/widgets/app_text_field.dart';
import 'package:furkeeper/utils/date_text.dart';

// Shared form parts (Add/Edit pet, Add/Edit record): choice pills, toggle,
// chip, date field, "Discard changes?". Visual sizes follow the prototype;
// every tap target is at least 44 px. Pet-only parts: ui/pets/widgets/.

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
          ChoicePill(
            label: labelOf(option),
            selected: option == selected,
            onTap: () => onSelected(option),
          ),
      ],
    );
  }
}

/// One pill in a [ChoicePills] row, also used on the vet map's filter row.
/// Selected = Teal 700 fill + white text; else card-gray fill + ink text.
/// A 38 px pill inside a 48 px tap area.
class ChoicePill extends StatelessWidget {
  const ChoicePill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.mutuallyExclusive = true,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// One of a single-choice group (default; TalkBack reads "selected").
  /// False = an independent on/off toggle (reads "on" / "off").
  final bool mutuallyExclusive;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: mutuallyExclusive ? selected : null,
      toggled: mutuallyExclusive ? null : selected,
      inMutuallyExclusiveGroup: mutuallyExclusive,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(19),
        // 48 px tap area around the 38 px pill.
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

  /// Optional colors per option (the Sex toggle). Without it the selected
  /// option is a white pill with ink text.
  final SegmentStyle Function(T option)? styleOf;

  Widget _segment(T option) {
    final bool isSelected = option == selected;
    final SegmentStyle? style = styleOf?.call(option);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      decoration: BoxDecoration(
        color: isSelected
            ? style?.selectedBackground ?? AppColors.white
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        // The prototype's selected pill: rounded, light shadow.
        boxShadow: isSelected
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
      child: Text(
        labelOf(option),
        style: AppTextStyles.body.copyWith(
          fontSize: 15,
          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
          color: isSelected
              ? style?.selectedForeground ?? AppColors.ink
              : AppColors.gray,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // X6: the 4 px inset sits inside each segment's tap area (outer edges
    // only), so every segment is tappable over the full 52 px height while
    // the drawn toggle is unchanged.
    return Container(
      height: AppSpacing.buttonHeight,
      decoration: BoxDecoration(
        color: AppColors.cardGray,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (final (int i, T option) in options.indexed)
            Expanded(
              child: Semantics(
                button: true,
                selected: option == selected,
                inMutuallyExclusiveGroup: true,
                label: labelOf(option),
                onTap: () => onChanged(option == selected ? null : option),
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(option == selected ? null : option),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      i == 0 ? 4 : 0,
                      4,
                      i == options.length - 1 ? 4 : 0,
                      4,
                    ),
                    child: _segment(option),
                  ),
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
    required this.selectedBackground,
    required this.selectedForeground,
  });

  final Color selectedBackground;

  /// Text color when selected.
  final Color selectedForeground;
}

/// A small on/off chip ("Not sure"): 30 px visual, 48 px tap area.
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
      onTap: () => onChanged(!selected),
      excludeSemantics: true,
      child: InkWell(
        onTap: () => onChanged(!selected),
        borderRadius: BorderRadius.circular(15),
        child: SizedBox(
          height: AppSpacing.minTouchTarget,
          child: Center(
            widthFactor: 1,
            // Prototype pages 5/9: an outlined white pill; selected = light
            // teal fill, 1.5 px Teal border, Teal 700 text.
            child: Container(
              height: 30,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: selected ? AppColors.veryLightTeal : AppColors.white,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(
                  color: selected ? AppColors.teal : AppColors.divider,
                  width: selected ? 1.5 : 1,
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                label,
                style: AppTextStyles.caption.copyWith(
                  fontWeight: FontWeight.w700,
                  color: selected ? AppColors.teal700 : AppColors.gray,
                ),
              ),
            ),
          ),
        ),
      ),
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
    this.labelSuffix,
    this.fillColor = AppColors.cardGray,
    this.clearable = true,
    this.textOf = shortDate,
  });

  final String label;
  final DateTime? value;
  final VoidCallback onTap;
  final VoidCallback onClear;
  final String placeholder;
  final String? errorText;

  /// Gray text after the label, e.g. "(optional)".
  final String? labelSuffix;

  /// The box color (Next due on Add record is very light teal).
  final Color fillColor;

  /// False hides the clear button (a required date).
  final bool clearable;

  /// How the date is written (default "Aug 12, 2024").
  final String Function(DateTime date) textOf;

  @override
  Widget build(BuildContext context) {
    final DateTime? date = value;
    final String? error = errorText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(child: FieldLabel(label, suffix: labelSuffix)),
        const SizedBox(height: AppSpacing.s8),
        Material(
          color: fillColor,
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
                  label: '$label, ${date == null ? 'not set' : textOf(date)}',
                  onTap: onTap,
                  excludeSemantics: true,
                  child: InkWell(
                    onTap: onTap,
                    child: Container(
                      height: AppSpacing.buttonHeight,
                      padding: const EdgeInsets.only(left: AppSpacing.s16),
                      alignment: Alignment.centerLeft,
                      // A field value is never scaled down; it shows at full
                      // size. When the text is large the caller stacks this
                      // field full width so the date fits (fix/small-screen-text).
                      child: Text(
                        date == null ? placeholder : textOf(date),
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
              if (date != null && clearable)
                IconButton(
                  tooltip: 'Clear $label',
                  onPressed: onClear,
                  icon: const Icon(Icons.close_rounded, size: 20),
                  color: AppColors.gray,
                )
              else if (date == null)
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
