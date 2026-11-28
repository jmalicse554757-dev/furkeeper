import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/services/connectivity_service.dart';

/// M11: online or offline right now (BR-38), for the offline banner, the
/// No internet screen and stream retries. Starts "online" so nothing
/// flashes before the first check.
class ConnectionStatus extends ChangeNotifier {
  ConnectionStatus({required this._service}) {
    unawaited(_start());
  }

  final ConnectivityService _service;
  StreamSubscription<bool>? _sub;
  bool _online = true;
  bool _disposed = false;

  bool get online => _online;

  /// Fires once each time the phone comes back online (streams retry).
  Stream<void> get backOnline => _back.stream;
  final StreamController<void> _back = StreamController<void>.broadcast();

  Future<void> _start() async {
    _set(await _service.online());
    if (_disposed) return;
    _sub = _service.watchOnline().listen(_set);
  }

  /// Checks again now (Try again on the No internet screen).
  Future<bool> recheck() async {
    _set(await _service.online());
    return _online;
  }

  void _set(bool online) {
    if (_disposed || online == _online) return;
    _online = online;
    if (online) _back.add(null);
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    _back.close();
    super.dispose();
  }
}
