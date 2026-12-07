import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/ui/onboarding/widgets/buddy_parade.dart';
import 'package:furkeeper/data/repositories/sync/connection_status.dart';
import 'package:furkeeper/data/repositories/sync/pending_writes.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/ui/home/home_screen.dart';
import 'package:furkeeper/ui/offline/no_internet_view.dart';
import 'package:furkeeper/ui/onboarding/splash_viewmodel.dart';

import '../../helpers/fake_connectivity.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

// M11 edge cases for Splash and No internet (29).
//
// Already covered by splash_viewmodel_test.dart, splash_viewmodel_offline_test
// .dart and splash_screen_test.dart, not repeated here: the four destinations,
// the exact 2.0 s minimum, waiting for the session after it, dispose while
// waiting, the 1.2 s onboarding timeout, No internet after the wait, online
// never, Try again while back online, the waiting-to-sync list, the fade and
// BR-30 with reduce motion (the Splash has no other motion to reduce).

/// A view model whose 8 s fallback is timed by the test's fake clock.
class _Splash {
  _Splash({
    required bool online,
    SessionStatus status = SessionStatus.loading,
    Duration offlineAfter = SplashViewModel.defaultOfflineAfter,
  }) : phone = FakeConnectivityService(online: online),
       session = FakeSession(status: status) {
    connection = ConnectionStatus(service: phone);
    vm = SplashViewModel(
      session: session,
      minDisplay: SplashViewModel.defaultMinDisplay,
      connection: connection,
      offlineAfter: offlineAfter,
    );
  }

  final FakeConnectivityService phone;
  final FakeSession session;
  late final ConnectionStatus connection;
  late final SplashViewModel vm;

  void close() {
    vm.dispose();
    connection.dispose();
  }
}

void main() {
  testWidgets('7.9 s offline is still Splash; 8.0 s is No internet', (
    tester,
  ) async {
    final _Splash s = _Splash(online: false);
    addTearDown(s.close);
    unawaited(s.vm.start.execute());

    await tester.pump(const Duration(milliseconds: 7900));
    expect(s.vm.showOffline, isFalse);
    expect(s.vm.start.completed, isFalse);

    await tester.pump(const Duration(milliseconds: 100));
    expect(s.vm.showOffline, isTrue);
  });

  testWidgets('a session known at the 8 s mark is never No internet', (
    tester,
  ) async {
    final _Splash s = _Splash(online: false);
    addTearDown(s.close);
    unawaited(s.vm.start.execute());

    await tester.pump(const Duration(milliseconds: 1900));
    s.session.status = SessionStatus.ready;
    await tester.pump(const Duration(milliseconds: 200));

    expect(s.vm.start.completed, isTrue);
    expect(s.vm.destination, SplashDestination.home);
    expect(s.vm.showOffline, isFalse);
  });

  testWidgets('back online at 5 s: no No internet at 8 s, then the session '
      'decides', (tester) async {
    final _Splash s = _Splash(online: false);
    addTearDown(s.close);
    unawaited(s.vm.start.execute());

    await tester.pump(const Duration(seconds: 5));
    s.phone.set(true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 3100));

    expect(s.vm.showOffline, isFalse);
    expect(s.vm.start.completed, isFalse, reason: 'still waiting, no cache');

    s.session.status = SessionStatus.signedOut;
    await tester.pump();
    expect(s.vm.start.completed, isTrue);
    expect(s.vm.destination, SplashDestination.logIn);
  });

  testWidgets('a ready session stops the 8 s fallback for good', (
    tester,
  ) async {
    final _Splash s = _Splash(online: false, status: SessionStatus.ready);
    addTearDown(s.close);
    unawaited(s.vm.start.execute());

    await tester.pump(const Duration(seconds: 2));
    expect(s.vm.start.completed, isTrue);
    expect(s.vm.destination, SplashDestination.home);

    await tester.pump(const Duration(seconds: 10));
    expect(s.vm.showOffline, isFalse);
  });

  testWidgets('without a ConnectionStatus No internet never shows', (
    tester,
  ) async {
    final FakeSession session = FakeSession(status: SessionStatus.loading);
    final SplashViewModel vm = SplashViewModel(
      session: session,
      minDisplay: Duration.zero,
      offlineAfter: const Duration(milliseconds: 20),
    );
    addTearDown(vm.dispose);
    unawaited(vm.start.execute());

    await tester.pump(const Duration(milliseconds: 50));
    expect(vm.showOffline, isFalse);
  });

  testWidgets('the app: first launch offline shows 29, Try again then Home', (
    tester,
  ) async {
    final FakeConnectivityService phone = FakeConnectivityService(
      online: false,
    );
    final FakeSession session = FakeSession(status: SessionStatus.loading);
    await pumpApp(tester, session: session, connectivity: phone, settle: false);

    await tester.pump(const Duration(milliseconds: 8100));
    expect(find.byType(NoInternetView), findsOneWidget);
    expect(find.text(NoInternetView.title), findsOneWidget);
    expect(find.text(BuddyParade.caption), findsNothing);

    phone.set(true);
    session.status = SessionStatus.ready;
    await tester.tap(find.text(NoInternetView.tryAgain));
    await tester.pumpAndSettle();

    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('the app: offline with a cached account opens Home', (
    tester,
  ) async {
    final FakeConnectivityService phone = FakeConnectivityService(
      online: false,
    );
    await pumpApp(tester, session: FakeSession(), connectivity: phone);

    expect(find.byType(HomeScreen), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
    expect(find.byType(NoInternetView), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  group('No internet (29)', () {
    testWidgets('"See saved clinics" when there is somewhere to go', (
      tester,
    ) async {
      int clinics = 0;
      await tester.pumpWidget(
        ChangeNotifierProvider<PendingWrites>.value(
          value: PendingWrites(),
          child: MaterialApp(
            home: Scaffold(
              body: NoInternetView(
                onTryAgain: () {},
                onClinics: () => clinics++,
              ),
            ),
          ),
        ),
      );

      expect(find.text(NoInternetView.clinics), findsOneWidget);
      await tester.tap(find.text(NoInternetView.clinics));
      expect(clinics, 1);
      expect(find.text('WAITING TO SYNC (1)'), findsNothing);
      expect(find.text(NoInternetView.text(null)), findsOneWidget);
    });

    testWidgets('with no waiting writes there is no list', (tester) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<PendingWrites>.value(
          value: PendingWrites(),
          child: MaterialApp(
            home: Scaffold(body: NoInternetView(onTryAgain: () {})),
          ),
        ),
      );

      expect(find.textContaining('WAITING TO SYNC'), findsNothing);
      expect(find.text(NoInternetView.clinics), findsNothing);
      expect(find.text(NoInternetView.tryAgain), findsOneWidget);
    });
  });
}
