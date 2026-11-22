import 'dart:async';

import 'package:furkeeper/ui/clinics/widgets/clinic_map.dart';

/// Runs before every test file: no map tiles from the network in tests.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  MapTiles.enabled = false;
  await testMain();
}
