import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_theme.dart';
import 'package:furkeeper/ui/core/widgets/app_text_field.dart';

Future<void> _pump(WidgetTester tester, Widget child) => tester.pumpWidget(
  MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(
      body: Padding(padding: const EdgeInsets.all(24), child: child),
    ),
  ),
);

void main() {
  testWidgets('a small field label is 13/500 secondary (Mother / Father)', (
    tester,
  ) async {
    await _pump(
      tester,
      AppTextField(
        label: 'Mother',
        controller: TextEditingController(),
        smallLabel: true,
      ),
    );
    final TextStyle style = tester.widget<Text>(find.text('Mother')).style!;
    expect(style.fontSize, 13);
    expect(style.fontWeight, FontWeight.w500);
    expect(style.color, AppColors.gray);
  });

  testWidgets('AppTextField: a 46 px field and a multi-line field', (
    tester,
  ) async {
    await _pump(
      tester,
      Column(
        children: [
          AppTextField(
            label: 'Mother',
            controller: TextEditingController(),
            minHeight: 46,
          ),
          AppTextField(
            label: 'Allergies',
            controller: TextEditingController(text: 'a\nb\nc'),
            maxLines: 4,
          ),
        ],
      ),
    );
    final RenderBox mother = tester.renderObject(
      find.descendant(
        of: find.widgetWithText(AppTextField, 'Mother'),
        matching: find.byType(InputDecorator),
      ),
    );
    expect(mother.size.height, greaterThanOrEqualTo(46));
    expect(mother.size.height, lessThan(52));
    final RenderBox allergies = tester.renderObject(
      find.descendant(
        of: find.widgetWithText(AppTextField, 'Allergies'),
        matching: find.byType(InputDecorator),
      ),
    );
    expect(allergies.size.height, greaterThan(52));
  });

  testWidgets('showCounter shows used/limit and updates on typing', (
    tester,
  ) async {
    final TextEditingController controller = TextEditingController(text: 'ab');
    addTearDown(controller.dispose);
    await _pump(
      tester,
      AppTextField(
        label: 'Notes',
        controller: controller,
        maxUtf16Units: 500,
        showCounter: true,
        minLines: 2,
        maxLines: 5,
      ),
    );
    expect(find.text('2/500'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'abcd');
    await tester.pump();
    expect(find.text('4/500'), findsOneWidget);
    // An emoji counts 2 UTF-16 units, like the Rules.
    await tester.enterText(find.byType(TextField), '🐶');
    await tester.pump();
    expect(find.text('2/500'), findsOneWidget);
  });
}
