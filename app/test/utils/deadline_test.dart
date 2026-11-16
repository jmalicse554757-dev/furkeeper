import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/utils/deadline.dart';

import '../helpers/track.dart';

void main() {
  test('a step that finishes in time gives its value', () async {
    final Deadline deadline = Deadline(const Duration(seconds: 30));
    addTearDown(deadline.cancel);

    expect(await deadline.run(Future.value(7)), 7);
    expect(deadline.isExpired, isFalse);
  });

  test('a step error passes through unchanged', () async {
    final Deadline deadline = Deadline(const Duration(seconds: 30));
    addTearDown(deadline.cancel);

    await expectLater(
      deadline.run(Future<void>.error(StateError('boom'))),
      throwsStateError,
    );
  });

  testWidgets('a stuck step times out at the limit, not before', (
    tester,
  ) async {
    final Deadline deadline = Deadline(const Duration(seconds: 30));
    addTearDown(deadline.cancel);
    final Track<void> step = Track(deadline.run(Completer<void>().future));

    await tester.pump(const Duration(seconds: 29));
    expect(step.done, isFalse);

    await tester.pump(const Duration(seconds: 1));
    expect(step.done, isTrue);
    expect(step.error, isA<TimeoutException>());
    expect(deadline.isExpired, isTrue);
  });

  testWidgets('steps share one budget; after it runs out none starts', (
    tester,
  ) async {
    final Deadline deadline = Deadline(const Duration(seconds: 30));
    addTearDown(deadline.cancel);

    final Track<void> first = Track(
      deadline.run(Future<void>.delayed(const Duration(seconds: 20))),
    );
    await tester.pump(const Duration(seconds: 20));
    expect(first.error, isNull);

    final Track<void> second = Track(
      deadline.run(Future<void>.delayed(const Duration(seconds: 20))),
    );
    await tester.pump(const Duration(seconds: 10));
    expect(second.error, isA<TimeoutException>());

    await expectLater(
      deadline.run(Future.value(1)),
      throwsA(isA<TimeoutException>()),
    );
    // Let the stuck step's own timer finish.
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('cancel stops the timer (nothing pending)', (tester) async {
    final Deadline deadline = Deadline(const Duration(seconds: 30));
    expect(await deadline.run(Future.value('ok')), 'ok');
    deadline.cancel();
    // testWidgets fails if a timer is still pending at the end.
  });
}
