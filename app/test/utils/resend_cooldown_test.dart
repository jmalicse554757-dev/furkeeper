import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/utils/resend_cooldown.dart';

void main() {
  testWidgets('counts down from 60 once a second, then stops', (tester) async {
    final ResendCooldown cooldown = ResendCooldown();
    addTearDown(cooldown.dispose);
    int changes = 0;
    cooldown.addListener(() => changes++);

    expect(cooldown.active, isFalse);
    expect(cooldown.status, '');

    cooldown.start();
    expect(cooldown.secondsLeft, 60);
    expect(cooldown.status, 'Resend in 60 s');
    expect(cooldown.sentAgain, isFalse);

    await tester.pump(const Duration(seconds: 1));
    expect(cooldown.status, 'Resend in 59 s');

    await tester.pump(const Duration(seconds: 59));
    expect(cooldown.secondsLeft, 0);
    expect(cooldown.active, isFalse);
    expect(cooldown.status, '');
    expect(changes, 61); // start + 60 ticks

    await tester.pump(const Duration(seconds: 5));
    expect(changes, 61); // timer stopped
  });

  testWidgets('a resend says "Sent again" and restarts the wait', (
    tester,
  ) async {
    final ResendCooldown cooldown = ResendCooldown();
    addTearDown(cooldown.dispose);

    cooldown.start();
    await tester.pump(const Duration(seconds: 60));
    cooldown.start(again: true);

    expect(cooldown.sentAgain, isTrue);
    expect(cooldown.status, 'Sent again · Resend in 60 s');
    await tester.pump(const Duration(seconds: 60));
  });

  testWidgets('dispose stops the timer', (tester) async {
    final ResendCooldown cooldown = ResendCooldown()..start();
    cooldown.dispose();
    // testWidgets fails if a timer is still pending at the end.
  });
}
