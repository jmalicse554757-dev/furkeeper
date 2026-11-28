import 'dart:async';

import 'package:furkeeper/data/models/device_info.dart';
import 'package:furkeeper/data/models/report.dart';
import 'package:furkeeper/data/models/user_feedback.dart';
import 'package:furkeeper/data/repositories/feedback/feedback_repository.dart';
import 'package:furkeeper/data/repositories/report/report_error.dart';
import 'package:furkeeper/data/repositories/report/report_repository.dart';
import 'package:furkeeper/utils/result.dart';
import 'package:furkeeper/utils/text_limits.dart';
import 'package:furkeeper/utils/streams.dart';

/// In-memory reports for ViewModel and screen tests (C8). Same checks as
/// the real repository: trimmed + fitted text, empty → emptyText, 5 a day
/// → reportLimit.
class FakeReportRepository implements ReportRepository {
  FakeReportRepository({
    List<Report> reports = const [],
    this.device = const DeviceInfo(
      appVersion: '1.0.0 (1)',
      androidVersion: '14',
      model: 'Pixel 8',
    ),
  }) : _reports = List.of(reports);

  final List<Report> _reports;
  DeviceInfo device;

  /// Sent today (BR-32); set it to 5 to see the limit.
  int sentToday = 0;

  /// Makes the next [send] fail with this error (then it's cleared).
  ReportError? failNext;

  /// Next [send] result is "saved on the phone, waiting to sync".
  bool nextPending = false;

  /// While set, [send] waits for it (busy states).
  Completer<void>? gate;

  /// Emitted by [watchMine] instead of the list (e.g. ReportsFailed).
  ReportsState? stateOverride;

  final StreamController<void> _changes = StreamController.broadcast();
  int _next = 1;

  List<Report> get reports => List.unmodifiable(_reports);

  ReportsState _state() =>
      stateOverride ?? ReportsReady(List.unmodifiable(_reports.reversed));

  /// Replaces what [watchMine] shows (e.g. after an admin status change).
  void setReports(List<Report> reports) {
    _reports
      ..clear()
      ..addAll(reports.reversed);
    _changes.add(null);
  }

  @override
  Future<DeviceInfo> deviceInfo() async => device;

  @override
  Future<Result<SentWrite>> send({
    required ReportCategory category,
    required String text,
  }) async {
    if (gate != null) await gate!.future;
    final ReportError? fail = failNext;
    failNext = null;
    if (fail != null) return Result.error(ReportException(fail));
    final String fitted = fitUtf16(text.trim(), reportTextLimit).trim();
    if (fitted.isEmpty) {
      return const Result.error(ReportException(ReportError.emptyText));
    }
    if (sentToday >= dailyReportLimit) {
      return const Result.error(ReportException(ReportError.reportLimit));
    }
    sentToday++;
    final String id = 'report${_next++}';
    final bool pending = nextPending;
    nextPending = false;
    _reports.add(
      Report(
        id: id,
        category: category,
        text: fitted,
        device: device,
        createdAt: pending ? null : DateTime(2026, 11, 28, 9, _next),
        pendingSync: pending,
      ),
    );
    _changes.add(null);
    return Result.ok(SentWrite(id: id, pendingSync: pending));
  }

  @override
  Stream<ReportsState> watchMine() =>
      currentThenChanges(_state, _changes.stream.map((_) => _state()));
}

/// In-memory feedback for ViewModel and screen tests (C8).
class FakeFeedbackRepository implements FeedbackRepository {
  final List<UserFeedback> sent = [];

  /// Sent today (BR-32); set it to 5 to see the limit.
  int sentToday = 0;

  ReportError? failNext;
  bool nextPending = false;
  Completer<void>? gate;
  int _next = 1;

  @override
  Future<Result<SentWrite>> send(UserFeedback feedback) async {
    if (gate != null) await gate!.future;
    final ReportError? fail = failNext;
    failNext = null;
    if (fail != null) return Result.error(ReportException(fail));
    if (feedback.rating < 1 || feedback.rating > 5) {
      return const Result.error(ReportException(ReportError.badRating));
    }
    if (sentToday >= dailyFeedbackLimit) {
      return const Result.error(ReportException(ReportError.feedbackLimit));
    }
    sentToday++;
    sent.add(
      feedback.copyWith(
        text: fitUtf16(feedback.text.trim(), feedbackTextLimit).trim(),
      ),
    );
    final bool pending = nextPending;
    nextPending = false;
    return Result.ok(SentWrite(id: 'feedback${_next++}', pendingSync: pending));
  }
}
