import 'package:flutter/material.dart';

/// Second-level action button: outlined pill, 52 px tall (size comes from the
/// theme).
class SecondaryButton extends StatelessWidget {
  const SecondaryButton({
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
        ? OutlinedButton(onPressed: onPressed, child: Text(label))
        : OutlinedButton.icon(
            onPressed: onPressed,
            icon: Icon(buttonIcon),
            label: Text(label),
          );

    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}
