import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/app/config/policy.dart';

void main() {
  test('no override → the committed version', () {
    expect(resolvePolicyVersion(override: '', debug: true), kBasePolicyVersion);
    expect(currentPolicyVersion, kBasePolicyVersion); // tests set no define
  });

  test('release builds ignore the override, even a valid one', () {
    expect(
      resolvePolicyVersion(override: '2026-11-13-test', debug: false),
      kBasePolicyVersion,
    );
    expect(
      resolvePolicyVersion(override: 'not valid!', debug: false),
      kBasePolicyVersion,
    );
  });

  test('debug + valid override → the override', () {
    expect(
      resolvePolicyVersion(override: '2026-11-13-test', debug: true),
      '2026-11-13-test',
    );
  });

  test('debug + invalid override → fails fast', () {
    for (final String bad in ['has space', 'a/b', 'x' * 41, 'ok!']) {
      expect(
        () => resolvePolicyVersion(override: bad, debug: true),
        throwsStateError,
        reason: bad,
      );
    }
  });

  test('the base version matches the Rules id pattern', () {
    expect(policyVersionPattern.hasMatch(kBasePolicyVersion), isTrue);
  });
}
