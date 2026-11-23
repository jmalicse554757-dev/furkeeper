import 'package:furkeeper/data/services/location_service.dart';

/// In-memory [LocationService].
class FakeLocationService implements LocationService {
  FakeLocationService({
    this.now = LocationAccess.denied,
    this.afterRequest = LocationAccess.granted,
    this.position = (7.0731, 125.6128),
  });

  /// What [access] answers.
  LocationAccess now;

  /// What the system dialog answers.
  LocationAccess afterRequest;
  (double, double)? position;
  final Map<String, int> calls = {};

  void _call(String n) => calls.update(n, (v) => v + 1, ifAbsent: () => 1);

  @override
  Future<LocationAccess> access() async => now;

  @override
  Future<LocationAccess> request() async {
    _call('request');
    now = afterRequest;
    return now;
  }

  @override
  Future<(double, double)?> current() async {
    _call('current');
    return now == LocationAccess.granted ? position : null;
  }

  @override
  Future<void> openSettings() async => _call('openSettings');
}
