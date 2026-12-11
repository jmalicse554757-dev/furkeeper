/// A caught error a repository recovered from, in a form safe to send to
/// Crashlytics: it carries the operation name and the error's runtime type
/// only, never the error message, so no pet name, email or record text can
/// leak into a crash report (15.7). The stack trace sent alongside is code
/// locations, which hold no user data.
class NonFatalReport implements Exception {
  NonFatalReport(this.operation, Object error)
    : errorType = error.runtimeType.toString();

  /// A short, fixed label for the failed step, e.g. 'reminders_schedule'.
  final String operation;

  /// The caught error's runtime type, e.g. 'TimeoutException'.
  final String errorType;

  @override
  String toString() => 'NonFatal: $operation failed ($errorType)';
}
