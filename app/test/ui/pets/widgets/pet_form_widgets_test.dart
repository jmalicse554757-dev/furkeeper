import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_theme.dart';
import 'package:furkeeper/data/models/sex.dart';
import 'package:furkeeper/ui/core/widgets/form_widgets.dart';
import 'package:furkeeper/ui/pets/widgets/pet_form_widgets.dart';

Future<void> _pump(WidgetTester tester, Widget child) => tester.pumpWidget(
  MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(
      body: Padding(padding: const EdgeInsets.all(24), child: child),
    ),
  ),
);

void main() {
  group('Sex toggle (prototype pill, colors are a Nov 17 difference)', () {
    double contrast(Color a, Color b) {
      final double la = a.computeLuminance();
      final double lb = b.computeLuminance();
      return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
    }

    test('selected text colors reach 4.5:1 on their pill', () {
      expect(
        contrast(AppColors.maleText, AppColors.maleTint),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrast(AppColors.femaleText, AppColors.femaleTint),
        greaterThanOrEqualTo(4.5),
      );
    });

    Future<void> pumpSex(WidgetTester tester, Sex? sex) => _pump(
      tester,
      SegmentedToggle<Sex>(
        options: Sex.values,
        labelOf: (s) => s.label,
        selected: sex,
        onChanged: (_) {},
        styleOf: sexStyle,
      ),
    );

    BoxDecoration segment(WidgetTester tester, String label) =>
        tester
                .widget<AnimatedContainer>(
                  find.ancestor(
                    of: find.text(label),
                    matching: find.byType(AnimatedContainer),
                  ),
                )
                .decoration!
            as BoxDecoration;

    TextStyle textStyle(WidgetTester tester, String label) =>
        tester.widget<Text>(find.text(label)).style!;

    testWidgets('no icons; nothing selected: transparent, gray 15/600', (
      tester,
    ) async {
      await pumpSex(tester, null);
      expect(find.byType(Icon), findsNothing);
      for (final String label in ['Male', 'Female']) {
        expect(segment(tester, label).color, Colors.transparent);
        expect(segment(tester, label).boxShadow, isNull);
        expect(textStyle(tester, label).color, AppColors.gray);
        expect(textStyle(tester, label).fontSize, 15);
        expect(textStyle(tester, label).fontWeight, FontWeight.w600);
      }
    });

    testWidgets('Male selected: blue pill with the shadow, text 15/700', (
      tester,
    ) async {
      await pumpSex(tester, Sex.male);
      expect(segment(tester, 'Male').color, AppColors.maleTint);
      expect(segment(tester, 'Male').boxShadow, isNotEmpty);
      expect(textStyle(tester, 'Male').color, AppColors.maleText);
      expect(textStyle(tester, 'Male').fontSize, 15);
      expect(textStyle(tester, 'Male').fontWeight, FontWeight.w700);
      expect(segment(tester, 'Female').color, Colors.transparent);
      expect(textStyle(tester, 'Female').color, AppColors.gray);
    });

    testWidgets('Female selected: pink pill with the shadow, text 15/700', (
      tester,
    ) async {
      await pumpSex(tester, Sex.female);
      expect(segment(tester, 'Female').color, AppColors.femaleTint);
      expect(segment(tester, 'Female').boxShadow, isNotEmpty);
      expect(textStyle(tester, 'Female').color, AppColors.femaleText);
      expect(textStyle(tester, 'Female').fontWeight, FontWeight.w700);
    });

    testWidgets('52 px, 44 px+ taps, selected state, label read once', (
      tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await pumpSex(tester, Sex.male);

      expect(tester.getSize(find.byType(SegmentedToggle<Sex>)).height, 52);
      expect(
        tester
            .getSize(
              find
                  .ancestor(
                    of: find.text('Male'),
                    matching: find.byType(GestureDetector),
                  )
                  .first,
            )
            .height,
        greaterThanOrEqualTo(44),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Male')),
        isSemantics(
          label: 'Male',
          isButton: true,
          isSelected: true,
          hasSelectedState: true,
        ),
      );
      semantics.dispose();
    });
  });

  testWidgets('PhotoCircle: "Add pet photo", then "Change pet photo"', (
    tester,
  ) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await _pump(tester, PhotoCircle(image: null, onTap: () {}));
    expect(find.bySemanticsLabel('Add pet photo'), findsOneWidget);

    await _pump(
      tester,
      PhotoCircle(image: MemoryImage(_onePixelPng), onTap: () {}),
    );
    expect(find.bySemanticsLabel('Change pet photo'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('MochiBubble: the text is read, Mochi is not', (tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await _pump(tester, const MochiBubble("Let's meet your pet!"));

    expect(find.text("Let's meet your pet!"), findsOneWidget);
    final SemanticsNode root = tester.getSemantics(find.byType(MochiBubble));
    final List<String> labels = [];
    root.visitChildren((node) {
      labels.add(node.label);
      return true;
    });
    expect(labels.join(' '), isNot(contains('Mochi')));
    semantics.dispose();
  });
}

/// A valid 1×1 transparent PNG.
final _onePixelPng = Uint8List.fromList(const [
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x00,
  0x01,
  0x00,
  0x00,
  0x05,
  0x00,
  0x01,
  0x0D,
  0x0A,
  0x2D,
  0xB4,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
]);
