import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/utils/validators.dart';

void main() {
  test('name: blank after trim is rejected', () {
    expect(Validators.name('   '), isNotNull);
    expect(Validators.name(''), isNotNull);
    expect(Validators.name(' Ana '), isNull);
  });

  test('email: looks like an email', () {
    expect(Validators.email('ana@example.com'), isNull);
    expect(Validators.email('  ana@example.com  '), isNull);
    for (final String bad in ['', 'ana', 'ana@', '@example.com', 'a b@x.com']) {
      expect(Validators.email(bad), isNotNull, reason: bad);
    }
  });

  test('new password: same rule as the Firebase policy (BR-03)', () {
    expect(Validators.newPassword('abcdefg1'), isNull);
    expect(Validators.newPassword('abcdef1'), Validators.passwordHelp); // 7
    expect(Validators.newPassword('ABCDEFG1'), Validators.passwordHelp);
    expect(Validators.newPassword('abcdefgh'), Validators.passwordHelp);
    expect(
      Validators.passwordHelp,
      '8+ characters, with a lowercase letter and a number.',
    );
  });

  test('the name limit matches the Rules (50)', () {
    expect(Validators.maxNameLength, 50);
  });

  test('password checklist (B2): each check on its own, policy order', () {
    List<bool> met(String v) => [
      for (final c in Validators.passwordChecks(v)) c.met,
    ];
    expect(
      [for (final c in Validators.passwordChecks('')) c.label],
      ['8+ characters', 'A lowercase letter', 'A number'],
    );
    expect(met(''), [false, false, false]);
    expect(met('a'), [false, true, false]);
    expect(met('7'), [false, false, true]);
    expect(met('ABCDEFGH'), [true, false, false]);
    expect(met('abcdefg1'), [true, true, true]);
    // Emoji count as 2 UTF-16 units each, like Firebase (4 × 🐶 = 8).
    expect(met('🐶🐶🐶🐶'), [true, false, false]);
    // All three met ⇔ the policy is met.
    for (final String v in ['', 'abc1', 'abcdefgh', 'ABCDEFG1', 'abcdefg1']) {
      expect(
        !met(v).contains(false),
        Validators.meetsPasswordPolicy(v),
        reason: v,
      );
    }
  });
}
