import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/repositories/user/profile_name.dart';

void main() {
  group('normalizeProfileName', () {
    test('trims spaces', () {
      expect(
        normalizeProfileName('  Ana Cruz  ', 'ana@example.com'),
        'Ana Cruz',
      );
    });

    test('empty → the part of the email before @', () {
      expect(normalizeProfileName('   ', 'juan.dela@example.com'), 'juan.dela');
      expect(normalizeProfileName(null, 'juan@example.com'), 'juan');
    });

    test('51+ characters → the first 50', () {
      final String result = normalizeProfileName('a' * 51, 'x@example.com');
      expect(result, 'a' * 50);
    });

    test('exactly 50 characters stays as is', () {
      expect(normalizeProfileName('b' * 50, 'x@example.com'), 'b' * 50);
    });

    // Rules size() counts UTF-16 units: 🐶 counts as 2.
    test('49 a + emoji → 49 a (the emoji would need 51 units)', () {
      final String result = normalizeProfileName(
        '${'a' * 49}🐶🐱',
        'x@example.com',
      );
      expect(result, 'a' * 49);
      expect(result.length, lessThanOrEqualTo(50));
    });

    test('25 🐶 are kept, a 26th is dropped', () {
      expect(normalizeProfileName('🐶' * 25, 'x@example.com'), '🐶' * 25);
      expect(normalizeProfileName('🐶' * 26, 'x@example.com'), '🐶' * 25);
    });

    test('a ZWJ family emoji is never split', () {
      const String family = '👨‍👩‍👧'; // 8 UTF-16 units
      expect(
        normalizeProfileName('${'a' * 45}$family', 'x@example.com'),
        'a' * 45,
      );
    });

    test('50 accented letters are kept (1 unit each)', () {
      expect(normalizeProfileName('é' * 50, 'x@example.com'), 'é' * 50);
    });

    test('nothing usable → a fallback name', () {
      expect(normalizeProfileName('', '@example.com'), fallbackProfileName);
    });
  });

  group('resolveProfileName (retry and Google)', () {
    test('draft name first', () {
      expect(
        resolveProfileName(
          draftName: 'Draft',
          displayName: 'Display',
          email: 'e@example.com',
        ),
        'Draft',
      );
    });

    test('no draft → Auth displayName', () {
      expect(
        resolveProfileName(displayName: ' Display ', email: 'e@example.com'),
        'Display',
      );
    });

    test('no draft, no displayName → email part', () {
      expect(
        resolveProfileName(draftName: ' ', email: 'maria@example.com'),
        'maria',
      );
    });
  });
}
