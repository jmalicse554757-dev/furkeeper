import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/data/repositories/sync/connection_status.dart';
import 'package:furkeeper/data/repositories/sync/pending_writes.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/ui/offline/no_internet_view.dart';
import 'package:furkeeper/ui/onboarding/splash_viewmodel.dart';

import '../../helpers/fake_connectivity.dart';
import '../../helpers/fake_session.dart';

void main() {
  group('M11: Splash offline fallback', () {
    late FakeConnectivityService phone;
    late ConnectionStatus connection;
    late FakeSession session;
    late SplashViewModel vm;

    Future<void> make({bool online = false}) async {
      phone = FakeConnectivityService(online: online);
      connection = ConnectionStatus(service: phone);
      session = FakeSession(status: SessionStatus.loading);
      vm = SplashViewModel(
        session: session,
        minDisplay: Duration.zero,
        connection: connection,
        offlineAfter: const Duration(milliseconds: 20),
      );
      addTearDown(() {
        vm.dispose();
        connection.dispose();
      });
      await Future<void>.delayed(Duration.zero);
      vm.start.execute();
    }

    test(
      'offline and the session unknown after the wait → No internet',
      () async {
        await make();
        expect(vm.showOffline, isFalse); // not before the wait
        await Future<void>.delayed(const Duration(milliseconds: 40));
        expect(vm.showOffline, isTrue);
      },
    );

    test('online: never (Splash keeps waiting for the server)', () async {
      await make(online: true);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(vm.showOffline, isFalse);
    });

    test(
      'Try again while back online → hides it; the session then decides',
      () async {
        await make();
        await Future<void>.delayed(const Duration(milliseconds: 40));
        phone.set(true);
        await vm.retry();
        expect(vm.showOffline, isFalse);
        session.status = SessionStatus.signedOut;
        await Future<void>.delayed(Duration.zero);
        expect(vm.start.completed, isTrue);
      },
    );
  });

  testWidgets('No internet (29): worried Mochi, waiting list, Try again', (
    tester,
  ) async {
    final PendingWrites pending = PendingWrites()
      ..add('Mingming · Anti-rabies record');
    int tries = 0;
    await tester.pumpWidget(
      ChangeNotifierProvider<PendingWrites>.value(
        value: pending,
        child: MaterialApp(
          home: Scaffold(body: NoInternetView(onTryAgain: () => tries++)),
        ),
      ),
    );
    expect(find.text(NoInternetView.title), findsOneWidget);
    expect(find.text('WAITING TO SYNC (1)'), findsOneWidget);
    expect(find.text('Saved on phone'), findsOneWidget);
    expect(find.text(NoInternetView.clinics), findsNothing); // before sign-in
    await tester.tap(find.text(NoInternetView.tryAgain));
    expect(tries, 1);
  });
}
