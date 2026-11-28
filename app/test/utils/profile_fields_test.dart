import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/utils/profile_fields.dart';

/// Same cases as firebase/tests/account.test.mjs (phone + city, MP 11).
void main() {
  group('phone', () {
    test('accepts PH formats and exactly 20 characters', () {
      for (final String ok in [
        '0917 123 4521',
        '+63 917-123-4521',
        '(082) 123-4567',
        '0' * 20,
      ]) {
        expect(phonePattern.hasMatch(ok), isTrue, reason: ok);
        expect(phoneError(ok), isNull, reason: ok);
      }
    });

    test('refuses 21 characters, letters and emoji', () {
      for (final String bad in ['0' * 21, '0917 CALL ME', '0917🐶']) {
        expect(phonePattern.hasMatch(bad), isFalse, reason: bad);
        expect(phoneError(bad), isNotNull, reason: bad);
      }
    });

    test('empty is optional: removed, no error', () {
      expect(normalizedPhone('   '), isNull);
      expect(normalizedPhone(null), isNull);
      expect(phoneError(''), isNull);
      expect(normalizedPhone(' 0917 '), '0917');
    });

    test('typing filter allows only the phone characters', () {
      expect(phoneCharacters.hasMatch('5'), isTrue);
      expect(phoneCharacters.hasMatch('+'), isTrue);
      expect(phoneCharacters.hasMatch('a'), isFalse);
    });
  });

  group('city', () {
    test('60 UTF-16 units kept; cut at whole emoji; empty removed', () {
      expect(normalizedCity('a' * 60), 'a' * 60);
      expect(normalizedCity('a' * 61), 'a' * 60);
      expect(normalizedCity('🐶' * 31), '🐶' * 30); // 62 → 60 units
      expect(normalizedCity('  '), isNull);
      expect(normalizedCity(' Davao City '), 'Davao City');
    });
  });

  test('settings time is HH:MM, 24-hour', () {
    expect(settingsTimePattern.hasMatch('08:00'), isTrue);
    expect(settingsTimePattern.hasMatch('23:59'), isTrue);
    expect(settingsTimePattern.hasMatch('8:00'), isFalse);
    expect(settingsTimePattern.hasMatch('24:00'), isFalse);
  });
}
