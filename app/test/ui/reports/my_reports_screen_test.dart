import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/device_info.dart';
import 'package:furkeeper/data/models/report.dart';
import 'package:furkeeper/data/repositories/report/report_error.dart';
import 'package:furkeeper/data/repositories/report/report_repository.dart';
import 'package:furkeeper/ui/core/widgets/app_background.dart';

import '../../helpers/fake_report_repositories.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/signed_in_account.dart';

void main() {
  testWidgets('empty reports state and navigation actions', (tester) async {
    final router = await pumpApp(tester);
    router.go(AppPaths.myReports);
    await tester.pumpAndSettle();
    expect(find.text('No reports yet.'), findsOneWidget);
    expect(find.text('Report a new problem'), findsOneWidget);
    await tester.tap(find.text('Send feedback instead'));
    await tester.pumpAndSettle();
    expect(find.text('Help us make FurKeeper better'), findsOneWidget);
  });

  testWidgets('My reports uses circle background without icons', (
    tester,
  ) async {
    final router = await pumpApp(tester);
    router.go(AppPaths.myReports);
    await tester.pumpAndSettle();

    final background = tester.widget<AppBackground>(find.byType(AppBackground));
    expect(background.icons, isFalse);
  });

  testWidgets('loading and failed states are shown', (tester) async {
    final repo = FakeReportRepository()..stateOverride = const ReportsLoading();
    final router = await pumpApp(tester, reportRepository: repo);
    router.go(AppPaths.myReports);
    await tester.pump();
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    repo.stateOverride = const ReportsFailed(
      ReportException(ReportError.offline),
    );
    repo.setReports(const []);
    await tester.pump();
    await tester.pump();
    expect(find.text(ReportError.offline.message), findsOneWidget);
  });

  testWidgets(
    'newest report expands with status history and future fixed step',
    (tester) async {
      final repo = FakeReportRepository(
        reports: [
          Report(
            id: 'older',
            category: ReportCategory.other,
            text: 'Earlier issue',
            device: const DeviceInfo(
              appVersion: '1',
              androidVersion: '14',
              model: 'Phone',
            ),
            createdAt: DateTime(2026, 10, 20),
            ref: 'FK-0041',
            status: ReportStatus.closed,
          ),
          Report(
            id: 'newest',
            category: ReportCategory.crash,
            text: 'App closed unexpectedly',
            device: const DeviceInfo(
              appVersion: '1',
              androidVersion: '14',
              model: 'Phone',
            ),
            createdAt: DateTime(2026, 10, 25),
            ref: 'FK-0042',
            status: ReportStatus.inReview,
            history: [
              ReportHistoryEntry(
                status: ReportStatus.inReview,
                at: DateTime(2026, 10, 26),
              ),
            ],
          ),
        ],
      );
      final router = await pumpApp(tester, reportRepository: repo);
      router.go(AppPaths.myReports);
      await tester.pumpAndSettle();
      expect(find.text('FK-0042 · Oct 25'), findsOneWidget);
      expect(find.text('FK-0041 · Oct 20'), findsOneWidget);
      expect(find.text('Sent · Oct 25, 12:00 AM'), findsOneWidget);
      expect(find.text('Oct 25'), findsNothing);
      expect(find.text('In review'), findsWidgets);
      expect(find.text('Oct 26'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsNWidgets(2));
      expect(find.byIcon(Icons.circle_outlined), findsOneWidget);
      expect(
        find.text('Fixed — We’ll tell you when it’s fixed.'),
        findsOneWidget,
      );
      expect(
        find.text(
          'We reply within 3 working days. You’ll get a notification when the status changes.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('could not reproduce is terminal in the timeline', (
    tester,
  ) async {
    final repo = FakeReportRepository(
      reports: [
        Report(
          id: 'report',
          category: ReportCategory.other,
          text: 'Could not reproduce',
          device: const DeviceInfo(
            appVersion: '1',
            androidVersion: '14',
            model: 'Phone',
          ),
          createdAt: DateTime(2026, 10, 25, 21, 14),
          status: ReportStatus.couldNotReproduce,
        ),
      ],
    );
    final router = await pumpApp(tester, reportRepository: repo);
    router.go(AppPaths.myReports);
    await tester.pumpAndSettle();
    expect(find.text('Could not reproduce'), findsWidgets);
    expect(find.text('Sent · Oct 25, 9:14 PM'), findsOneWidget);
    expect(find.text('Fixed — We’ll tell you when it’s fixed.'), findsNothing);
  });

  testWidgets('retry does not subscribe again if disposed while cancelling', (
    tester,
  ) async {
    final repo = _CancelGatedReportRepository();
    // Profile (11) reads the signed-in account.
    final account = signedInAccount();
    final router = await pumpApp(
      tester,
      reportRepository: repo,
      authRepository: account.auth,
      userRepository: account.users,
    );
    router.go(AppPaths.myReports);
    await tester.pumpAndSettle();
    expect(repo.watchCount, 1);

    await tester.tap(find.text('Try again'));
    await tester.pump();
    // Leave to Home: Profile (11) watches reports too, for its pill.
    router.go(AppPaths.home);
    await tester.pumpAndSettle();
    repo.cancelGate.complete();
    await tester.pumpAndSettle();

    expect(repo.watchCount, 1);
  });
}

class _CancelGatedReportRepository extends FakeReportRepository {
  final Completer<void> cancelGate = Completer<void>();
  int watchCount = 0;

  @override
  Stream<ReportsState> watchMine() {
    watchCount++;
    return Stream<ReportsState>.multi((controller) {
      controller.onCancel = () => cancelGate.future;
      controller.add(const ReportsFailed(ReportException(ReportError.offline)));
    });
  }
}
