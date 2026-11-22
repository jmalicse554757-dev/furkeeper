import 'package:furkeeper/data/services/local_prefs_service.dart';
import 'package:furkeeper/data/services/location_service.dart';

/// The phone's location for the vet map (BR-23: on the phone only, never
/// saved or sent), plus whether Allow location (16) was shown.
class LocationRepository {
  LocationRepository({required this._service, required this._prefs});

  static const String explainerKey = 'location.explainerShown';

  final LocationService _service;
  final LocalPrefsService _prefs;

  Future<LocationAccess> access() async {
    try {
      return await _service.access();
    } on Object {
      return LocationAccess.denied;
    }
  }

  /// Marks the explainer shown, then the system dialog.
  Future<LocationAccess> request() async {
    await markExplainerShown();
    try {
      return await _service.request();
    } on Object {
      return LocationAccess.denied;
    }
  }

  /// Null when the position can't be read (then the place list is used).
  Future<(double, double)?> current() async {
    try {
      return await _service.current();
    } on Object {
      return null;
    }
  }

  Future<void> openSettings() => _service.openSettings();

  Future<bool> explainerShown() async {
    try {
      return await _prefs.getBool(explainerKey) ?? false;
    } on Object {
      return false;
    }
  }

  Future<void> markExplainerShown() async {
    try {
      await _prefs.setBool(explainerKey, true);
    } on Object {
      // Shown again next time; harmless.
    }
  }
}
