import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:furkeeper/ui/buddy/buddy_playground_viewmodel.dart';
import 'package:furkeeper/ui/buddy/buddy_quick_answers_sheet.dart';

void main() {
  testWidgets('shows ViewModel answers, suggestion and law-required marker', (
    tester,
  ) async {
    const QuickAnswer suggested = QuickAnswer(
      kind: QuickAnswerKind.nextDue,
      title: 'Kaido · Deworming',
      subtitle: 'Next Jan 20, 2027 · Suggested · ask your vet',
      suggested: true,
    );
    const QuickAnswer rabies = QuickAnswer(
      kind: QuickAnswerKind.nextRabies,
      title: 'Kaido · Anti-rabies',
      subtitle: 'Add anti-rabies record · required by law',
      lawRequired: true,
    );
    const QuickAnswer allCaughtUp = QuickAnswer(
      kind: QuickAnswerKind.allCaughtUp,
      title: BuddyPlaygroundViewModel.allCaughtUpTitle,
      subtitle: BuddyPlaygroundViewModel.allCaughtUpText,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BuddyQuickAnswersSheet(
            title: 'Quick answers',
            answers: const [allCaughtUp, suggested, rabies],
            onOpenAnswer: (_) {},
          ),
        ),
      ),
    );

    expect(find.text('All caught up'), findsOneWidget);
    expect(find.text(BuddyPlaygroundViewModel.allCaughtUpText), findsOneWidget);
    expect(find.text('Suggested'), findsOneWidget);
    expect(find.text('Next Jan 20, 2027 · ask your vet'), findsOneWidget);
    expect(find.byKey(const Key('quickAnswerRequiredByLaw')), findsOneWidget);
    expect(find.text(rabies.subtitle), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('route rows return their ViewModel answer to the caller', (
    tester,
  ) async {
    const QuickAnswer guide = QuickAnswer(
      kind: QuickAnswerKind.guide,
      title: 'Pet care guide',
      subtitle: 'Simple care steps for first-time owners',
      routeName: 'guide',
    );
    QuickAnswer? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BuddyQuickAnswersSheet(
            title: 'Quick answers',
            answers: const [guide],
            onOpenAnswer: (QuickAnswer answer) => selected = answer,
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('quickAnswer-guide-Pet care guide')));
    expect(selected, guide);
  });
}
