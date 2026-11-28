import 'package:characters/characters.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/repositories/clinic/clinic_repository.dart';
import 'package:furkeeper/utils/pet_validators.dart';
import 'package:furkeeper/utils/record_validators.dart';
import 'package:furkeeper/utils/text_limits.dart';

// Already covered in text_limits_test.dart, so not repeated here:
// - already-fitting text is returned unchanged: "fits already → unchanged";
// - a repeated 1-unit character is cut to the limit: "Latin: cut to 50";
// - emoji counting and a repeated emoji cut: "emoji count as 2: 25 🐶 fit
//   in 50 units";
// - 49 ASCII + one emoji at the edge: "49 a + 🐶 → 49 a (no half emoji)";
// - the ZWJ family, flag and combining accent at 45/48/49 ASCII:
//   "a ZWJ family emoji is never split" and
//   "a flag and a combining accent stay whole";
// - formatter: up to the limit passes, a 60-emoji paste is cut, extra typing
//   in a full field is ignored, and a paste over a selection is cut:
//   "lets text up to the limit through", "a paste over the limit is cut at
//   whole characters", "when already full, extra typing is ignored" and
//   "pasting over a selection in a full field is cut, not ignored".
// These tests are the other edges: every grapheme at limit-1/limit/limit+1
// and at the start, the empty/0/1 limits, and the cursors the formatter
// leaves behind.

/// One sample character with the UTF-16 units Firestore `size()` counts.
class _Sample {
  const _Sample(this.label, this.text, this.units);

  final String label;
  final String text;
  final int units;
}

/// Every shape of "one character" the limits have to respect.
const List<_Sample> _samples = [
  _Sample('plain ASCII', 'a', 1),
  _Sample('emoji 😀', '😀', 2),
  _Sample('ZWJ family 👨‍👩‍👧', '👨‍👩‍👧', 8),
  _Sample('flag 🇵🇭', '🇵🇭', 4),
  _Sample('skin tone 👍🏽', '👍🏽', 4),
  _Sample('combining accent e + U+0301', 'e\u0301', 2),
  _Sample('Filipino ñ', '\u00f1', 1),
];

/// A cut must stay inside the limit and never leave half a surrogate pair
/// (half an emoji) at either end.
void _expectNoSplit(String result, int limit, String reason) {
  expect(result.length, lessThanOrEqualTo(limit), reason: reason);
  if (result.isEmpty) return;
  final int first = result.codeUnitAt(0);
  final int last = result.codeUnitAt(result.length - 1);
  expect(
    first >= 0xDC00 && first <= 0xDFFF,
    isFalse,
    reason: 'lone low surrogate at the start: $reason',
  );
  expect(
    last >= 0xD800 && last <= 0xDBFF,
    isFalse,
    reason: 'lone high surrogate at the end: $reason',
  );
}

void main() {
  group('fitUtf16: one character at limit-1, limit and limit+1', () {
    const int limit = 10;

    test('every sample: kept whole when it fits, dropped whole when it does '
        'not', () {
      expect(limit, greaterThanOrEqualTo(9), reason: 'room for the widest');
      for (final _Sample s in _samples) {
        // The sample's own units, and one character, as counted by the code.
        expect(s.text.length, s.units, reason: s.label);
        expect(s.text.characters.length, 1, reason: s.label);

        // Exactly at the limit: unchanged.
        final String exact = '${'a' * (limit - s.units)}${s.text}';
        expect(exact.length, limit, reason: s.label);
        expect(fitUtf16(exact, limit), exact, reason: s.label);

        // One unit under: unchanged.
        final String under = '${'a' * (limit - s.units - 1)}${s.text}';
        expect(fitUtf16(under, limit), under, reason: s.label);

        // One unit over: the whole character goes, none of it is kept.
        final String over = '${'a' * (limit - s.units + 1)}${s.text}';
        expect(over.length, limit + 1, reason: s.label);
        final String cut = fitUtf16(over, limit);
        expect(
          cut,
          'a' * (limit - s.units + 1),
          reason: '${s.label}: the whole character is dropped',
        );
        _expectNoSplit(cut, limit, s.label);
      }
    });

    test('every sample at the start is also kept whole', () {
      for (final _Sample s in _samples) {
        // The sample first, then ASCII past the limit: the tail is cut.
        final String text = '${s.text}${'a' * (limit + 1 - s.units)}';
        expect(text.length, limit + 1, reason: s.label);
        final String cut = fitUtf16(text, limit);
        expect(cut, '${s.text}${'a' * (limit - s.units)}', reason: s.label);
        expect(cut, startsWith(s.text), reason: s.label);
        _expectNoSplit(cut, limit, s.label);
      }
    });

    test(
      'a flag left with 3 units of room is dropped whole (3 units unused)',
      () {
        // 4 units need a 4-unit gap: 3 free units keep the flag out entirely.
        expect(fitUtf16('${'a' * 7}🇵🇭', 10), 'a' * 7);
        expect(fitUtf16('${'a' * 6}🇵🇭', 10), '${'a' * 6}🇵🇭');
      },
    );

    test('the cut never lands inside a surrogate pair', () {
      // 3 + 2 units: a 4-unit limit cannot hold the emoji.
      expect(fitUtf16('aaa😀', 4), 'aaa');
      // 4 units free of 101: 50 emoji fit, the 51st needs 102.
      final String many = fitUtf16('😀' * 100, 101);
      expect(many, '😀' * 50);
      expect(many.length, 100);
      _expectNoSplit(many, 101, 'many emoji');
    });

    test('Japanese text is cut between characters, not inside one', () {
      // Each kana is its own 1-unit character, so a cut keeps as many as fit
      // (unlike a ZWJ family, which is one character of 8 units).
      expect(fitUtf16('こんにちは', 3), 'こんに');
      expect(fitUtf16('こんにちは', 4), 'こんにち');
      expect(fitUtf16('こんにちは', 5), 'こんにちは');
      // 3 kana fill a 4-unit limit; the 2-unit emoji after them is dropped.
      expect(fitUtf16('あああ😀', 4), 'あああ');
      expect(fitUtf16('あああ😀', 5), 'あああ😀');
    });
  });

  group('fitUtf16: empty, limit 0 and limit 1', () {
    test('empty text stays empty at any limit', () {
      expect(fitUtf16('', 0), '');
      expect(fitUtf16('', 1), '');
      expect(fitUtf16('', 500), '');
    });

    test('limit 0 keeps nothing, even a 1-unit character', () {
      expect(fitUtf16('a', 0), '');
      expect(fitUtf16('abc', 0), '');
      expect(fitUtf16('😀', 0), '');
      expect(fitUtf16('🇵🇭', 0), '');
    });

    test('limit 1 cannot hold a 2-unit emoji, but holds one ASCII letter', () {
      expect(fitUtf16('a', 1), 'a');
      expect(fitUtf16('😀', 1), '');
      expect(fitUtf16('😀', 2), '😀');
      expect(fitUtf16('a😀', 1), 'a');
      // 1 unit used, 1 left: the emoji needs 2, so it is dropped.
      expect(fitUtf16('a😀', 2), 'a');
      _expectNoSplit(fitUtf16('a😀', 2), 2, 'limit 2');
    });
  });

  group('Utf16LengthLimitingFormatter: cursor and selection', () {
    const int limit = 10;
    const Utf16LengthLimitingFormatter formatter = Utf16LengthLimitingFormatter(
      limit,
    );

    TextEditingValue value(String text, {int? cursor}) => TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: cursor ?? text.length),
    );

    void expectSane(TextEditingValue result, String reason) {
      expect(result.text.length, lessThanOrEqualTo(limit), reason: reason);
      _expectNoSplit(result.text, limit, reason);
      expect(result.selection.isCollapsed, isTrue, reason: reason);
      expect(
        result.selection.extentOffset,
        inInclusiveRange(0, result.text.length),
        reason: reason,
      );
    }

    test('the character that reaches the limit exactly is let through', () {
      final TextEditingValue result = formatter.formatEditUpdate(
        value('a' * 9),
        value('a' * limit),
      );
      expect(result.text, 'a' * limit);
      expect(result.selection.extentOffset, limit);
      expect(result, value('a' * limit));
    });

    test(
      'a 2-unit emoji with 1 unit of room is dropped and the cursor clamped',
      () {
        final TextEditingValue result = formatter.formatEditUpdate(
          value('a' * 9),
          value('${'a' * 9}😀'), // 11 units, cursor after the emoji.
        );
        expect(result.text, 'a' * 9);
        expect(result.selection.extentOffset, 9);
        expectSane(result, 'emoji with 1 unit of room');
      },
    );

    test('a cursor past the cut is clamped to the text end', () {
      // The editing framework can report a cursor past the limit; it must
      // never come back out of range.
      final TextEditingValue result = formatter.formatEditUpdate(
        value(''),
        value('${'a' * 9}😀', cursor: 11),
      );
      expect(result.text, 'a' * 9);
      expect(result.selection.extentOffset, 9);
      expectSane(result, 'cursor past the cut');
    });

    test('pasting mixed text cuts on a whole grapheme', () {
      final TextEditingValue result = formatter.formatEditUpdate(
        value(''),
        value('ab${'🇵🇭' * 5}'), // 22 units.
      );
      expect(result.text, 'ab🇵🇭🇵🇭'); // 2 + 4 + 4 = 10.
      expect(result.text.length, limit);
      expect(result.selection.extentOffset, limit);
      expectSane(result, 'mixed paste');
    });

    test(
      'pasting in the middle keeps the text on both sides of the cursor',
      () {
        // The user's own text, before and after the cursor, is always kept;
        // only the pasted part is trimmed, at whole characters.
        final TextEditingValue result = formatter.formatEditUpdate(
          value('abc', cursor: 1),
          value('a${'🐶' * 6}bc'), // 1 + 12 + 2 = 15 units.
        );
        // 3 units are taken by 'a' and 'bc', so 7 are left for the paste:
        // 3 emoji (6 units), with the cursor after the kept paste.
        expect(result.text, 'a${'🐶' * 3}bc');
        expect(result.text.length, 9);
        expect(result.selection.extentOffset, 7);
        expectSane(result, 'paste in the middle');
      },
    );

    test('no usable old selection: falls back to the common start and end', () {
      final TextEditingValue result = formatter.formatEditUpdate(
        const TextEditingValue(text: 'abc'), // selection invalid (-1).
        value('a${'x' * 20}bc'),
      );
      expect(result.text, 'a${'x' * 7}bc');
      expect(result.selection.extentOffset, 8);
      expectSane(result, 'fallback diff');
    });

    test('a long paste in the middle never drops the text after it', () {
      // "a|bc" + a long paste: "bc" was lost before the fix.
      final TextEditingValue result = formatter.formatEditUpdate(
        value('abc', cursor: 1),
        value('a${'x' * 20}bc', cursor: 21),
      );
      expect(result.text, 'a${'x' * 7}bc');
      expect(result.selection.extentOffset, 8);
      expectSane(result, 'long ASCII paste in the middle');
    });

    test('a paste at the start keeps all the old text after it', () {
      final TextEditingValue result = formatter.formatEditUpdate(
        value('hello', cursor: 0),
        value('${'😀' * 5}hello', cursor: 10), // 10 + 5 = 15 units.
      );
      expect(result.text, '😀😀hello'); // 4 + 5 = 9: a 3rd emoji needs 11.
      expect(result.selection.extentOffset, 4);
      expectSane(result, 'paste at the start');
    });

    test(
      'repeated letters next to the cursor: old text kept, cursor right',
      () {
        // Old "aab", cursor after the first a; the paste is more a's, so the
        // old and new text look alike around the cursor.
        final TextEditingValue result = formatter.formatEditUpdate(
          value('aab', cursor: 1),
          value('a${'a' * 20}ab', cursor: 21),
        );
        expect(result.text, '${'a' * 9}b');
        expect(result.selection.extentOffset, 8);
        expectSane(result, 'repeated letters');
      },
    );

    test('old text already over the limit (set in code) is cut at the end', () {
      final TextEditingValue result = formatter.formatEditUpdate(
        value('a' * 12, cursor: 12),
        value('${'a' * 12}b', cursor: 13),
      );
      // Full + typing: ignored, like Flutter's own limiter.
      expect(result.text, 'a' * 12);
      // Pasting over one selected letter: the kept old text alone is over
      // the limit, so the end is cut (the only case that cuts old text).
      final TextEditingValue replaced = formatter.formatEditUpdate(
        TextEditingValue(
          text: 'a' * 12,
          selection: const TextSelection(baseOffset: 0, extentOffset: 1),
        ),
        value('xy${'a' * 11}', cursor: 2),
      );
      expect(replaced.text, 'xy${'a' * 8}');
      expect(replaced.selection.extentOffset, 2);
      expectSane(replaced, 'over-limit old text');
    });

    test(
      'replacing a selection trims only the paste, old text after it kept',
      () {
        final TextEditingValue old = TextEditingValue(
          text: 'aaaabbbbcc',
          selection: const TextSelection(baseOffset: 4, extentOffset: 8),
        );
        final TextEditingValue result = formatter.formatEditUpdate(
          old,
          value('aaaa${'🇵🇭' * 2}cc', cursor: 12), // 4 + 8 + 2 = 14 units.
        );
        // 'bbbb' was selected, so it goes; 'aaaa' and 'cc' stay; 4 units of
        // room hold one flag.
        expect(result.text, 'aaaa🇵🇭cc'); // 4 + 4 + 2 = 10.
        expect(result.selection.extentOffset, 8);
        expectSane(result, 'replace a selection');
      },
    );

    test('a replacement that fits is left as typed', () {
      final TextEditingValue old = TextEditingValue(
        text: 'a' * limit,
        selection: const TextSelection(baseOffset: 0, extentOffset: limit),
      );
      final TextEditingValue replacement = value('😀' * 5); // exactly 10.
      expect(formatter.formatEditUpdate(old, replacement), replacement);
    });
  });

  group('the real limits used in the app', () {
    test('pet name (30): an emoji at the edge', () {
      final String fits = '${'a' * (PetLimits.name - 2)}😀';
      expect(fits.length, PetLimits.name);
      expect(PetValidators.nameValue(fits), fits);
      final String over = '${'a' * (PetLimits.name - 1)}😀';
      expect(over.length, PetLimits.name + 1);
      expect(PetValidators.nameValue(over), 'a' * (PetLimits.name - 1));
    });

    test('record notes (500): an emoji at the edge', () {
      final String fits = '${'a' * (RecordLimits.notes - 2)}😀';
      expect(fits.length, RecordLimits.notes);
      expect(PetValidators.optionalText(fits, RecordLimits.notes), fits);
      final String over = '${'a' * (RecordLimits.notes - 1)}😀';
      expect(over.length, RecordLimits.notes + 1);
      expect(
        PetValidators.optionalText(over, RecordLimits.notes),
        'a' * (RecordLimits.notes - 1),
      );
    });

    test('clinic report note (200): an emoji at the edge', () {
      // The only report text limit in lib/; the report/feedback screens are
      // still placeholders, so they have no limit constant to test.
      final String fits = '${'a' * (flagNoteLimit - 2)}😀';
      expect(fits.length, flagNoteLimit);
      expect(fitUtf16(fits, flagNoteLimit), fits);
      final String over = '${'a' * (flagNoteLimit - 1)}😀';
      expect(over.length, flagNoteLimit + 1);
      final String cut = fitUtf16(over, flagNoteLimit);
      expect(cut, 'a' * (flagNoteLimit - 1));
      _expectNoSplit(cut, flagNoteLimit, 'clinic report note');
    });
  });
}
