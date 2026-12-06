import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';

/// A plain, accessible Buddy message bubble.
class BuddySpeechBubble extends StatelessWidget {
  const BuddySpeechBubble({super.key, required this.text, this.dark = false});

  final String text;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final Color foreground = dark ? AppColors.white : AppColors.ink;
    return Container(
      key: const Key('buddySpeechBubble'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF334155) : AppColors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1F112427),
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Semantics(
        liveRegion: true,
        child: Text(
          text,
          style: AppTextStyles.bodySmall.copyWith(
            color: foreground,
            fontWeight: FontWeight.w600,
            height: 1.45,
          ),
        ),
      ),
    );
  }
}
