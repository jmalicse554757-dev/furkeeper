import 'dart:async';

import 'package:furkeeper/data/models/device_info.dart';
import 'package:furkeeper/data/services/device_info_service.dart';
import 'package:furkeeper/data/services/pet_firestore_service.dart';
import 'package:furkeeper/data/services/report_firestore_service.dart';
import 'package:furkeeper/data/services/service_exception.dart';

/// In-memory `reports`, `feedback` and `counters` (no Rules: the Rules
/// tests check those). Each add writes the doc and bumps the counter.
class FakeReportFirestoreService implements ReportFirestoreService {
  final Map<String, Map<String, Object?>> reports = {};
  final Map<String, Map<String, Object?>> feedback = {};

  /// counterId → field → value.
  final Map<String, Map<String, int>> counters = {};

  /// Ids that stay "pending on the phone".
  final Set<String> pendingLocally = {};

  /// Makes the next add fail with this Firestore code (then it's cleared).
  String? failNextCode;

  /// While set, adds wait for it (offline: the write sits on the phone).
  Completer<void>? gate;

  /// Makes [counterValue] throw (counter can't be read).
  bool counterFails = false;

  int _next = 1;
  final Map<String, StreamController<List<PetDoc>>> _streams = {};

  @override
  String newReportId() => 'report${_next++}';

  @override
  String newFeedbackId() => 'feedback${_next++}';

  Future<void> _add(
    Map<String, Map<String, Object?>> into,
    String id,
    String counterId,
    String field,
    Map<String, Object?> data,
  ) async {
    final String? code = failNextCode;
    failNextCode = null;
    if (gate != null) await gate!.future;
    if (code != null) {
      throw ServiceException(ServiceSource.firestore, code);
    }
    into[id] = {...data, 'createdAt': DateTime(2026, 11, 28, 9)};
    final Map<String, int> c = counters.putIfAbsent(counterId, () => {});
    c[field] = (c[field] ?? 0) + 1;
  }

  @override
  Future<void> addReport({
    required String reportId,
    required String counterId,
    required Map<String, Object?> report,
  }) => _add(reports, reportId, counterId, 'reports', report);

  @override
  Future<void> addFeedback({
    required String feedbackId,
    required String counterId,
    required Map<String, Object?> feedback,
  }) => _add(this.feedback, feedbackId, counterId, 'feedback', feedback);

  @override
  Future<bool> reportPendingLocally(String reportId) async =>
      pendingLocally.contains(reportId);

  @override
  Future<bool> feedbackPendingLocally(String feedbackId) async =>
      pendingLocally.contains(feedbackId);

  @override
  Future<int> counterValue(String counterId, String field) async {
    if (counterFails) {
      throw const ServiceException(ServiceSource.firestore, 'unavailable');
    }
    return counters[counterId]?[field] ?? 0;
  }

  StreamController<List<PetDoc>> _stream(String uid) =>
      _streams.putIfAbsent(uid, StreamController.broadcast);

  /// Reports queries opened, per uid.
  final Map<String, int> watchCalls = {};

  @override
  Stream<List<PetDoc>> watchReports(String uid) {
    watchCalls[uid] = (watchCalls[uid] ?? 0) + 1;
    return _stream(uid).stream;
  }

  void emit(String uid, List<PetDoc> docs) => _stream(uid).add(docs);

  void emitError(String uid, String code) =>
      _stream(uid).addError(ServiceException(ServiceSource.firestore, code));
}

class FakeDeviceInfoService implements DeviceInfoService {
  FakeDeviceInfoService([
    this.info = const DeviceInfo(
      appVersion: '1.0.0 (1)',
      androidVersion: '14',
      model: 'Pixel 8',
    ),
  ]);

  DeviceInfo info;
  int reads = 0;

  @override
  Future<DeviceInfo> read() async {
    reads++;
    return info;
  }
}
