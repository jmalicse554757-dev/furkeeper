import 'dart:async';

/// One time budget shared by the steps of a user action.
///
/// When it runs out, the step being awaited in [run] throws a
/// [TimeoutException] and no later step starts. The step itself can't be
/// stopped (a Dart future can't be cancelled), so it may still finish in
/// the background; callers must be safe with that.
///
/// Built on a [Timer], so tests can use fake time. Always [cancel] it when
/// the action ends.
class Deadline {
  Deadline(Duration limit) {
    _timer = Timer(limit, () {
      if (!_expired.isCompleted) _expired.complete();
    });
  }

  late final Timer _timer;
  final Completer<void> _expired = Completer<void>();

  bool get isExpired => _expired.isCompleted;

  /// Waits for [step], or throws [TimeoutException] when the budget runs
  /// out first. A late error from [step] is ignored.
  Future<T> run<T>(Future<T> step) async {
    if (isExpired) throw TimeoutException('Deadline already passed');
    final Completer<T> result = Completer<T>();
    step.then(
      (T value) {
        if (!result.isCompleted) result.complete(value);
      },
      onError: (Object error, StackTrace stack) {
        if (!result.isCompleted) result.completeError(error, stack);
      },
    );
    _expired.future.then((_) {
      if (!result.isCompleted) {
        result.completeError(TimeoutException('Deadline passed'));
      }
    });
    return result.future;
  }

  void cancel() => _timer.cancel();
}
