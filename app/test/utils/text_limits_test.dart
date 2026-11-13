import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/utils/text_limits.dart';

/// Rules size() counts UTF-16 units: 🐶 = 2, é = 1 (emulator probe).
void main() {
  group('fitUtf16', () {
    test('fits already → unchanged', () {
      expect(fitUtf16('Ana', 50), 'Ana');
      expect(fitUtf16('a' * 50, 50), 'a' * 50);
    });

    test('Latin: cut to 50', () {
      expect(fitUtf16('a' * 60, 50), 'a' * 50);
      expect(fitUtf16('é' * 60, 50), 'é' * 50);
    });

    test('emoji count as 2: 25 🐶 fit in 50 units', () {
      final String result = fitUtf16('🐶' * 30, 50);
      expect(result, '🐶' * 25);
      expect(result.length, 50);
    });

    test('49 a + 🐶 → 49 a (no half emoji)', () {
      expect(fitUtf16('${'a' * 49}🐶', 50), 'a' * 49);
    });

    test('a ZWJ family emoji is never split', () {
      const String family = '👨‍👩‍👧'; // 8 UTF-16 units, one character
      expect(family.length, 8);
      final String result = fitUtf16('${'a' * 45}$family', 50);
      expect(result, 'a' * 45);
      expect(fitUtf16('${'a' * 42}$family', 50), '${'a' * 42}$family');
    });

    test('a flag and a combining accent stay whole', () {
      const String flag = '🇵🇭'; // 4 units
      const String eAcute = 'é'; // 2 units, one character
      expect(fitUtf16('${'a' * 48}$flag', 50), 'a' * 48);
      expect(fitUtf16('${'a' * 49}$eAcute', 50), 'a' * 49);
    });
  });

  group('Utf16LengthLimitingFormatter', () {
    const Utf16LengthLimitingFormatter formatter = Utf16LengthLimitingFormatter(
      50,
    );

    TextEditingValue value(String text) => TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );

    test('lets text up to the limit through', () {
      expect(
        formatter.formatEditUpdate(value(''), value('a' * 50)).text,
        'a' * 50,
      );
    });

    test('a paste over the limit is cut at whole characters', () {
      final TextEditingValue result = formatter.formatEditUpdate(
        value(''),
        value('🐶' * 60),
      );
      expect(result.text, '🐶' * 25);
      expect(result.selection.extentOffset, 50);
    });

    test('when already full, extra typing is ignored', () {
      final TextEditingValue full = value('a' * 50);
      expect(formatter.formatEditUpdate(full, value('${'a' * 50}🐶')), full);
    });

    test('pasting over a selection in a full field is cut, not ignored', () {
      final TextEditingValue selectedAll = TextEditingValue(
        text: 'a' * 50,
        selection: const TextSelection(baseOffset: 0, extentOffset: 50),
      );
      expect(
        formatter.formatEditUpdate(selectedAll, value('🐶' * 60)).text,
        '🐶' * 25,
      );
    });
  });
}
