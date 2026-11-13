import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';

/// Main action button: filled pill, 52 px tall (size comes from the theme).
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.expand = true,
    this.busy = false,
  });

  final String label;

  /// Null shows the disabled style.
  final VoidCallback? onPressed;
  final IconData? icon;

  /// True fills the available width.
  final bool expand;

  /// Shows a spinner and ignores taps (no double submits).
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final IconData? buttonIcon = icon;
    final VoidCallback? action = busy ? null : onPressed;

    final Widget button;
    if (busy) {
      button = FilledButton(
        onPressed: null,
        style: FilledButton.styleFrom(
          disabledBackgroundColor: AppColors.teal700,
        ),
        child: Semantics(
          label: 'Please wait',
          child: const SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: AppColors.white,
            ),
          ),
        ),
      );
    } else if (buttonIcon == null) {
      button = FilledButton(onPressed: action, child: Text(label));
    } else {
      button = FilledButton.icon(
        onPressed: action,
        icon: Icon(buttonIcon),
        label: Text(label),
      );
    }

    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}
