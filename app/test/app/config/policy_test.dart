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

  test(
    'policyAccepted: same or newer counts; older or empty does not (F17)',
    () {
      expect(policyAccepted('2026-11-12', '2026-11-12'), isTrue);
      expect(policyAccepted('2099-01-01', '2026-11-12'), isTrue);
      expect(policyAccepted('2026-11-13-test', '2026-11-13'), isTrue);
      expect(policyAccepted('2026-11-11', '2026-11-12'), isFalse);
      expect(policyAccepted('2025-12-31', '2026-01-01'), isFalse);
      expect(policyAccepted('', '2026-11-12'), isFalse);
      expect(policyAccepted(currentPolicyVersion), isTrue);
    },
  );

  test('the privacy officer address is the real one, not a placeholder', () {
    expect(privacyOfficerEmail, 'furkeeper6@gmail.com');
    expect(privacyOfficerEmail, isNot(contains('example')));
  });
}
