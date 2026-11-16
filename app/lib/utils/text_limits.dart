import 'dart:math' as math;

import 'package:characters/characters.dart';
import 'package:flutter/services.dart';

// Firestore Rules `string.size()` counts UTF-16 code units, the same as
// Dart's `String.length` (emulator probe, 2026-11-13): 'a', 'é', '€' = 1,
// '🐶' = 2. Every text with a Rules size limit is cut with these helpers,
// at whole characters (grapheme clusters), so an emoji is never split.

/// [text] cut so `result.length <= maxUnits` (UTF-16 units), ending at a
/// whole character. Returns [text] unchanged when it already fits.
String fitUtf16(String text, int maxUnits) {
  if (text.length <= maxUnits) return text;
  final StringBuffer buffer = StringBuffer();
  int used = 0;
  for (final String character in text.characters) {
    if (used + character.length > maxUnits) break;
    buffer.write(character);
    used += character.length;
  }
  return buffer.toString();
}

/// Stops typing or pasting past [maxUnits] UTF-16 units, at whole
/// characters, so what's typed is what's saved (and what the Rules accept).
/// Shows no counter.
class Utf16LengthLimitingFormatter extends TextInputFormatter {
  const Utf16LengthLimitingFormatter(this.maxUnits);

  final int maxUnits;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.length <= maxUnits) return newValue;
    // Already full and just typing (no selection): ignore the extra input
    // instead of cutting the end, like Flutter's own length limiter. A
    // paste over a selection is cut below.
    if (oldValue.text.length >= maxUnits && oldValue.selection.isCollapsed) {
      return oldValue;
    }
    final String text = fitUtf16(newValue.text, maxUnits);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(
        offset: math.min(newValue.selection.extentOffset, text.length),
      ),
    );
  }
}
