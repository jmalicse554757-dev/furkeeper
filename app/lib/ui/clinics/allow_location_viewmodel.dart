import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/repositories/location/location_repository.dart';
import 'package:furkeeper/data/services/location_service.dart';

/// Allow location (screen 16): either button counts as "shown".
class AllowLocationViewModel extends ChangeNotifier {
  AllowLocationViewModel({required this._location});

  final LocationRepository _location;
  bool _busy = false;

  bool get busy => _busy;

  /// "Use my location": the system dialog.
  Future<LocationAccess> useMyLocation() => _run(_location.request);

  /// "Not now" / Back: the map uses the place list.
  Future<void> notNow() => _run(_location.markExplainerShown);

  Future<T> _run<T>(Future<T> Function() action) async {
    _busy = true;
    notifyListeners();
    try {
      return await action();
    } finally {
      _busy = false;
      notifyListeners();
    }
  }
}
