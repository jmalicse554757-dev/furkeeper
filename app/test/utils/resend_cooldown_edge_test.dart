import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/utils/resend_cooldown.dart';

// The 60 s resend wait at its edges.
//
// Already covered by resend_cooldown_test.dart, not repeated here: the 60 → 59
// → 0 countdown with 61 notifications, a resend after it finished, and
// dispose at the start.

void main() {
  test('the wait is 60 s', () {
    expect(ResendCooldown.defaultLength, const Duration(seconds: 60));
    expect(ResendCooldown().length, const Duration(seconds: 60));
  });

  testWidgets('still blocked at 59 s, works at 60 s', (tester) async {
    final ResendCooldown cooldown = ResendCooldown();
    addTearDown(cooldown.dispose);
    cooldown.start();

    await tester.pump(const Duration(seconds: 59));
    expect(cooldown.active, isTrue);
    expect(cooldown.secondsLeft, 1);
    expect(cooldown.status, 'Resend in 1 s');

    await tester.pump(const Duration(seconds: 1));
    expect(cooldown.active, isFalse);
    expect(cooldown.secondsLeft, 0);
    expect(cooldown.status, '');
  });

  testWidgets('closing and reopening the sheet keeps the remaining time', (
    tester,
  ) async {
    final ResendCooldown cooldown = ResendCooldown();
    addTearDown(cooldown.dispose);
    cooldown.start();
    await tester.pump(const Duration(seconds: 20));

    // The sheet is rebuilt and reads the same object.
    expect(cooldown.secondsLeft, 40);
    expect(cooldown.status, 'Resend in 40 s');

    await tester.pump(const Duration(seconds: 40));
    expect(cooldown.active, isFalse);
  });

  testWidgets('starting again restarts the whole 60 s', (tester) async {
    final ResendCooldown cooldown = ResendCooldown();
    addTearDown(cooldown.dispose);
    cooldown.start();
    await tester.pump(const Duration(seconds: 10));
    expect(cooldown.secondsLeft, 50);

    cooldown.start(again: true);
    expect(cooldown.secondsLeft, 60);
    expect(cooldown.status, 'Sent again · Resend in 60 s');
    await tester.pump(const Duration(seconds: 60));
  });

  testWidgets('"Sent again" stays after a later plain start', (tester) async {
    final ResendCooldown cooldown = ResendCooldown();
    addTearDown(cooldown.dispose);
    cooldown.start(again: true);
    await tester.pump(const Duration(seconds: 60));

    cooldown.start(); // another email, not marked as a resend
    expect(cooldown.sentAgain, isTrue, reason: 'never reset by the code');
    expect(cooldown.status, 'Sent again · Resend in 60 s');
    await tester.pump(const Duration(seconds: 60));
  });

  testWidgets('the count never goes below zero', (tester) async {
    final ResendCooldown cooldown = ResendCooldown(
      length: const Duration(seconds: 3),
    );
    addTearDown(cooldown.dispose);
    cooldown.start();
    await tester.pump(const Duration(seconds: 10));
    expect(cooldown.secondsLeft, 0);
    expect(cooldown.active, isFalse);
    expect(cooldown.status, '');
  });

  testWidgets('disposing in the middle of the count stops it', (tester) async {
    final ResendCooldown cooldown = ResendCooldown()..start();
    await tester.pump(const Duration(seconds: 5));
    cooldown.dispose();
    await tester.pump(const Duration(seconds: 60));
    // testWidgets fails if a timer or a notify-after-dispose is left.
  });
}
