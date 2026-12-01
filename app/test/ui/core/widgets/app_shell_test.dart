import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_theme.dart';
import 'package:furkeeper/ui/core/widgets/app_shell.dart';

Future<List<int>> _pump(WidgetTester tester, {int current = 1}) async {
  final List<int> taps = [];
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        bottomNavigationBar: AppTabBar(
          currentIndex: current,
          onSelected: taps.add,
        ),
      ),
    ),
  );
  return taps;
}

TextStyle _label(WidgetTester tester, String text) =>
    tester.widget<Text>(find.text(text)).style!;

void main() {
  testWidgets('4 tabs with the prototype icons; no Material bar', (
    tester,
  ) async {
    await _pump(tester);

    expect(find.byType(NavigationBar), findsNothing);
    for (final (String label, IconData icon) in [
      ('Home', Icons.home_outlined),
      ('Pets', Icons.favorite_border_rounded),
      ('Vets', Icons.location_on_outlined),
      ('Profile', Icons.person_outline_rounded),
    ]) {
      expect(find.text(label), findsOneWidget);
      expect(find.byIcon(icon), findsOneWidget);
    }
  });

  testWidgets('active tab: Teal 700-weight label; others gray 600, 11 px', (
    tester,
  ) async {
    await _pump(tester, current: 1);

    expect(_label(tester, 'Pets').color, AppColors.teal700);
    expect(_label(tester, 'Pets').fontWeight, FontWeight.w700);
    expect(_label(tester, 'Pets').fontSize, 11);
    expect(
      tester.widget<Icon>(find.byIcon(Icons.favorite_border_rounded)).color,
      AppColors.teal,
    );
    for (final String other in ['Home', 'Vets', 'Profile']) {
      expect(_label(tester, other).color, AppColors.gray);
      expect(_label(tester, other).fontWeight, FontWeight.w600);
    }
  });

  testWidgets('white, 78 px, 1 px #F3F4F6 top line', (tester) async {
    await _pump(tester);

    expect(tester.getSize(find.byType(AppTabBar)).height, 78);
    final BoxDecoration box =
        tester
                .widget<Container>(
                  find
                      .descendant(
                        of: find.byType(AppTabBar),
                        matching: find.byType(Container),
                      )
                      .first,
                )
                .decoration!
            as BoxDecoration;
    expect(box.color, AppColors.white);
    expect((box.border! as Border).top.color, const Color(0xFFF3F4F6));
    expect((box.border! as Border).top.width, 1);
  });

  testWidgets('taps report the index; selected state for TalkBack', (
    tester,
  ) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    final List<int> taps = await _pump(tester, current: 0);

    await tester.tap(find.text('Vets'));
    expect(taps, [2]);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Home')),
      isSemantics(
        label: 'Home',
        isButton: true,
        isSelected: true,
        hasSelectedState: true,
        hasTapAction: true,
      ),
    );
    expect(
      tester.getSize(find.bySemanticsLabel('Vets')).height,
      greaterThan(44),
    );
    semantics.dispose();
  });
}
