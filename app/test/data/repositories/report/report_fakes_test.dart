import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/data/models/report.dart';
import 'package:furkeeper/data/models/user_feedback.dart';
import 'package:furkeeper/data/repositories/feedback/feedback_repository.dart';
import 'package:furkeeper/data/repositories/report/report_error.dart';
import 'package:furkeeper/data/repositories/report/report_repository.dart';
import 'package:furkeeper/data/services/device_info_service.dart';
import 'package:furkeeper/utils/result.dart';

import '../../../helpers/fake_report_repositories.dart';
import '../../../helpers/fake_report_service.dart';
import '../../../helpers/pump_app.dart';

ReportError? _errorOf(Result<SentWrite> r) => switch (r) {
  Error(error: ReportException(:final error)) => error,
  _ => null,
};

/// The C8 screens test against these fakes, so they must act like the real
/// repositories (limits, trimming, newest first).
void main() {
  test('FakeReportRepository: send shows up newest first; limit 5', () async {
    final FakeReportRepository repo = FakeReportRepository();
    await repo.send(category: ReportCategory.crash, text: ' first ');
    await repo.send(category: ReportCategory.login, text: 'second');
    final ReportsReady ready = await repo.watchMine().first as ReportsReady;
    expect(ready.reports.map((r) => r.text), ['second', 'first']);
    expect(ready.reports.first.ref, isNull);
    repo.sentToday = dailyReportLimit;
    expect(
      _errorOf(await repo.send(category: ReportCategory.crash, text: 'x')),
      ReportError.reportLimit,
    );
    expect(
      _errorOf(await repo.send(category: ReportCategory.crash, text: '  ')),
      ReportError.emptyText,
    );
  });

  test('FakeReportRepository: failNext, pending, stateOverride', () async {
    final FakeReportRepository repo = FakeReportRepository()
      ..failNext = ReportError.offline;
    expect(
      _errorOf(await repo.send(category: ReportCategory.crash, text: 'x')),
      ReportError.offline,
    );
    repo.nextPending = true;
    final Result<SentWrite> r = await repo.send(
      category: ReportCategory.crash,
      text: 'x',
    );
    expect((r as Ok<SentWrite>).value.pendingSync, isTrue);
    repo.stateOverride = const ReportsFailed(
      ReportException(ReportError.notAllowed),
    );
    expect(await repo.watchMine().first, isA<ReportsFailed>());
  });

  test('FakeFeedbackRepository: rating check, trimming, limit 5', () async {
    final FakeFeedbackRepository repo = FakeFeedbackRepository();
    expect(
      _errorOf(await repo.send(const UserFeedback(rating: 0))),
      ReportError.badRating,
    );
    await repo.send(const UserFeedback(rating: 5, text: '  ok  '));
    expect(repo.sent.single.text, 'ok');
    repo.sentToday = dailyFeedbackLimit;
    expect(
      _errorOf(await repo.send(const UserFeedback(rating: 5))),
      ReportError.feedbackLimit,
    );
  });

  testWidgets('pumpApp provides the report fakes by default (C8)', (
    tester,
  ) async {
    final GoRouter router = await pumpApp(tester);
    final BuildContext context =
        router.routerDelegate.navigatorKey.currentContext!;
    expect(context.read<ReportRepository>(), isA<FakeReportRepository>());
    expect(context.read<FeedbackRepository>(), isA<FakeFeedbackRepository>());
    expect(context.read<DeviceInfoService>(), isA<FakeDeviceInfoService>());
  });

  testWidgets('pumpApp uses the report fakes it is given', (tester) async {
    final FakeReportRepository reports = FakeReportRepository();
    final FakeFeedbackRepository feedback = FakeFeedbackRepository();
    final FakeDeviceInfoService device = FakeDeviceInfoService();
    final GoRouter router = await pumpApp(
      tester,
      reportRepository: reports,
      feedbackRepository: feedback,
      deviceInfoService: device,
    );
    final BuildContext context =
        router.routerDelegate.navigatorKey.currentContext!;
    expect(context.read<ReportRepository>(), same(reports));
    expect(context.read<FeedbackRepository>(), same(feedback));
    expect(context.read<DeviceInfoService>(), same(device));
  });
}
