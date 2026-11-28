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

/// 1, 2, 4, 8, 16, then 30 s between retries.
Duration retryBackoff(int attempt) {
  final int seconds = 1 << attempt.clamp(0, 5);
  return Duration(seconds: seconds > 30 ? 30 : seconds);
}

/// M11: a Firestore stream ends after an error. This one doesn't: it
/// forwards the error, then opens the stream again after [backoff] (1, 2,
/// 4 … 30 s by default), or at once when [wake] fires (back online).
/// Cancelling stops everything.
Stream<T> resubscribing<T>(
  Stream<T> Function() open, {
  Stream<void>? wake,
  Duration Function(int attempt)? backoff,
}) {
  final Duration Function(int) wait = backoff ?? retryBackoff;
  late final StreamController<T> controller;
  StreamSubscription<T>? sub;
  StreamSubscription<void>? wakeSub;
  Timer? timer;
  int attempt = 0;
  bool closed = false;

  void connect() {
    timer?.cancel();
    timer = null;
    sub?.cancel();
    sub = open().listen(
      (T value) {
        attempt = 0; // a value = the stream works again
        controller.add(value);
      },
      onError: (Object error, StackTrace stack) {
        controller.addError(error, stack);
        sub?.cancel();
        sub = null;
        if (closed) return;
        timer = Timer(wait(attempt++), connect);
      },
      onDone: () {
        if (!closed) controller.close();
      },
    );
  }

  controller = StreamController<T>(
    onListen: () {
      connect();
      wakeSub = wake?.listen((_) {
        // Only a stopped stream (waiting for its retry) opens again now.
        if (sub == null && !closed) connect();
      });
    },
    onCancel: () {
      closed = true;
      timer?.cancel();
      wakeSub?.cancel();
      return sub?.cancel();
    },
  );
  return controller.stream;
}
