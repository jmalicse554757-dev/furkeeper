import 'package:furkeeper/data/models/device_info.dart';
import 'package:furkeeper/data/models/report.dart';
import 'package:furkeeper/data/repositories/report/report_error.dart';
import 'package:furkeeper/utils/result.dart';

/// A report or feedback that was sent (or saved on the phone to send).
class SentWrite {
  const SentWrite({required this.id, this.pendingSync = false});

  final String id;

  /// True when it's saved on this phone and waits for a connection (M11).
  final bool pendingSync;

  @override
  bool operator ==(Object other) =>
      other is SentWrite && other.id == id && other.pendingSync == pendingSync;

  @override
  int get hashCode => Object.hash(id, pendingSync);

  @override
  String toString() => 'SentWrite($id, pendingSync: $pendingSync)';
}

/// My reports list state (screen 26).
sealed class ReportsState {
  const ReportsState();
}

class ReportsLoading extends ReportsState {
  const ReportsLoading();
}

class ReportsReady extends ReportsState {
  const ReportsReady(this.reports);

  /// Newest first; one waiting for its server time is on top.
  final List<Report> reports;
}

class ReportsFailed extends ReportsState {
  const ReportsFailed(this.error);

  final ReportException error;
}

/// Report a problem (12) and My reports (26). M9, BR-31–33.
abstract class ReportRepository {
  /// What a report attaches (BR-33); screen 12 shows it before sending.
  Future<DeviceInfo> deviceInfo();

  /// Sends a report with this phone's [deviceInfo]. [text] is trimmed and
  /// cut to [reportTextLimit] UTF-16 units (whole characters).
  /// Errors: notSignedIn, emptyText, reportLimit (BR-32: 5 a day),
  /// notAllowed, offline, timeout, unknown.
  Future<Result<SentWrite>> send({
    required ReportCategory category,
    required String text,
  });

  /// The signed-in user's reports (max 50), newest first. Empty when
  /// signed out.
  Stream<ReportsState> watchMine();
}
