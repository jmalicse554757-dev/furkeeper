import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/device_info.dart';
import 'package:furkeeper/data/models/report.dart';
import 'package:furkeeper/data/repositories/report/report_firestore_mapping.dart';

Map<String, Object?> _stored({Map<String, Object?> extra = const {}}) => {
  'uid': 'alice',
  'category': 'wrong_data',
  'text': 'Wrong due date',
  'device': {'appVersion': '1.0.0 (1)', 'androidVersion': '14', 'model': 'A15'},
  'status': 'new',
  'history': <Object?>[],
  'createdAt': DateTime(2026, 11, 28, 9),
  ...extra,
};

void main() {
  test('reads a stored report', () {
    final Report r = reportFromMap('r1', _stored())!;
    expect(r.category, ReportCategory.wrongData);
    expect(r.text, 'Wrong due date');
    expect(
      r.device,
      const DeviceInfo(
        appVersion: '1.0.0 (1)',
        androidVersion: '14',
        model: 'A15',
      ),
    );
    expect(r.status, ReportStatus.newReport);
    expect(r.history, isEmpty);
    expect(r.ref, isNull);
    expect(r.createdAt, DateTime(2026, 11, 28, 9));
  });

  test('ref, status and the history timeline from the admin script', () {
    final Report r = reportFromMap(
      'r1',
      _stored(
        extra: {
          'ref': 'FK-0042',
          'status': 'fixed',
          'history': [
            {'status': 'in_review', 'at': DateTime(2026, 11, 29)},
            {'status': 'fixed', 'at': DateTime(2026, 11, 30), 'by': 'admin'},
            {'status': 'unknown_value', 'at': DateTime(2026, 12, 1)},
            {'status': 'closed'},
          ],
        },
      ),
    )!;
    expect(r.ref, 'FK-0042');
    expect(r.status, ReportStatus.fixed);
    expect(r.history, [
      ReportHistoryEntry(
        status: ReportStatus.inReview,
        at: DateTime(2026, 11, 29),
      ),
      ReportHistoryEntry(
        status: ReportStatus.fixed,
        at: DateTime(2026, 11, 30),
      ),
    ]);
  });

  test('pending server time → createdAt null; unknown status → New', () {
    final Map<String, Object?> d = _stored(extra: {'status': '??'})
      ..remove('createdAt');
    final Report r = reportFromMap('r1', d, pendingSync: true)!;
    expect(r.createdAt, isNull);
    expect(r.pendingSync, isTrue);
    expect(r.status, ReportStatus.newReport);
  });

  test('unreadable docs → null', () {
    expect(reportFromMap('r', _stored(extra: {'category': 'x'})), isNull);
    expect(reportFromMap('r', _stored(extra: {'text': 3})), isNull);
    expect(reportFromMap('r', _stored(extra: {'device': 'Pixel'})), isNull);
    expect(
      reportFromMap(
        'r',
        _stored(
          extra: {
            'device': {'appVersion': '1'},
          },
        ),
      ),
      isNull,
    );
  });

  test('compareReports: newest first, waiting ones on top', () {
    Report at(String id, DateTime? t) => Report(
      id: id,
      category: ReportCategory.other,
      text: 'x',
      device: const DeviceInfo(
        appVersion: '1',
        androidVersion: '1',
        model: 'm',
      ),
      createdAt: t,
    );
    final List<Report> list = [
      at('old', DateTime(2026, 1, 1)),
      at('wait', null),
      at('new', DateTime(2026, 6, 1)),
    ]..sort(compareReports);
    expect(list.map((r) => r.id), ['wait', 'new', 'old']);
  });
}
