/// Watches a future that a test starts but doesn't await (for example
/// one that only finishes when fake time passes).
class Track<T> {
  Track(Future<T> future) {
    future.then(
      (T value) {
        _value = value;
        _done = true;
      },
      onError: (Object error) {
        this.error = error;
        _done = true;
      },
    );
  }

  T? _value;
  bool _done = false;
  Object? error;

  bool get done => _done;

  T get value {
    if (!_done) throw StateError('Not finished yet');
    return _value as T;
  }
}
