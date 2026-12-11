import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/ui/core/widgets/responsive_text.dart';

/// Page frame for the account screens (prototype 3, 4, 13, 14): white,
/// 24 px gutter, round Back button, scrolls when the keyboard is up.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.children,
    this.onBack,
    this.backLabel = 'Back',
  });

  final List<Widget> children;

  /// Null hides the Back button.
  final VoidCallback? onBack;

  /// What TalkBack reads for the Back button.
  final String backLabel;

  @override
  Widget build(BuildContext context) {
    final VoidCallback? back = onBack;
    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          // 24 px under the status bar ≈ the prototype's 48 px from the top.
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.gutter,
            AppSpacing.s24,
            AppSpacing.gutter,
            AppSpacing.s24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (back != null) ...[
                Align(
                  alignment: Alignment.centerLeft,
                  child: RoundBackButton(onPressed: back, label: backLabel),
                ),
                const SizedBox(height: AppSpacing.s24),
              ],
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

/// 44 px round Back button (#F3F4F6, chevron) with a 48 px tap area.
class RoundBackButton extends StatelessWidget {
  const RoundBackButton({
    super.key,
    required this.onPressed,
    this.label = 'Back',
  });

  final VoidCallback onPressed;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      onTap: onPressed,
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: AppSpacing.minTouchTarget,
        child: Center(
          child: Material(
            color: AppColors.buttonGray,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPressed,
              child: const SizedBox.square(
                dimension: AppSpacing.roundButton,
                child: Icon(Icons.chevron_left_rounded, color: AppColors.ink),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Title (32/800) and subtitle (16 gray) of an account screen.
class AuthHeader extends StatelessWidget {
  const AuthHeader({super.key, required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final String? text = subtitle;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The headline wraps by word; cap its growth so 200% font does not
        // run it off the screen (fix/small-screen-text).
        Semantics(
          header: true,
          child: MaxTextScale(
            child: Text(
              title,
              style: AppTextStyles.display.copyWith(letterSpacing: -0.64),
            ),
          ),
        ),
        if (text != null) ...[
          const SizedBox(height: AppSpacing.s8),
          Text(text, style: AppTextStyles.body.copyWith(color: AppColors.gray)),
        ],
      ],
    );
  }
}

/// "Have an account? Log in": gray prompt + bold Teal 700 link.
class PromptLink extends StatelessWidget {
  const PromptLink({
    super.key,
    required this.prompt,
    required this.link,
    required this.onPressed,
  });

  final String prompt;
  final String link;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(prompt, style: AppTextStyles.body.copyWith(color: AppColors.gray)),
        TextLink(label: link, onPressed: onPressed),
      ],
    );
  }
}

/// A bold Teal 700 text link with a 48 px touch target.
class TextLink extends StatelessWidget {
  const TextLink({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: AppColors.teal700,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s8),
        minimumSize: const Size(
          AppSpacing.minTouchTarget,
          AppSpacing.minTouchTarget,
        ),
        textStyle: AppTextStyles.body.copyWith(fontWeight: FontWeight.w700),
      ),
      child: Text(label),
    );
  }
}
