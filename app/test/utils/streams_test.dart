import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/utils/streams.dart';

void main() {
  test('sends the current value, then changes', () async {
    final StreamController<int> changes = StreamController.broadcast();
    final List<int> seen = [];
    final sub = currentThenChanges(() => 1, changes.stream).listen(seen.add);
    addTearDown(sub.cancel);

    await pumpEventQueue();
    changes.add(2);
    await pumpEventQueue();

    expect(seen, [1, 2]);
  });

  test('a change during a slow current read is kept, after it', () async {
    final StreamController<bool> changes = StreamController.broadcast();
    final Completer<bool> read = Completer<bool>();
    final List<bool> seen = [];
    final sub = currentThenChanges(
      () => read.future,
      changes.stream,
    ).listen(seen.add);
    addTearDown(sub.cancel);
    await pumpEventQueue();

    changes.add(true); // arrives while the read is still running
    read.complete(false);
    await pumpEventQueue();

    expect(seen, [false, true]);
  });

  test(
    'a failing current read is sent as an error, changes still flow',
    () async {
      final StreamController<int> changes = StreamController.broadcast();
      final List<Object> events = [];
      final sub = currentThenChanges<int>(
        () => Future.error(StateError('read failed')),
        changes.stream,
      ).listen(events.add, onError: events.add);
      addTearDown(sub.cancel);
      await pumpEventQueue();

      changes.add(5);
      await pumpEventQueue();

      expect(events, [isA<StateError>(), 5]);
    },
  );
}
