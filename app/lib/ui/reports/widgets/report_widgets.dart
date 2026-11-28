import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/ui/core/widgets/app_background.dart';

class ReportScaffold extends StatelessWidget {
  const ReportScaffold({
    super.key,
    required this.title,
    required this.child,
    this.accent = AppColors.teal700,
    this.headerColor,
    this.circleBackground = false,
  });
  final String title;
  final Widget child;
  final Color accent;
  final Color? headerColor;
  final bool circleBackground;

  @override
  Widget build(BuildContext context) {
    final Widget content = SafeArea(
      child: Column(
        children: [
          Container(
            height: 56,
            color: headerColor,
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Back',
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
                Expanded(
                  child: Text(
                    title,
                    style: AppTextStyles.headline.copyWith(color: accent),
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
    return Scaffold(
      body: circleBackground
          ? AppBackground(icons: false, child: content)
          : content,
    );
  }
}

class ReportSectionLabel extends StatelessWidget {
  const ReportSectionLabel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.s8),
    child: Text(
      text,
      style: AppTextStyles.bodySmall.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: .4,
      ),
    ),
  );
}

class ReportChoiceChip extends StatelessWidget {
  const ReportChoiceChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.selectedColor = AppColors.teal700,
  });
  final String label;
  final bool selected;
  final Color selectedColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    onTap: onTap,
    excludeSemantics: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? selectedColor : AppColors.cardGray,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: selected ? selectedColor : AppColors.divider,
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: AppTextStyles.bodySmall.copyWith(
              color: selected ? AppColors.white : AppColors.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    ),
  );
}

class ReportMessage extends StatelessWidget {
  const ReportMessage(this.message, {super.key, this.error = false});
  final String message;
  final bool error;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(AppSpacing.s16),
    decoration: BoxDecoration(
      color: error ? const Color(0xFFFFF1F2) : AppColors.veryLightTeal,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Semantics(
      liveRegion: error,
      child: Text(
        message,
        style: AppTextStyles.bodySmall.copyWith(
          color: error ? AppColors.red : AppColors.teal900,
        ),
      ),
    ),
  );
}
