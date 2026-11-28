import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/services/service_exception.dart';
import 'package:furkeeper/utils/deadline.dart';

// The 30 s account-action budget at its edges.
//
// Already covered by deadline_test.dart, not repeated here: an immediate
// value, an immediate error, a stuck step timing out at 30 s (29 + 1), two
// steps sharing one budget and cancel().

void main() {
  test('the app timeout is 30 s', () {
    expect(accountActionLimit, const Duration(seconds: 30));
  });

  testWidgets('a step that answers at 29.9 s still gives its value', (
    tester,
  ) async {
    final Deadline deadline = Deadline(accountActionLimit);
    addTearDown(deadline.cancel);
    final Completer<String> step = Completer<String>();
    final Future<String> result = deadline.run(step.future);

    await tester.pump(const Duration(milliseconds: 29900));
    expect(deadline.isExpired, isFalse);

    step.complete('done at 29.9 s');
    await tester.pump();
    expect(await result, 'done at 29.9 s');
    expect(deadline.isExpired, isFalse);

    // The 0.1 s left does not matter now.
    await tester.pump(const Duration(milliseconds: 200));
    expect(deadline.isExpired, isTrue);
  });

  testWidgets('a step error at 10 s is forwarded, not a timeout', (
    tester,
  ) async {
    final Deadline deadline = Deadline(accountActionLimit);
    addTearDown(deadline.cancel);
    final Completer<int> step = Completer<int>();
    final Future<int> result = deadline.run(step.future);
    // Listen before the pump, so the error is never unhandled.
    final Future<void> check = expectLater(
      result,
      throwsA(isA<ServiceException>()),
    );

    await tester.pump(const Duration(seconds: 10));
    step.completeError(
      const ServiceException(ServiceSource.firestore, 'permission-denied'),
    );
    await tester.pump();
    await check;
    expect(deadline.isExpired, isFalse);

    // Let the 30 s timer finish so none is left pending.
    await tester.pump(const Duration(seconds: 20));
  });

  testWidgets('an error after the deadline is ignored', (tester) async {
    final Deadline deadline = Deadline(accountActionLimit);
    addTearDown(deadline.cancel);
    final Completer<int> step = Completer<int>();
    final Future<int> result = deadline.run(step.future);
    final Future<void> check = expectLater(
      result,
      throwsA(isA<TimeoutException>()),
    );

    await tester.pump(const Duration(seconds: 30));
    await check;

    // The step still fails in the background: nothing is thrown twice.
    step.completeError(StateError('late'));
    await tester.pump();
    expect(deadline.isExpired, isTrue);
  });

  testWidgets('a step that starts after the deadline fails at once', (
    tester,
  ) async {
    final Deadline deadline = Deadline(accountActionLimit);
    addTearDown(deadline.cancel);
    final Future<void> stuck = deadline.run(Completer<void>().future);
    final Future<void> check = expectLater(
      stuck,
      throwsA(isA<TimeoutException>()),
    );

    await tester.pump(const Duration(seconds: 30));
    await check;

    final Stopwatch watch = Stopwatch()..start();
    await expectLater(
      deadline.run(Future<void>.delayed(const Duration(seconds: 5))),
      throwsA(isA<TimeoutException>()),
    );
    watch.stop();
    expect(watch.elapsed, lessThan(const Duration(seconds: 1)));
    // Let the 5 s timer finish so no timer is pending.
    await tester.pump(const Duration(seconds: 5));
  });
}
