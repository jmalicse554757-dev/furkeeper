import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/utils/streams.dart';

void main() {
  test('backoff: 1, 2, 4, 8, 16, then 30 s', () {
    expect(
      [for (int i = 0; i < 8; i++) retryBackoff(i).inSeconds],
      [1, 2, 4, 8, 16, 30, 30, 30],
    );
  });

  test(
    'M11: after an error the stream opens again (no screen stuck)',
    () async {
      int opened = 0;
      final List<StreamController<int>> sources = [];
      final List<Object> seen = [];
      final StreamSubscription<int> sub = resubscribing<int>(
        () {
          opened++;
          final StreamController<int> c = StreamController<int>();
          sources.add(c);
          return c.stream;
        },
        backoff: (_) => const Duration(milliseconds: 5),
      ).listen(seen.add, onError: (Object e) => seen.add('error:$e'));
      await Future<void>.delayed(Duration.zero);
      sources.last.add(1);
      sources.last.addError('unavailable');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(opened, 2);
      sources.last.add(2);
      await Future<void>.delayed(Duration.zero);
      expect(seen, [1, 'error:unavailable', 2]);
      await sub.cancel();
    },
  );

  test('back online (wake) opens a stopped stream at once', () async {
    int opened = 0;
    final StreamController<void> wake = StreamController<void>.broadcast();
    final StreamSubscription<int> sub = resubscribing<int>(
      () {
        opened++;
        return Stream<int>.error('offline');
      },
      wake: wake.stream,
      backoff: (_) => const Duration(hours: 1),
    ).listen((_) {}, onError: (_) {});
    await Future<void>.delayed(Duration.zero);
    expect(opened, 1);
    wake.add(null);
    await Future<void>.delayed(Duration.zero);
    expect(opened, 2);
    await sub.cancel();
    await wake.close();
  });

  test('cancel stops retries', () async {
    int opened = 0;
    final StreamSubscription<int> sub = resubscribing<int>(
      () {
        opened++;
        return Stream<int>.error('x');
      },
      backoff: (_) => const Duration(milliseconds: 5),
    ).listen((_) {}, onError: (_) {});
    await Future<void>.delayed(Duration.zero);
    await sub.cancel();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(opened, 1);
  });
}
