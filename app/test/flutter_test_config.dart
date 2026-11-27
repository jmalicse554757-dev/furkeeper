import 'dart:async';

import 'package:furkeeper/ui/clinics/widgets/clinic_map.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';

/// Runs before every test file: no map tiles from the network, and Mochi
/// still (a looping animation never lets pumpAndSettle finish). The Buddy
/// motion tests turn motion back on.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  MapTiles.enabled = false;
  BuddyImage.motion = false;
  await testMain();
}
