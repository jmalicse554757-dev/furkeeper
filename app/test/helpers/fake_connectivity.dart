import 'dart:async';

import 'package:furkeeper/data/services/connectivity_service.dart';

/// Online by default; tests flip [online] with [set].
class FakeConnectivityService implements ConnectivityService {
  FakeConnectivityService({this._online = true});

  bool _online;
  final StreamController<bool> _changes = StreamController<bool>.broadcast();

  void set(bool online) {
    _online = online;
    _changes.add(online);
  }

  @override
  Future<bool> online() async => _online;

  @override
  Stream<bool> watchOnline() => _changes.stream;
}
