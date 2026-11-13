import 'dart:async';

/// The current value, then every later change, with nothing lost in
/// between.
///
/// [changes] is listened to *before* [current] runs; changes that arrive
/// while [current] is still loading are held and sent right after it.
/// (An `async*` "yield current; yield* changes" can drop those.)
Stream<T> currentThenChanges<T>(
  FutureOr<T> Function() current,
  Stream<T> changes,
) {
  late final StreamController<T> controller;
  StreamSubscription<T>? subscription;

  controller = StreamController<T>(
    onListen: () {
      final List<T> held = [];
      bool currentSent = false;

      subscription = changes.listen(
        (T value) => currentSent ? controller.add(value) : held.add(value),
        onError: controller.addError,
      );

      void flush() {
        currentSent = true;
        held.forEach(controller.add);
        held.clear();
      }

      Future<T>.sync(current).then(
        (T value) {
          if (controller.isClosed) return;
          controller.add(value);
          flush();
        },
        onError: (Object error, StackTrace stack) {
          if (controller.isClosed) return;
          controller.addError(error, stack);
          flush();
        },
      );
    },
    onCancel: () => subscription?.cancel(),
  );
  return controller.stream;
}
