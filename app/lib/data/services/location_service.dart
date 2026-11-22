import 'package:geolocator/geolocator.dart';

/// What the phone allows for location.
enum LocationAccess { granted, denied, deniedForever, serviceOff }

/// The phone's location (geolocator). Used only while the map is open and
/// never saved or sent anywhere (BR-23). No logic here.
abstract interface class LocationService {
  Future<LocationAccess> access();

  /// The system location dialog.
  Future<LocationAccess> request();

  /// The current position, or null when it can't be read in time.
  Future<(double, double)?> current();

  /// Opens the app's settings (after "don't ask again").
  Future<void> openSettings();
}

class GeolocatorLocationService implements LocationService {
  static LocationAccess _from(LocationPermission p) => switch (p) {
    LocationPermission.always ||
    LocationPermission.whileInUse => LocationAccess.granted,
    LocationPermission.deniedForever => LocationAccess.deniedForever,
    _ => LocationAccess.denied,
  };

  @override
  Future<LocationAccess> access() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return LocationAccess.serviceOff;
    }
    return _from(await Geolocator.checkPermission());
  }

  @override
  Future<LocationAccess> request() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return LocationAccess.serviceOff;
    }
    return _from(await Geolocator.requestPermission());
  }

  @override
  Future<(double, double)?> current() async {
    try {
      // Android's own LocationManager, not Google Play services' fused
      // provider: no "Location Accuracy" prompt from Google (RA 10173).
      final Position p = await Geolocator.getCurrentPosition(
        locationSettings: AndroidSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: const Duration(seconds: 15),
          forceLocationManager: true,
        ),
      );
      return (p.latitude, p.longitude);
    } on Object {
      final Position? last = await Geolocator.getLastKnownPosition(
        forceAndroidLocationManager: true,
      );
      return last == null ? null : (last.latitude, last.longitude);
    }
  }

  @override
  Future<void> openSettings() => Geolocator.openAppSettings();
}
