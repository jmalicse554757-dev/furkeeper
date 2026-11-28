import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/device_info.dart';
import 'package:furkeeper/data/models/report.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/data/repositories/offline_write.dart';
import 'package:furkeeper/data/repositories/report/report_error.dart';
import 'package:furkeeper/data/repositories/report/report_firestore_mapping.dart';
import 'package:furkeeper/data/repositories/report/report_repository.dart';
import 'package:furkeeper/data/repositories/sync/pending_writes.dart';
import 'package:furkeeper/data/services/device_info_service.dart';
import 'package:furkeeper/data/services/pet_firestore_service.dart';
import 'package:furkeeper/data/services/report_firestore_service.dart';
import 'package:furkeeper/data/services/service_exception.dart';
import 'package:furkeeper/utils/deadline.dart';
import 'package:furkeeper/utils/manila_day.dart';
import 'package:furkeeper/utils/result.dart';
import 'package:furkeeper/utils/streams.dart';
import 'package:furkeeper/utils/text_limits.dart';

/// Today's count of [field] in `counters/{counterId}`, or 0 when it can't be
/// read in [limit] (offline with nothing cached): the Rules still enforce
/// the limit, this only gives the friendly message early.
Future<int> countToday(
  ReportFirestoreService service,
  String counterId,
  String field, {
  Duration limit = const Duration(seconds: 3),
}) async {
  final Deadline deadline = Deadline(limit);
  try {
    return await deadline.run(service.counterValue(counterId, field));
  } on Object {
    return 0;
  } finally {
    deadline.cancel();
  }
}

class ReportRepositoryFirestore implements ReportRepository {
  ReportRepositoryFirestore({
    required this._service,
    required this._device,
    required this._auth,
    this.pendingAfter = const Duration(seconds: 3),
    this._pending,
    this._wake,
    DateTime Function()? now,
    void Function(String message)? log,
  }) : _now = now ?? DateTime.now,
       _log = log ?? _debugLog;

  static void _debugLog(String message) => debugPrint(message);

  final ReportFirestoreService _service;
  final DeviceInfoService _device;
  final AuthRepository _auth;
  final PendingWrites? _pending;
  final Stream<void>? _wake;
  final DateTime Function() _now;

  /// See [offlineFirstWrite].
  final Duration pendingAfter;

  /// Logs action names and error codes only: never report text (15.7).
  final void Function(String message) _log;

  @override
  Future<DeviceInfo> deviceInfo() => _device.read();

  @override
  Future<Result<SentWrite>> send({
    required ReportCategory category,
    required String text,
  }) async {
    final String? uid = _auth.currentUser?.uid;
    if (uid == null) {
      return const Result.error(ReportException(ReportError.notSignedIn));
    }
    final String fitted = fitUtf16(text.trim(), reportTextLimit).trim();
    if (fitted.isEmpty) {
      return const Result.error(ReportException(ReportError.emptyText));
    }
    final String counterId = dailyCounterId(uid, _now());
    if (await countToday(_service, counterId, CounterFields.reports) >=
        dailyReportLimit) {
      return const Result.error(ReportException(ReportError.reportLimit));
    }
    final DeviceInfo device = await _device.read();
    final String reportId = _service.newReportId();
    final Result<SentWrite> result = await offlineFirstWrite(
      label: 'Report send',
      pendingWrites: _pending,
      display: 'Problem report',
      commit: _service.addReport(
        reportId: reportId,
        counterId: counterId,
        report: newReportToMap(
          uid: uid,
          category: category,
          text: fitted,
          device: device,
        ),
      ),
      pendingLocally: () => _service.reportPendingLocally(reportId),
      value: (bool pending) => SentWrite(id: reportId, pendingSync: pending),
      pendingAfter: pendingAfter,
      log: _log,
    );
    return switch (result) {
      Ok() => result,
      Error(:final error) => Result.error(reportExceptionFromPet(error)),
    };
  }

  @override
  Stream<ReportsState> watchMine() {
    late final StreamController<ReportsState> controller;
    StreamSubscription<AppUser?>? userSub;
    StreamSubscription<List<PetDoc>>? docsSub;
    String? uid;
    bool started = false;

    void follow(String? next) {
      if (started && next == uid) return;
      started = true;
      uid = next;
      docsSub?.cancel();
      docsSub = null;
      if (next == null) {
        controller.add(const ReportsReady([]));
        return;
      }
      controller.add(const ReportsLoading());
      // M11: back after an error (backoff, or at once when online again).
      docsSub = resubscribing(() => _service.watchReports(next), wake: _wake)
          .listen(
            (List<PetDoc> docs) {
              if (uid != next) return;
              final List<Report> reports = [];
              for (final PetDoc d in docs) {
                final Report? r = reportFromMap(
                  d.id,
                  d.data,
                  pendingSync: d.hasPendingWrites,
                );
                if (r == null) {
                  _log('Skipped an unreadable report doc (${d.id})');
                  continue;
                }
                reports.add(r);
              }
              reports.sort(compareReports);
              controller.add(ReportsReady(List.unmodifiable(reports)));
            },
            onError: (Object error, StackTrace stack) {
              if (uid != next) return;
              _log('Report list read failed (${errorCode(error)})');
              controller.add(
                ReportsFailed(
                  error is ServiceException
                      ? reportExceptionFor(error)
                      : const ReportException(ReportError.unknown),
                ),
              );
            },
          );
    }

    controller = StreamController<ReportsState>(
      onListen: () {
        userSub = _auth.watchUser().listen(
          (AppUser? user) => follow(user?.uid),
          onError: (Object _) => follow(null),
        );
      },
      onCancel: () async {
        await docsSub?.cancel();
        await userSub?.cancel();
      },
    );
    return controller.stream;
  }
}
