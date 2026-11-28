import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/report.dart';
import 'package:furkeeper/data/repositories/report/report_error.dart';
import 'package:furkeeper/ui/core/widgets/app_background.dart';
import 'package:furkeeper/ui/reports/report_problem_screen.dart';

import '../../helpers/fake_report_repositories.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/signed_in_account.dart';

void main() {
  testWidgets('Report a problem has no AppBackground decoration', (
    tester,
  ) async {
    final router = await pumpApp(tester);
    router.go(AppPaths.reportProblem);
    await tester.pumpAndSettle();

    expect(find.byType(AppBackground), findsNothing);
  });

  testWidgets('category can be preselected and send is gated by text', (
    tester,
  ) async {
    final repo = FakeReportRepository();
    final router = await pumpApp(tester, reportRepository: repo);
    router.go(
      AppPaths.reportProblem,
      extra: const ReportProblemArgs(category: ReportCategory.clinicInfo),
    );
    await tester.pumpAndSettle();
    expect(find.text('Report a problem'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Send report'),
          )
          .onPressed,
      isNull,
    );
    expect(find.bySemanticsLabel('Clinic info'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('report-text')),
      300,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('report-content')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.enterText(
      find.byKey(const ValueKey('report-text')),
      'Map does not open',
    );
    tester.testTextInput.hide();
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Send report'),
          )
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.text('Send report'));
    await tester.pumpAndSettle();
    expect(repo.reports, hasLength(1));
    expect(repo.reports.single.category, ReportCategory.clinicInfo);
  });

  testWidgets('report error messages come from ReportError', (tester) async {
    final repo = FakeReportRepository();
    final router = await pumpApp(tester, reportRepository: repo);
    router.go(AppPaths.reportProblem);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Other'));
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('report-text')),
      300,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('report-content')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.enterText(
      find.byKey(const ValueKey('report-text')),
      'Something broke',
    );
    tester.testTextInput.hide();
    await tester.pump();
    for (final error in ReportError.values) {
      repo.failNext = error;
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Send report'),
            )
            .onPressed,
        isNotNull,
      );
      await tester.tap(find.text('Send report'));
      await tester.pumpAndSettle();
      expect(repo.failNext, isNull);
      await tester.scrollUntilVisible(
        find.text(error.message),
        300,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('report-content')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text(error.message), findsOneWidget);
    }
  });

  testWidgets('five reports today shows the daily limit message', (
    tester,
  ) async {
    final repo = FakeReportRepository()..sentToday = 5;
    final router = await pumpApp(tester, reportRepository: repo);
    router.go(AppPaths.reportProblem);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Other'));
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('report-text')),
      300,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('report-content')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.enterText(
      find.byKey(const ValueKey('report-text')),
      'One more report',
    );
    tester.testTextInput.hide();
    await tester.pump();
    await tester.tap(find.text('Send report'));
    await tester.pumpAndSettle();
    expect(find.text(ReportError.reportLimit.message), findsOneWidget);
    expect(repo.reports, isEmpty);
  });

  testWidgets('success replaces the form and Back returns to the app', (
    tester,
  ) async {
    final repo = FakeReportRepository();
    // Profile (11) reads the signed-in account.
    final account = signedInAccount();
    final router = await pumpApp(
      tester,
      reportRepository: repo,
      authRepository: account.auth,
      userRepository: account.users,
    );
    router.go(AppPaths.profile);
    await tester.pumpAndSettle();
    router.push(AppPaths.myReports);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Report a new problem'));
    await tester.pumpAndSettle();
    expect(find.text('Report a problem'), findsOneWidget);
    await tester.tap(find.text('Other'));
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('report-text')),
      300,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('report-content')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.enterText(
      find.byKey(const ValueKey('report-text')),
      'The app closed unexpectedly',
    );
    tester.testTextInput.hide();
    await tester.pump();
    await tester.tap(find.text('Send report'));
    await tester.pumpAndSettle();
    expect(find.text('My reports'), findsOneWidget);
    expect(find.text('No reports yet.'), findsNothing);
    expect(router.canPop(), isTrue);
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('Profile'), findsWidgets);
  });

  testWidgets('500 dog emojis fit the report limit and the 501st is blocked', (
    tester,
  ) async {
    final router = await pumpApp(tester);
    router.go(AppPaths.reportProblem);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('report-text')),
      300,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('report-content')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    final String fiveHundredDogs = List.filled(500, '🐶').join();
    await tester.enterText(
      find.byKey(const ValueKey('report-text')),
      fiveHundredDogs,
    );
    final editable = tester.widget<EditableText>(
      find.byType(EditableText).last,
    );
    expect(editable.controller.text, fiveHundredDogs);
    expect(editable.controller.text.length, reportTextLimit);
    await tester.enterText(
      find.byKey(const ValueKey('report-text')),
      '$fiveHundredDogs🐶',
    );
    expect(editable.controller.text, fiveHundredDogs);
    await tester.scrollUntilVisible(
      find.text(
        'We attach only the app version, Android version and phone model.',
      ),
      300,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('report-content')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(
      find.text(
        'We attach only the app version, Android version and phone model.',
      ),
      findsOneWidget,
    );
  });
}
