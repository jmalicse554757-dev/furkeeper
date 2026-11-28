import 'package:connectivity_plus/connectivity_plus.dart';

/// Whether the phone has a network (connectivity_plus). A network doesn't
/// prove internet, so the app treats "online" as "worth trying"; offline
/// is certain. No logic here.
abstract interface class ConnectivityService {
  Future<bool> online();
  Stream<bool> watchOnline();
}

class PlusConnectivityService implements ConnectivityService {
  PlusConnectivityService({Connectivity? connectivity})
    : _c = connectivity ?? Connectivity();

  final Connectivity _c;

  static bool _hasNetwork(List<ConnectivityResult> r) =>
      r.any((x) => x != ConnectivityResult.none);

  @override
  Future<bool> online() async {
    try {
      return _hasNetwork(await _c.checkConnectivity());
    } on Object {
      return true; // unknown: don't claim offline
    }
  }

  @override
  Stream<bool> watchOnline() =>
      _c.onConnectivityChanged.map(_hasNetwork).distinct();
}
