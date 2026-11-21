import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_theme.dart';
import 'package:furkeeper/ui/core/widgets/secondary_button.dart';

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
  testWidgets('SecondaryButton renders, is tall enough and taps', (
    tester,
  ) async {
    var tapped = false;
    await tester.pumpWidget(
      _host(SecondaryButton(label: 'Skip', onPressed: () => tapped = true)),
    );

    expect(find.text('Skip'), findsOneWidget);
    _expectButtonHeight(tester, find.byType(OutlinedButton));

    await tester.tap(find.byType(OutlinedButton));
    expect(tapped, isTrue);
  });

  testWidgets('SecondaryButton keeps its height when disabled', (tester) async {
    await tester.pumpWidget(
      _host(const SecondaryButton(label: 'Later', onPressed: null)),
    );

    expect(find.text('Later'), findsOneWidget);
    _expectButtonHeight(tester, find.byType(OutlinedButton));
  });
}
