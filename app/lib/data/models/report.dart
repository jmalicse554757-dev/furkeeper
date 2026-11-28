import 'package:freezed_annotation/freezed_annotation.dart';

import 'package:furkeeper/data/models/device_info.dart';

part 'report.freezed.dart';

/// Report text: 1..1000 UTF-16 units (Rules).
const int reportTextLimit = 1000;

/// BR-32: at most 5 reports per user per (Manila) day.
const int dailyReportLimit = 5;

/// Report a problem categories (prototype 12). The Rules allow exactly these
/// wire values. Wrong details on one clinic go to `clinics/{id}/flags`
/// (BR-24) instead; [clinicInfo] is a missing clinic or a map problem.
enum ReportCategory {
  crash('crash', 'App crash'),
  reminders('reminders', 'Reminders'),
  wrongData('wrong_data', 'Wrong data'),
  clinicInfo('clinic_info', 'Clinic info'),
  login('login', 'Account'),
  other('other', 'Other');

  const ReportCategory(this.wire, this.label);

  final String wire;
  final String label;

  static ReportCategory? fromWire(Object? wire) {
    for (final ReportCategory c in values) {
      if (c.wire == wire) return c;
    }
    return null;
  }
}

/// BR-31 status. Users create reports as [newReport]; only the admin
/// script (tools/assign_report_refs) changes it.
enum ReportStatus {
  newReport('new', 'New'),
  inReview('in_review', 'In review'),
  fixed('fixed', 'Fixed'),
  couldNotReproduce('could_not_reproduce', 'Could not reproduce'),
  closed('closed', 'Closed');

  const ReportStatus(this.wire, this.label);

  final String wire;
  final String label;

  static ReportStatus? fromWire(Object? wire) {
    for (final ReportStatus s in values) {
      if (s.wire == wire) return s;
    }
    return null;
  }
}

/// One step of the status timeline (written by the admin script).
@freezed
abstract class ReportHistoryEntry with _$ReportHistoryEntry {
  const factory ReportHistoryEntry({
    required ReportStatus status,
    required DateTime at,
  }) = _ReportHistoryEntry;
}

/// `reports/{reportId}` (M9, Codex C1 shape, BR-31–33).
@freezed
abstract class Report with _$Report {
  const factory Report({
    required String id,
    required ReportCategory category,
    required String text,
    required DeviceInfo device,
    @Default(ReportStatus.newReport) ReportStatus status,
    @Default(<ReportHistoryEntry>[]) List<ReportHistoryEntry> history,

    /// Null only while the server time isn't back yet (offline).
    DateTime? createdAt,

    /// "FK-0042", set by the admin script. Null → "Reference pending".
    String? ref,

    /// True while this phone has it but the server hasn't confirmed it.
    @Default(false) bool pendingSync,
  }) = _Report;
}
