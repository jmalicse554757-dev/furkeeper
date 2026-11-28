import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/repositories/sync/pending_writes.dart';
import 'package:furkeeper/ui/home/home_screen.dart';
import 'package:furkeeper/ui/offline/offline_banner.dart';

import '../../helpers/fake_connectivity.dart';
import '../../helpers/pump_app.dart';

void main() {
  testWidgets('online and nothing waiting: no banner', (tester) async {
    await pumpApp(tester);
    expect(find.text(OfflineFrame.offlineText), findsNothing);
  });

  testWidgets('offline: the banner above the screen; back online: gone', (
    tester,
  ) async {
    final FakeConnectivityService phone = FakeConnectivityService(
      online: false,
    );
    await pumpApp(tester, connectivity: phone);
    expect(find.text(OfflineFrame.offlineText), findsOneWidget);
    // The screen is still there, under the banner.
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(
      tester.getBottomLeft(find.text(OfflineFrame.offlineText)).dy,
      lessThan(tester.getTopLeft(find.byType(HomeScreen)).dy + 1),
    );

    phone.set(true);
    await tester.pumpAndSettle();
    expect(find.text(OfflineFrame.offlineText), findsNothing);
  });

  testWidgets('waiting to sync (n) and a sync error that can be closed', (
    tester,
  ) async {
    final PendingWrites pending = PendingWrites();
    await pumpApp(tester, pendingWrites: pending);
    pending.add('Mingming · Anti-rabies record');
    final int bad = pending.add('Bantay · new pet');
    pending.fail(bad, 'permission-denied');
    await tester.pumpAndSettle();

    expect(find.text(OfflineFrame.waitingText(1)), findsOneWidget);
    expect(
      find.textContaining("Couldn't sync: Bantay · new pet."),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == OfflineFrame.closeLabel,
      ),
      findsOneWidget,
    );
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(find.textContaining("Couldn't sync"), findsNothing);
    expect(find.text(OfflineFrame.waitingText(1)), findsOneWidget);
  });
}
