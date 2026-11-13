/// Which outside system an error came from.
enum ServiceSource { auth, google, firestore }

/// A failure from a service, without Firebase or plugin types, so
/// repositories can map it and be tested with fakes.
///
/// [code] is the system's error code (for example `wrong-password`,
/// `canceled`, `unavailable`). It never holds personal data.
class ServiceException implements Exception {
  const ServiceException(this.source, this.code);

  final ServiceSource source;
  final String code;

  @override
  String toString() => 'ServiceException(${source.name}, $code)';
}
