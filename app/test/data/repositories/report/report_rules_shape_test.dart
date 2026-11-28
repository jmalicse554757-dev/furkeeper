import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/device_info.dart';
import 'package:furkeeper/data/models/report.dart';
import 'package:furkeeper/data/models/user_feedback.dart';
import 'package:furkeeper/data/repositories/report/report_firestore_mapping.dart';

/// Reads the real firebase/firestore.rules, so the M9 write shapes, lists
/// and limits can't drift from the Rules without a failing test.
final String _rules = File('../firebase/firestore.rules').readAsStringSync();

/// The Rules text from [anchor] on.
String _after(String anchor) {
  final int start = _rules.indexOf(anchor);
  expect(start, isNot(-1), reason: 'anchor "$anchor" not found in Rules');
  return _rules.substring(start);
}

Set<String> _quoted(String s) =>
    RegExp(r"'([^']+)'").allMatches(s).map((m) => m.group(1)!).toSet();

/// The list inside the first `<prefix>.hasOnly([...])` after [anchor].
Set<String> _hasOnlyAfter(String anchor, String prefix) {
  final Match m = RegExp(
    '${RegExp.escape(prefix)}\\s*\\.hasOnly\\(\\[([^\\]]*)\\]\\)',
  ).firstMatch(_after(anchor))!;
  return _quoted(m.group(1)!);
}

/// The list in the first `<field> in [...]` after [anchor].
Set<String> _inListAfter(String anchor, String field) {
  final Match m = RegExp('${RegExp.escape(field)}\\s+in\\s+\\[([^\\]]*)\\]')
      .firstMatch(_after(anchor))!;
  return _quoted(m.group(1)!);
}

/// (min, max) of the first `textBetween(<expr>, min, max)` after [anchor].
(int, int) _textBetween(String anchor, String expr) {
  final Match m = RegExp(
    '${RegExp.escape('textBetween($expr,')}\\s*(\\d+),\\s*(\\d+)\\)',
  ).firstMatch(_after(anchor))!;
  return (int.parse(m.group(1)!), int.parse(m.group(2)!));
}

const String _reports = 'match /reports/{reportId}';
const String _feedback = 'match /feedback/{feedbackId}';
const String _data = 'request.resource.data';

void main() {
  group('reports (Codex C1 shape)', () {
    test('a new report has exactly the Rules keys (+ createdAt)', () {
      final Map<String, Object?> report = newReportToMap(
        uid: 'alice',
        category: ReportCategory.crash,
        text: 'x',
        device: const DeviceInfo(
          appVersion: '1',
          androidVersion: '14',
          model: 'Pixel',
        ),
      );
      expect(report.keys, isNot(contains(ReportFields.ref)));
      expect(report.keys, isNot(contains('screenshotPath')));
      expect({
        ...report.keys,
        ReportFields.createdAt,
      }, _hasOnlyAfter(_reports, '$_data.keys()'));
      expect(report[ReportFields.status], ReportStatus.newReport.wire);
      expect(_rules, contains("$_data.status == 'new'"));
    });

    test('categories = exactly the 6 Rules values', () {
      expect(
        ReportCategory.values.map((c) => c.wire).toSet(),
        _inListAfter(_reports, '$_data.category'),
      );
      expect(ReportCategory.values.map((c) => c.wire), [
        'crash',
        'reminders',
        'wrong_data',
        'clinic_info',
        'login',
        'other',
      ]);
      expect(ReportCategory.login.label, 'Account');
    });

    test('text limit and device keys + limits match', () {
      expect(_textBetween(_reports, '$_data.text'), (1, reportTextLimit));
      expect(
        deviceToMap(
          const DeviceInfo(appVersion: 'a', androidVersion: 'b', model: 'c'),
        ).keys.toSet(),
        _hasOnlyAfter('function validDeviceInfo', 'd.keys()'),
      );
      const String fn = 'function validDeviceInfo';
      expect(_textBetween(fn, 'd.appVersion'), (1, deviceAppVersionLimit));
      expect(_textBetween(fn, 'd.androidVersion'), (
        1,
        deviceAndroidVersionLimit,
      ));
      expect(_textBetween(fn, 'd.model'), (1, deviceModelLimit));
    });

    test('status values match the C1 admin script list', () {
      expect(ReportStatus.values.map((s) => s.wire), [
        'new',
        'in_review',
        'fixed',
        'could_not_reproduce',
        'closed',
      ]);
    });
  });

  group('feedback', () {
    test('new feedback has exactly the Rules keys (+ createdAt)', () {
      final Map<String, Object?> f = newFeedbackToMap(
        uid: 'alice',
        feedback: const UserFeedback(rating: 5),
        text: '',
      );
      expect({
        ...f.keys,
        FeedbackFields.createdAt,
      }, _hasOnlyAfter(_feedback, '$_data.keys()'));
    });

    test('likes = exactly the 5 prototype chips, max 5', () {
      expect(
        FeedbackLike.values.map((l) => l.wire).toSet(),
        _hasOnlyAfter(_feedback, '$_data.likes.toSet()'),
      );
      expect(FeedbackLike.values.map((l) => l.wire), [
        'reminders',
        'vet_map',
        'buddies',
        'share_pdf',
        'clean_design',
      ]);
      expect(
        _after(_feedback),
        contains('likes.size() <= ${FeedbackLike.values.length}'),
      );
    });

    test('text limit matches', () {
      expect(_textBetween(_feedback, '$_data.text'), (0, feedbackTextLimit));
    });
  });

  group('counters (BR-32)', () {
    test('fields and daily limits match', () {
      expect({
        CounterFields.reports,
        CounterFields.feedback,
        CounterFields.exports,
      }, _hasOnlyAfter('function validCounter', 'd.keys()'));
      final String fn = _after('function validCounter');
      expect(fn, contains('d.reports <= $dailyReportLimit'));
      expect(fn, contains('d.feedback <= $dailyFeedbackLimit'));
      // BR-35: one export a day.
      expect(fn, contains('d.exports == 1'));
    });

    test("the Rules' day is Manila (UTC+8), like manilaDayKey", () {
      expect(_after('function manilaDay'), contains("duration.value(8, 'h')"));
      expect(
        _rules,
        contains("counterId == request.auth.uid + '_' + manilaDay()"),
      );
    });
  });
}
