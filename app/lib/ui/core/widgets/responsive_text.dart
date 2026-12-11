import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A one-line title that shrinks to fit its width instead of wrapping or
/// clipping (fix/small-screen-text). A single long word like "Notifications"
/// can't wrap by word, so on a narrow screen — or next to an action, or at a
/// large font scale — it would be cut; scaling it down keeps the whole word
/// on screen. Decoration-safe: it still reads as its text to screen readers.
class FittedTitle extends StatelessWidget {
  const FittedTitle(
    this.text, {
    super.key,
    required this.style,
    this.alignment = AlignmentDirectional.centerStart,
  });

  final String text;
  final TextStyle style;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alignment,
      child: Text(text, maxLines: 1, softWrap: false, style: style),
    );
  }
}

/// Caps the text scale applied to [child] at [max] (default 1.3). A big
/// headline at 200% font would otherwise break one letter per line or run off
/// the screen; the body text around it still scales fully. Never scales text
/// down below the user's setting — only limits how far up a headline grows
/// (fix/small-screen-text; the "scale headlines down" rule).
class MaxTextScale extends StatelessWidget {
  const MaxTextScale({super.key, required this.child, this.max = 1.3});

  final Widget child;
  final double max;

  @override
  Widget build(BuildContext context) {
    final MediaQueryData media = MediaQuery.of(context);
    final double scale = media.textScaler.scale(100) / 100; // current factor
    if (scale <= max) return child;
    return MediaQuery(
      data: media.copyWith(textScaler: TextScaler.linear(math.min(scale, max))),
      child: child,
    );
  }
}
