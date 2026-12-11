import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/ui/home/widgets/home_header_buttons.dart';

/// B8: the bell's unread-count badge and its TalkBack label.
Future<void> _pump(
  WidgetTester tester, {
  required int count,
  bool dot = false,
  double textScale = 1,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: Center(
            child: HeaderCircleButton(
              label: 'Notifications',
              icon: Icons.notifications_none_rounded,
              background: const Color(0xFFEEEEEE),
              color: const Color(0xFF111827),
              dot: dot,
              count: count,
              onTap: () {},
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('a count shows the number and labels "N unread"', (tester) async {
    await _pump(tester, count: 3);
    expect(find.text('3'), findsOneWidget);
    expect(find.bySemanticsLabel('Notifications, 3 unread'), findsOneWidget);
  });

  testWidgets('above 9 the badge caps at "9+"; the label keeps the number', (
    tester,
  ) async {
    await _pump(tester, count: 12);
    expect(find.text('9+'), findsOneWidget);
    expect(find.bySemanticsLabel('Notifications, 12 unread'), findsOneWidget);
  });

  testWidgets('no unread: no badge, plain label', (tester) async {
    await _pump(tester, count: 0);
    expect(find.text('0'), findsNothing);
    expect(find.bySemanticsLabel('Notifications'), findsOneWidget);
  });

  testWidgets('the count badge takes over from the dot', (tester) async {
    await _pump(tester, count: 2, dot: true);
    expect(find.text('2'), findsOneWidget);
    expect(find.bySemanticsLabel('Notifications, 2 unread'), findsOneWidget);
  });

  testWidgets('200% text: the badge does not overflow', (tester) async {
    await _pump(tester, count: 12, textScale: 2);
    expect(tester.takeException(), isNull);
    expect(find.text('9+'), findsOneWidget);
  });
}
