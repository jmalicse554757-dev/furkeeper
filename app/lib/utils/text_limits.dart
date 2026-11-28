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
/// The text the user already had (before and after the cursor or
/// selection) is always kept; only the newly inserted part is trimmed, and
/// the cursor goes right after what was kept of it. Shows no counter.
class Utf16LengthLimitingFormatter extends TextInputFormatter {
  const Utf16LengthLimitingFormatter(this.maxUnits);

  final int maxUnits;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.length <= maxUnits) return newValue;
    // Already full and just typing (no selection): ignore the extra input,
    // like Flutter's own length limiter. A paste over a selection is
    // trimmed below.
    if (oldValue.text.length >= maxUnits && oldValue.selection.isCollapsed) {
      return oldValue;
    }
    final String oldText = oldValue.text;
    final String text = newValue.text;

    // The edit replaced the old selection (or went in at the old cursor):
    // the old text before and after it is kept as is.
    int start;
    int end;
    final TextSelection sel = oldValue.selection;
    final String keptBefore = sel.isValid
        ? oldText.substring(0, math.min(sel.start, oldText.length))
        : '';
    final String keptAfter = sel.isValid
        ? oldText.substring(math.min(sel.end, oldText.length))
        : '';
    if (sel.isValid &&
        keptBefore.length + keptAfter.length <= text.length &&
        text.startsWith(keptBefore) &&
        text.endsWith(keptAfter)) {
      start = keptBefore.length;
      end = text.length - keptAfter.length;
    } else {
      // No usable old selection: the longest common end, then the common
      // beginning (never overlapping).
      int same = 0;
      while (same < oldText.length &&
          same < text.length &&
          oldText.codeUnitAt(oldText.length - 1 - same) ==
              text.codeUnitAt(text.length - 1 - same)) {
        same++;
      }
      end = text.length - same;
      final int maxStart = math.min(end, oldText.length - same);
      start = 0;
      while (start < maxStart &&
          oldText.codeUnitAt(start) == text.codeUnitAt(start)) {
        start++;
      }
    }
    // Whole characters only: widen the inserted part to grapheme edges.
    (start, end) = _graphemeEdges(text, start, end);

    final String before = text.substring(0, start);
    final String after = text.substring(end);
    final int room = maxUnits - before.length - after.length;
    if (room < 0) {
      // The old text alone was already over the limit (set in code): cut
      // the end, as before.
      final String cut = fitUtf16(text, maxUnits);
      return TextEditingValue(
        text: cut,
        selection: TextSelection.collapsed(
          offset: math.min(newValue.selection.extentOffset, cut.length),
        ),
      );
    }
    final String kept = fitUtf16(text.substring(start, end), room);
    return TextEditingValue(
      text: '$before$kept$after',
      selection: TextSelection.collapsed(offset: start + kept.length),
    );
  }

  /// [start] moved back and [end] moved forward to the nearest grapheme
  /// boundaries of [text].
  static (int, int) _graphemeEdges(String text, int start, int end) {
    int offset = 0;
    int snappedStart = 0;
    int? snappedEnd;
    for (final String character in text.characters) {
      if (offset <= start) snappedStart = offset;
      if (snappedEnd == null && offset >= end) snappedEnd = offset;
      offset += character.length;
    }
    // The boundary at the very end of the text.
    if (offset <= start) snappedStart = offset;
    return (snappedStart, snappedEnd ?? offset);
  }
}
