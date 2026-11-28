import 'package:furkeeper/data/models/device_info.dart';
import 'package:furkeeper/data/models/report.dart';
import 'package:furkeeper/data/models/user_feedback.dart';

/// `reports/{id}` field names (Codex C1 shape; the Rules check them).
abstract final class ReportFields {
  static const String uid = 'uid';
  static const String category = 'category';
  static const String text = 'text';
  static const String device = 'device';
  static const String status = 'status';
  static const String history = 'history';
  static const String createdAt = 'createdAt';

  /// Admin script only (never written by the app).
  static const String ref = 'ref';
}

/// `reports/{id}.device` keys (BR-33).
abstract final class DeviceFields {
  static const String appVersion = 'appVersion';
  static const String androidVersion = 'androidVersion';
  static const String model = 'model';
}

/// `feedback/{id}` field names.
abstract final class FeedbackFields {
  static const String uid = 'uid';
  static const String rating = 'rating';
  static const String likes = 'likes';
  static const String text = 'text';
  static const String canEmail = 'canEmail';
  static const String createdAt = 'createdAt';
}

/// `counters/{uid}_{day}` fields (BR-32; `exports` comes with M10).
abstract final class CounterFields {
  static const String reports = 'reports';
  static const String feedback = 'feedback';

  /// BR-35: Download my data, at most 1 a day (M10).
  static const String exports = 'exports';
}

Map<String, Object?> deviceToMap(DeviceInfo d) => {
  DeviceFields.appVersion: d.appVersion,
  DeviceFields.androidVersion: d.androidVersion,
  DeviceFields.model: d.model,
};

/// A new report, exactly the C1 keys minus createdAt (the service adds the
/// server timestamp). Never ref or screenshotPath. [text] is already
/// trimmed and fitted.
Map<String, Object?> newReportToMap({
  required String uid,
  required ReportCategory category,
  required String text,
  required DeviceInfo device,
}) => {
  ReportFields.uid: uid,
  ReportFields.category: category.wire,
  ReportFields.text: text,
  ReportFields.device: deviceToMap(device),
  ReportFields.status: ReportStatus.newReport.wire,
  ReportFields.history: const <Object?>[],
};

/// New feedback minus createdAt (added by the service). Likes keep the
/// enum order.
Map<String, Object?> newFeedbackToMap({
  required String uid,
  required UserFeedback feedback,
  required String text,
}) => {
  FeedbackFields.uid: uid,
  FeedbackFields.rating: feedback.rating,
  FeedbackFields.likes: [
    for (final FeedbackLike l in FeedbackLike.values)
      if (feedback.likes.contains(l)) l.wire,
  ],
  FeedbackFields.text: text,
  FeedbackFields.canEmail: feedback.canEmail,
};

DeviceInfo? _deviceFromMap(Object? d) {
  if (d is! Map) return null;
  final Object? app = d[DeviceFields.appVersion];
  final Object? android = d[DeviceFields.androidVersion];
  final Object? model = d[DeviceFields.model];
  if (app is! String || android is! String || model is! String) return null;
  return DeviceInfo(appVersion: app, androidVersion: android, model: model);
}

/// The report in a stored doc, or null when it can't be read. Unknown
/// history entries are skipped; an unknown status shows as New.
Report? reportFromMap(
  String id,
  Map<String, Object?> d, {
  bool pendingSync = false,
}) {
  final ReportCategory? category = ReportCategory.fromWire(
    d[ReportFields.category],
  );
  final Object? text = d[ReportFields.text];
  final DeviceInfo? device = _deviceFromMap(d[ReportFields.device]);
  if (category == null || text is! String || device == null) return null;
  final Object? created = d[ReportFields.createdAt];
  final Object? ref = d[ReportFields.ref];
  final Object? history = d[ReportFields.history];
  return Report(
    id: id,
    category: category,
    text: text,
    device: device,
    status:
        ReportStatus.fromWire(d[ReportFields.status]) ?? ReportStatus.newReport,
    history: [
      if (history is List)
        for (final Object? h in history)
          if (h is Map &&
              ReportStatus.fromWire(h['status']) != null &&
              h['at'] is DateTime)
            ReportHistoryEntry(
              status: ReportStatus.fromWire(h['status'])!,
              at: h['at'] as DateTime,
            ),
    ],
    createdAt: created is DateTime ? created : null,
    ref: ref is String && ref.isNotEmpty ? ref : null,
    pendingSync: pendingSync,
  );
}

/// Newest first; a report still waiting for its server time goes on top.
int compareReports(Report a, Report b) {
  final DateTime? x = a.createdAt;
  final DateTime? y = b.createdAt;
  if (x == null && y == null) return 0;
  if (x == null) return -1;
  if (y == null) return 1;
  return y.compareTo(x);
}
