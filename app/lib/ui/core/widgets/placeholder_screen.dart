import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';

/// Temporary full screen that shows a prototype screen's number and name.
class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({
    super.key,
    this.number,
    required this.name,
    this.actions,
  });

  /// The prototype screen number. Null when the screen isn't in the prototype.
  final int? number;
  final String name;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(name), actions: actions),
      body: PlaceholderBody(number: number, name: name),
    );
  }
}

/// The content of a placeholder, for states that live inside another screen.
class PlaceholderBody extends StatelessWidget {
  const PlaceholderBody({super.key, this.number, required this.name});

  final int? number;
  final String name;

  @override
  Widget build(BuildContext context) {
    final int? screenNumber = number;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.gutter),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              screenNumber == null
                  ? 'Not in prototype'
                  : 'Screen $screenNumber',
              textAlign: TextAlign.center,
              style: AppTextStyles.headline.copyWith(color: AppColors.teal),
            ),
            const SizedBox(height: AppSpacing.s8),
            Text(name, textAlign: TextAlign.center, style: AppTextStyles.body),
          ],
        ),
      ),
    );
  }
}
