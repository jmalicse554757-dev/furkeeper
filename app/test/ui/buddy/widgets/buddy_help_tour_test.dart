import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/ui/buddy/widgets/buddy_help_tour.dart';

Widget _tour({
  required int step,
  required String text,
  required double ringLeft,
  required VoidCallback onNext,
  required VoidCallback onSkip,
  required VoidCallback onGotIt,
}) => MaterialApp(
  home: Scaffold(
    body: Padding(
      padding: const EdgeInsets.all(16),
      child: BuddyHelpTour(
        step: step,
        text: text,
        ringLeft: ringLeft,
        onNext: onNext,
        onSkip: onSkip,
        onGotIt: onGotIt,
      ),
    ),
  ),
);

void main() {
  testWidgets('renders the four tour steps and highlights supplied position', (
    tester,
  ) async {
    int nextCalls = 0;
    int skipCalls = 0;
    int gotItCalls = 0;
    await tester.pumpWidget(
      _tour(
        step: 0,
        text: 'Tour step zero',
        ringLeft: 88,
        onNext: () => nextCalls++,
        onSkip: () => skipCalls++,
        onGotIt: () => gotItCalls++,
      ),
    );

    expect(find.text('Tour step zero'), findsOneWidget);
    final Positioned ring = tester.widget(
      find.byKey(const Key('buddyHelpRingPositioned')),
    );
    expect(ring.left, 88);
    expect(find.text('Next'), findsOneWidget);
    expect(find.text('Skip'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.tap(find.text('Skip'));
    expect(nextCalls, 1);
    expect(skipCalls, 1);
    expect(gotItCalls, 0);
  });

  testWidgets('step two uses the approved quick answers wording exactly', (
    tester,
  ) async {
    await tester.pumpWidget(
      _tour(
        step: 1,
        text: 'Tap ? for quick answers, like your next anti-rabies date.',
        ringLeft: 52,
        onNext: () {},
        onSkip: () {},
        onGotIt: () {},
      ),
    );

    expect(
      find.text('Tap ? for quick answers, like your next anti-rabies date.'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<Positioned>(find.byKey(const Key('buddyHelpRingPositioned')))
          .left,
      52,
    );
    expect(
      (tester
                  .widget<Container>(find.byKey(const Key('buddyHelpTourRing')))
                  .decoration!
              as BoxDecoration)
          .border!
          .top
          .color,
      AppColors.teal,
    );
  });

  testWidgets('final step has Got it, no ring, and calls its callback', (
    tester,
  ) async {
    int gotItCalls = 0;
    await tester.pumpWidget(
      _tour(
        step: 3,
        text: 'Tour step three',
        ringLeft: 0,
        onNext: () {},
        onSkip: () {},
        onGotIt: () => gotItCalls++,
      ),
    );

    expect(find.text('Tour step three'), findsOneWidget);
    expect(find.text('Skip'), findsNothing);
    expect(find.byKey(const Key('buddyHelpTourRing')), findsNothing);
    await tester.tap(find.text('Got it'));
    expect(gotItCalls, 1);
  });
}
