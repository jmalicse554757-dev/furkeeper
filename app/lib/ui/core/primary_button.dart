import 'package:flutter/material.dart';

/// Main action button: filled pill, 52 px tall (size comes from the theme).
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.expand = true,
  });

  final String label;

  /// Null shows the disabled style.
  final VoidCallback? onPressed;
  final IconData? icon;

  /// True fills the available width.
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final IconData? buttonIcon = icon;
    final Widget button = buttonIcon == null
        ? FilledButton(onPressed: onPressed, child: Text(label))
        : FilledButton.icon(
            onPressed: onPressed,
            icon: Icon(buttonIcon),
            label: Text(label),
          );

    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}
