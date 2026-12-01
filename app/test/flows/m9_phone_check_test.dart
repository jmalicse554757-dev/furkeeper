import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';

import '../helpers/fake_report_repositories.dart';
import '../helpers/pump_app.dart';

/// F25: the M9 steps of docs/handoff/Final_phone_check.md that do not need a
/// real phone. The laptop scripts (report refs/status) and real sync need a
/// real phone.

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Scrolls the screen's own list until [target] is built, then types.
Future<void> _type(
  WidgetTester tester, {
  required String contentKey,
  required Finder target,
  required String text,
}) async {
  await tester.scrollUntilVisible(
    target,
    300,
    scrollable: find
        .descendant(
          of: find.byKey(ValueKey<String>(contentKey)),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.enterText(target, text);
  tester.testTextInput.hide();
  await tester.pumpAndSettle();
}

Finder _sendReport() => find.widgetWithText(FilledButton, 'Send report');

Future<GoRouter> _reportForm(
  WidgetTester tester, {
  FakeReportRepository? reports,
}) async {
  final GoRouter router = await pumpApp(
    tester,
    reportRepository: reports ?? FakeReportRepository(),
    feedbackRepository: FakeFeedbackRepository(),
  );
  router.pushNamed(AppRouteNames.reportProblem);
  await tester.pumpAndSettle();
  return router;
}

void main() {
  // ---------- A) Report a problem (page 12) ----------

  testWidgets('M9-A1 the form has the categories and Send report', (
    tester,
  ) async {
    await _reportForm(tester);

    expect(find.text('Report a problem'), findsWidgets);
    expect(find.text('Other'), findsOneWidget);
    expect(_sendReport(), findsOneWidget);
  });

  testWidgets('M9-A1 sending a report saves it and opens My reports', (
    tester,
  ) async {
    final FakeReportRepository reports = FakeReportRepository();
    final GoRouter router = await _reportForm(tester, reports: reports);

    await _tap(tester, find.text('Other'));
    await _type(
      tester,
      contentKey: 'report-content',
      target: find.byKey(const ValueKey('report-text')),
      text: 'The reminder came late.',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await _tap(tester, _sendReport());

    expect(reports.reports, hasLength(1));
    expect(
      router.routerDelegate.currentConfiguration.last.matchedLocation,
      AppPaths.myReports,
    );
    expect(find.text('My reports'), findsWidgets);
  });

  testWidgets('M9-A2 the note stops at 1000 characters', (tester) async {
    await _reportForm(tester);

    await _type(
      tester,
      contentKey: 'report-content',
      target: find.byKey(const ValueKey('report-text')),
      text: 'a' * 1200,
    );

    final EditableText field = tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(const ValueKey('report-text')),
        matching: find.byType(EditableText),
      ),
    );
    expect(field.controller.text.length, 1000);
  });

  testWidgets('M9-A3 the 6th report in a day is refused', (tester) async {
    final FakeReportRepository reports = FakeReportRepository()
      ..sentToday = 5;
    await _reportForm(tester, reports: reports);

    await _tap(tester, find.text('Other'));
    await _type(
      tester,
      contentKey: 'report-content',
      target: find.byKey(const ValueKey('report-text')),
      text: 'Another one.',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await _tap(tester, _sendReport());

    expect(find.textContaining('up to 5 reports a day'), findsWidgets);
    expect(reports.reports, isEmpty);
  });

  // ---------- B) Send feedback (page 27) ----------

  testWidgets('M9-B1 feedback thanks you after Send', (tester) async {
    final FakeFeedbackRepository feedback = FakeFeedbackRepository();
    final GoRouter router = await pumpApp(
      tester,
      reportRepository: FakeReportRepository(),
      feedbackRepository: feedback,
    );
    router.pushNamed(AppRouteNames.sendFeedback);
    await tester.pumpAndSettle();

    await _tap(tester, find.byKey(const ValueKey('feedback-rating-5')));
    await _tap(tester, find.text('Vet map').first);
    await _type(
      tester,
      contentKey: 'feedback-content',
      target: find.byKey(const ValueKey('feedback-text')),
      text: 'Helpful app.',
    );
    await _tap(tester, find.widgetWithText(FilledButton, 'Send feedback'));

    expect(
      find.textContaining('Thanks for helping us improve FurKeeper'),
      findsWidgets,
    );
  });

  testWidgets('M9-B2 the 6th feedback in a day is refused', (tester) async {
    final FakeFeedbackRepository feedback = FakeFeedbackRepository()
      ..sentToday = 5;
    final GoRouter router = await pumpApp(
      tester,
      reportRepository: FakeReportRepository(),
      feedbackRepository: feedback,
    );
    router.pushNamed(AppRouteNames.sendFeedback);
    await tester.pumpAndSettle();

    await _tap(tester, find.byKey(const ValueKey('feedback-rating-5')));
    await _tap(tester, find.widgetWithText(FilledButton, 'Send feedback'));

    // Refused: nothing was sent and no thanks message appeared.
    expect(feedback.sent, isEmpty);
    expect(
      find.textContaining('Thanks for helping us improve FurKeeper'),
      findsNothing,
    );
  });
}
