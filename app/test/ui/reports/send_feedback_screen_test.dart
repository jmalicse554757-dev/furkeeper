import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/repositories/report/report_error.dart';
import 'package:furkeeper/ui/core/widgets/app_background.dart';

import '../../helpers/fake_report_repositories.dart';
import '../../helpers/pump_app.dart';

void main() {
  testWidgets('Send feedback has no AppBackground decoration', (tester) async {
    final router = await pumpApp(tester);
    router.go(AppPaths.sendFeedback);
    await tester.pumpAndSettle();

    expect(find.byType(AppBackground), findsNothing);
  });

  testWidgets('rating enables feedback and repository receives the choices', (
    tester,
  ) async {
    final repo = FakeFeedbackRepository();
    final router = await pumpApp(tester, feedbackRepository: repo);
    router.push(AppPaths.sendFeedback);
    await tester.pumpAndSettle();
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.tap(find.byKey(const ValueKey('feedback-rating-5')));
    await tester.tap(find.text('Vet map'));
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('feedback-text')),
      300,
      scrollable: find.descendant(
        of: find.byKey(const ValueKey('feedback-content')),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.enterText(
      find.byKey(const ValueKey('feedback-text')),
      'Looks good',
    );
    tester.testTextInput.hide();
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Send feedback'),
          )
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Send feedback'));
    await tester.pumpAndSettle();
    expect(repo.sent, hasLength(1));
    expect(repo.sent.single.rating, 5);
    expect(repo.sent.single.canEmail, isFalse);
    expect(router.routerDelegate.currentConfiguration.uri.path, AppPaths.home);
    expect(
      find.text('Thanks for helping us improve FurKeeper!'),
      findsOneWidget,
    );
  });

  testWidgets('feedback errors show their repository message', (tester) async {
    final repo = FakeFeedbackRepository();
    final router = await pumpApp(tester, feedbackRepository: repo);
    router.push(AppPaths.sendFeedback);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('feedback-rating-4')));
    await tester.pump();
    for (final error in ReportError.values) {
      repo.failNext = error;
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Send feedback'),
            )
            .onPressed,
        isNotNull,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Send feedback'));
      await tester.pumpAndSettle();
      expect(repo.failNext, isNull);
      await tester.scrollUntilVisible(
        find.text(error.message),
        300,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('feedback-content')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text(error.message), findsOneWidget);
    }
  });

  testWidgets('feedback text limit preserves whole emoji', (tester) async {
    final router = await pumpApp(tester);
    router.go(AppPaths.sendFeedback);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('feedback-text')),
      300,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('feedback-content')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.enterText(
      find.byKey(const ValueKey('feedback-text')),
      '${'a' * 499}🐶',
    );
    final editable = tester.widget<EditableText>(
      find.byType(EditableText).last,
    );
    expect(editable.controller.text.length, lessThanOrEqualTo(500));
    expect(editable.controller.text, endsWith('a'));
  });

  testWidgets('pending feedback is saved locally and cannot be sent twice', (
    tester,
  ) async {
    final repo = FakeFeedbackRepository()
      ..nextPending = true
      ..gate = Completer<void>();
    final router = await pumpApp(tester, feedbackRepository: repo);
    router.push(AppPaths.sendFeedback);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('feedback-rating-3')));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Send feedback'));
    await tester.pump();
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    repo.gate!.complete();
    await tester.pumpAndSettle();
    expect(repo.sent, hasLength(1));
    expect(router.routerDelegate.currentConfiguration.uri.path, AppPaths.home);
    expect(
      find.text('Saved on this phone. We’ll send it when you’re back online.'),
      findsOneWidget,
    );
  });
}
