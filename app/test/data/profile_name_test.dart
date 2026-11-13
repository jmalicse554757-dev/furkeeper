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

    test('an emoji at the cut is not split', () {
      final String name = '${'a' * 49}🐶🐱';
      final String result = normalizeProfileName(name, 'x@example.com');
      expect(result.runes.length, 50);
      expect(result, '${'a' * 49}🐶');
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
