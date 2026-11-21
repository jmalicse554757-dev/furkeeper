import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_theme.dart';
import 'package:furkeeper/ui/core/widgets/primary_button.dart';

Widget _host(Widget child) {
  return MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(body: Center(child: child)),
  );
}

void _expectButtonHeight(WidgetTester tester, Finder finder) {
  final double height = tester.getSize(finder).height;
  expect(height, greaterThanOrEqualTo(AppSpacing.minTouchTarget));
  expect(height, AppSpacing.buttonHeight);
}

void main() {
  testWidgets('PrimaryButton renders, is tall enough and taps', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      _host(PrimaryButton(label: 'Save', onPressed: () => tapped = true)),
    );

    expect(find.text('Save'), findsOneWidget);
    _expectButtonHeight(tester, find.byType(FilledButton));

    await tester.tap(find.byType(FilledButton));
    expect(tapped, isTrue);
  });

  testWidgets('PrimaryButton keeps its height when disabled or with an icon', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const PrimaryButton(label: 'Add', icon: Icons.add, onPressed: null),
      ),
    );

    expect(find.text('Add'), findsOneWidget);
    expect(find.byIcon(Icons.add), findsOneWidget);
    _expectButtonHeight(tester, find.bySubtype<FilledButton>());
  });
}
