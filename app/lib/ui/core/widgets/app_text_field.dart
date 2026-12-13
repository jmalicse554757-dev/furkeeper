import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:furkeeper/utils/text_limits.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';

/// A labelled form field (prototype 3, 13, 14): label above, 52 px input,
/// radius 14, gray fill, no border, 2 px Teal 700 outline when focused.
/// For passwords, [obscure] adds a Show/Hide text button.
class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    required this.label,
    this.labelSuffix,
    this.smallLabel = false,
    required this.controller,
    this.hint,
    this.helper,
    this.errorText,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.obscure = false,
    this.maxUtf16Units,
    this.textCapitalization = TextCapitalization.none,
    this.onSubmitted,
    this.onChanged,
    this.enabled = true,
    this.minHeight = 52,
    this.minLines,
    this.maxLines = 1,
    this.showCounter = false,
    this.inputFormatters = const [],
  });

  final String label;

  /// Gray text after the label, e.g. "(optional)".
  final String? labelSuffix;

  /// A 13/500 secondary label (Mother / Father).
  final bool smallLabel;
  final TextEditingController controller;
  final String? hint;
  final String? helper;
  final String? errorText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final bool obscure;

  /// Hard limit in UTF-16 units (= Rules size()), cut at whole characters,
  /// with no visible counter. Use it for every field the Rules limit.
  final int? maxUtf16Units;
  final TextCapitalization textCapitalization;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;
  final bool enabled;

  /// The input's height (52 px; the pet form's parent fields use 46).
  final double minHeight;

  /// The field's smallest height in lines (e.g. 2 for allergies). Null = 1.
  final int? minLines;

  /// More than 1 grows the field for longer text (e.g. allergies).
  final int maxLines;

  /// Shows a right-aligned "used/limit" counter below a [maxUtf16Units]
  /// field. Decorative: hidden from screen readers (the limit is enforced
  /// as you type).
  final bool showCounter;

  /// Extra typing rules (e.g. DecimalInputFormatter), run before the
  /// [maxUtf16Units] cut.
  final List<TextInputFormatter> inputFormatters;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  static const double _radius = 14;
  late bool _hidden = widget.obscure;

  OutlineInputBorder _border(Color color, double width) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(_radius),
    borderSide: width == 0
        ? BorderSide.none
        : BorderSide(color: color, width: width),
  );

  @override
  Widget build(BuildContext context) {
    final int? maxUnits = widget.maxUtf16Units;
    // TalkBack reads the label on the field itself (the visible label is
    // excluded so it isn't read twice).
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: FieldLabel(
            widget.label,
            suffix: widget.labelSuffix,
            small: widget.smallLabel,
          ),
        ),
        const SizedBox(height: AppSpacing.s8),
        Semantics(
          label: widget.labelSuffix == null
              ? widget.label
              : '${widget.label} ${widget.labelSuffix}',
          child: TextField(
            controller: widget.controller,
            enabled: widget.enabled,
            obscureText: _hidden,
            enableSuggestions: !widget.obscure,
            autocorrect: !widget.obscure,
            keyboardType: widget.keyboardType,
            textInputAction: widget.textInputAction,
            autofillHints: widget.autofillHints,
            textCapitalization: widget.textCapitalization,
            onSubmitted: widget.onSubmitted,
            onChanged: widget.onChanged,
            minLines: widget.obscure ? 1 : (widget.minLines ?? 1),
            maxLines: widget.obscure ? 1 : widget.maxLines,
            inputFormatters: [
              ...widget.inputFormatters,
              if (maxUnits != null) Utf16LengthLimitingFormatter(maxUnits),
            ],
            style: AppTextStyles.body,
            decoration: InputDecoration(
              hintText: widget.hint,
              hintStyle: AppTextStyles.body.copyWith(color: AppColors.gray),
              helperText: widget.errorText == null ? widget.helper : null,
              helperMaxLines: 2,
              helperStyle: AppTextStyles.bodySmall.copyWith(
                color: AppColors.gray,
              ),
              errorText: widget.errorText,
              errorMaxLines: 2,
              errorStyle: AppTextStyles.bodySmall.copyWith(
                color: AppColors.red,
              ),
              filled: true,
              fillColor: AppColors.cardGray,
              constraints: BoxConstraints(minHeight: widget.minHeight),
              contentPadding: EdgeInsets.symmetric(
                horizontal: AppSpacing.s16,
                vertical: (widget.minHeight - 24) / 2,
              ),
              border: _border(AppColors.cardGray, 0),
              enabledBorder: _border(AppColors.cardGray, 0),
              disabledBorder: _border(AppColors.cardGray, 0),
              focusedBorder: _border(AppColors.teal700, 2),
              errorBorder: _border(AppColors.red, 1.5),
              focusedErrorBorder: _border(AppColors.red, 2),
              suffixIcon: widget.obscure ? _showHide() : null,
            ),
          ),
        ),
        if (widget.showCounter && maxUnits != null)
          ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.only(top: 4, right: 4),
              child: Align(
                alignment: Alignment.centerRight,
                child: AnimatedBuilder(
                  animation: widget.controller,
                  builder: (context, _) => Text(
                    '${widget.controller.text.length}/$maxUnits',
                    style: AppTextStyles.bodySmall.copyWith(
                      fontSize: 12,
                      color: AppColors.gray,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _showHide() {
    return Semantics(
      button: true,
      label: _hidden ? 'Show password' : 'Hide password',
      onTap: () => setState(() => _hidden = !_hidden),
      excludeSemantics: true,
      child: TextButton(
        onPressed: () => setState(() => _hidden = !_hidden),
        style: TextButton.styleFrom(
          foregroundColor: AppColors.teal700,
          minimumSize: const Size(
            AppSpacing.minTouchTarget,
            AppSpacing.minTouchTarget,
          ),
          textStyle: AppTextStyles.bodySmall.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        child: Text(_hidden ? 'Show' : 'Hide'),
      ),
    );
  }
}

/// A form label: 14/600 #374151, with an optional [suffix] such as
/// "(optional)" in secondary gray 500 (prototype v2).
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.suffix, this.small = false});

  final String text;
  final String? suffix;

  /// A sub-label (Mother / Father, pages 5 and 9): 13/500 secondary.
  final bool small;

  @override
  Widget build(BuildContext context) {
    final TextStyle style = small
        ? AppTextStyles.bodySmall.copyWith(
            fontSize: 13,
            color: AppColors.gray,
            fontWeight: FontWeight.w500,
          )
        : AppTextStyles.bodySmall.copyWith(
            color: AppColors.fieldLabel,
            fontWeight: FontWeight.w600,
          );
    final String? extra = suffix;
    if (extra == null) return Text(text, style: style);
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.end,
      children: [
        Text(text, style: style),
        Text(
          ' $extra',
          style: style.copyWith(
            color: AppColors.gray,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
