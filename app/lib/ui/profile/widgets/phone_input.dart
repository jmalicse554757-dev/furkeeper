import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/ui/core/widgets/app_text_field.dart';
import 'package:furkeeper/ui/profile/edit_profile_screen.dart';
import 'package:furkeeper/utils/profile_fields.dart';
import 'package:furkeeper/utils/text_limits.dart';

/// The Edit profile phone field: phone keyboard, digits/+/()/space/dash only,
/// 20 UTF-16 units (the Rules pattern).
class PhoneInput extends StatelessWidget {
  const PhoneInput({
    super.key,
    required this.controller,
    required this.helper,
    this.errorText,
    this.onChanged,
    this.enabled = true,
  });

  final TextEditingController controller;
  final String helper;
  final String? errorText;
  final ValueChanged<String>? onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: const FieldLabel(EditProfileScreen.phoneLabel),
        ),
        const SizedBox(height: AppSpacing.s8),
        Semantics(
          label: EditProfileScreen.phoneLabel,
          child: TextField(
            controller: controller,
            enabled: enabled,
            keyboardType: TextInputType.phone,
            inputFormatters: [
              FilteringTextInputFormatter.allow(phoneCharacters),
              Utf16LengthLimitingFormatter(ProfileLimits.phone),
            ],
            onChanged: onChanged,
            style: AppTextStyles.body,
            decoration: InputDecoration(
              hintText: '0917 123 4521',
              hintStyle: AppTextStyles.body.copyWith(color: AppColors.gray),
              helperText: errorText == null ? helper : null,
              helperMaxLines: 2,
              helperStyle: AppTextStyles.bodySmall.copyWith(
                color: AppColors.gray,
              ),
              errorText: errorText,
              errorMaxLines: 2,
              errorStyle: AppTextStyles.bodySmall.copyWith(
                color: AppColors.red,
              ),
              filled: true,
              fillColor: AppColors.cardGray,
              constraints: const BoxConstraints(
                minHeight: AppSpacing.buttonHeight,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s16,
                vertical: 14,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              disabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(
                  color: AppColors.teal700,
                  width: 2,
                ),
              ),
              errorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppColors.red, width: 1.5),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppColors.red, width: 2),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
