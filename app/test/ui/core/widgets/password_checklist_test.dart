import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/ui/core/widgets/password_checklist.dart';

void main() {
  Future<TextEditingController> pump(WidgetTester tester) async {
    final TextEditingController c = TextEditingController();
    addTearDown(c.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PasswordChecklist(controller: c)),
      ),
    );
    return c;
  }

  Color iconColor(WidgetTester tester, int i) =>
      tester.widgetList<Icon>(find.byType(Icon)).elementAt(i).color!;

  testWidgets('three rows; empty → none met', (tester) async {
    await pump(tester);
    expect(find.text('8+ characters'), findsOneWidget);
    expect(find.text('A lowercase letter'), findsOneWidget);
    expect(find.text('A number'), findsOneWidget);
    expect(find.byIcon(Icons.radio_button_unchecked_rounded), findsNWidgets(3));
    expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
  });

  testWidgets('updates as the text changes (teal ✓ when met)', (tester) async {
    final TextEditingController c = await pump(tester);
    c.text = 'abc1';
    await tester.pump();
    expect(find.byIcon(Icons.check_circle_rounded), findsNWidgets(2));
    expect(iconColor(tester, 0), AppColors.gray); // 8+ not yet
    expect(iconColor(tester, 1), AppColors.teal700);
    expect(iconColor(tester, 2), AppColors.teal700);
    c.text = 'abcdefg1';
    await tester.pump();
    expect(find.byIcon(Icons.check_circle_rounded), findsNWidgets(3));
    c.clear();
    await tester.pump();
    expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
  });

  testWidgets('TalkBack reads each row with done / not yet', (tester) async {
    final TextEditingController c = await pump(tester);
    c.text = 'ABCDEFGH';
    await tester.pump();
    expect(find.bySemanticsLabel('8+ characters, done'), findsOneWidget);
    expect(find.bySemanticsLabel('A lowercase letter, not yet'), findsOne);
    expect(find.bySemanticsLabel('A number, not yet'), findsOneWidget);
  });

  testWidgets('fits 360 dp at 200 % text', (tester) async {
    tester.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(tester);
    expect(tester.takeException(), isNull);
  });
}
