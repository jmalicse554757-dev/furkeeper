import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/app/config/policy.dart';

void main() {
  group('resolvePolicyVersion', () {
    test('release builds always use the base version', () {
      expect(
        resolvePolicyVersion(override: '2027-01-01-test', debug: false),
        kBasePolicyVersion,
      );
    });

    test('debug without an override uses the base version', () {
      expect(resolvePolicyVersion(override: '', debug: true), kBasePolicyVersion);
    });

    test('debug uses an override that matches the Rules id format', () {
      expect(
        resolvePolicyVersion(override: '2026-11-13-test', debug: true),
        '2026-11-13-test',
      );
      expect(
        resolvePolicyVersion(override: 'A.b_c-9', debug: true),
        'A.b_c-9',
      );
    });

    test('40 characters are allowed, 41 are refused', () {
      final String forty = 'a' * 40;
      expect(resolvePolicyVersion(override: forty, debug: true), forty);
      expect(
        () => resolvePolicyVersion(override: 'a' * 41, debug: true),
        throwsStateError,
      );
    });

    test('a bad override fails at startup in debug (it is not ignored)', () {
      for (final String bad in [
        'has space',
        'a/b',
        '2026-11-13✅',
        'ünïcode',
        'two\nlines',
      ]) {
        expect(
          () => resolvePolicyVersion(override: bad, debug: true),
          throwsStateError,
          reason: '"$bad" must be refused',
        );
      }
    });

    test('release builds ignore even a bad override', () {
      expect(
        resolvePolicyVersion(override: 'has space', debug: false),
        kBasePolicyVersion,
      );
    });

    test('the version the app asks for is a valid consent id', () {
      expect(policyVersionPattern.hasMatch(currentPolicyVersion), isTrue);
      // No --dart-define in tests: the base version.
      expect(currentPolicyVersion, kBasePolicyVersion);
    });
  });
}
