import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/sync/pending_writes.dart';
import 'package:furkeeper/ui/offline/offline_banner.dart';

import '../helpers/fake_connectivity.dart';
import '../helpers/pump_app.dart';

/// F25: the M11 steps of docs/handoff/Final_phone_check.md that do not need a
/// real phone. Two phones at 19/20 pets and a real server sync need a real
/// phone.

/// Offline from the start.
FakeConnectivityService _offline() => FakeConnectivityService()..set(false);

void main() {
  // ---------- A) Offline banner and waiting to sync (BR-38) ----------

  testWidgets('M11-A1 offline shows the banner above the screen', (
    tester,
  ) async {
    await pumpApp(
      tester,
      petRepository: PetRepositoryFake(),
      connectivity: _offline(),
    );
    await tester.pumpAndSettle();

    expect(find.text(OfflineFrame.offlineText), findsOneWidget);
  });

  testWidgets('M11-A2 pending changes are counted in the banner', (
    tester,
  ) async {
    final PendingWrites pending = PendingWrites()
      ..add('Add record for Bantay')
      ..add('Add pet Bantay');
    await pumpApp(
      tester,
      petRepository: PetRepositoryFake(),
      connectivity: _offline(),
      pendingWrites: pending,
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Waiting to sync (2 changes)'), findsOneWidget);
  });

  testWidgets('M11-A3 coming back online hides the banner', (tester) async {
    final FakeConnectivityService connectivity = _offline();
    await pumpApp(
      tester,
      petRepository: PetRepositoryFake(),
      connectivity: connectivity,
    );
    await tester.pumpAndSettle();
    expect(find.text(OfflineFrame.offlineText), findsOneWidget);

    connectivity.set(true);
    await tester.pumpAndSettle();

    expect(find.text(OfflineFrame.offlineText), findsNothing);
  });

}
