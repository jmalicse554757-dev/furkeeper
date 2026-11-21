import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_theme.dart';
import 'package:furkeeper/data/models/sex.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/ui/core/widgets/app_text_field.dart';
import 'package:furkeeper/ui/core/widgets/form_widgets.dart';
import 'package:furkeeper/utils/date_text.dart';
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
  test('shortDate: "Aug 12, 2024"', () {
    expect(shortDate(DateTime(2024, 8, 12)), 'Aug 12, 2024');
    expect(shortDate(DateTime(2026, 1, 1)), 'Jan 1, 2026');
    expect(shortDate(DateTime(2025, 12, 31)), 'Dec 31, 2025');
  });

  group('ChoicePills', () {
    testWidgets('shows every option; none selected; tap selects', (
      tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      Species? picked;
      await _pump(
        tester,
        StatefulBuilder(
          builder: (context, setState) => ChoicePills<Species>(
            options: Species.values,
            labelOf: (s) => s.label,
            selected: picked,
            onSelected: (s) => setState(() => picked = s),
          ),
        ),
      );

      for (final Species s in Species.values) {
        expect(find.text(s.label), findsOneWidget);
      }
      expect(
        tester.getSemantics(find.bySemanticsLabel('Dog')),
        isSemantics(isButton: true, isSelected: false, hasSelectedState: true),
      );

      await tester.tap(find.text('Cat'));
      await tester.pumpAndSettle();

      expect(picked, Species.cat);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Cat')),
        isSemantics(isButton: true, isSelected: true, hasSelectedState: true),
      );
      semantics.dispose();
    });

    testWidgets('on a 390 px screen: pills sized to their text, ≤ 2 rows', (
      tester,
    ) async {
      // Real glyph widths (the default test font draws every letter as a
      // square).
      await tester.runAsync(() async {
        final FontLoader font = FontLoader('PlusJakartaSans')
          ..addFont(
            rootBundle.load(
              'assets/fonts/plus_jakarta_sans/PlusJakartaSans-SemiBold.ttf',
            ),
          );
        await font.load();
      });
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      await _pump(
        tester,
        ChoicePills<Species>(
          options: Species.values,
          labelOf: (s) => s.label,
          selected: Species.dog,
          onSelected: (_) {},
        ),
      );

      final Set<double> rows = {};
      for (final Species s in Species.values) {
        final Finder pill = find.ancestor(
          of: find.text(s.label),
          matching: find.byType(AnimatedContainer),
        );
        final Rect box = tester.getRect(pill);
        expect(box.width, lessThan(390 / 2), reason: s.label);
        expect(box.height, 38, reason: s.label);
        rows.add(box.top);
      }
      expect(rows.length, lessThanOrEqualTo(2));
    });

    testWidgets('each pill has a 44 px tap area', (tester) async {
      await _pump(
        tester,
        ChoicePills<Species>(
          options: Species.values,
          labelOf: (s) => s.label,
          selected: null,
          onSelected: (_) {},
        ),
      );
      final Size size = tester.getSize(
        find.ancestor(of: find.text('Dog'), matching: find.byType(InkWell)),
      );
      expect(size.height, greaterThanOrEqualTo(44));
    });
  });

  group('SegmentedToggle', () {
    testWidgets('select, then tap again to clear; selected state exposed', (
      tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      Sex? sex;
      await _pump(
        tester,
        StatefulBuilder(
          builder: (context, setState) => SegmentedToggle<Sex>(
            options: Sex.values,
            labelOf: (s) => s.label,
            selected: sex,
            onChanged: (s) => setState(() => sex = s),
          ),
        ),
      );

      await tester.tap(find.text('Female'));
      await tester.pumpAndSettle();
      expect(sex, Sex.female);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Female')),
        isSemantics(isButton: true, isSelected: true, hasSelectedState: true),
      );

      await tester.tap(find.text('Female'));
      await tester.pumpAndSettle();
      expect(sex, isNull);
      semantics.dispose();
    });
  });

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

  testWidgets('ToggleChip looks like pages 5/9: outlined white pill', (
    tester,
  ) async {
    BoxDecoration pill() =>
        tester
                .widget<Container>(
                  find
                      .ancestor(
                        of: find.text('Not sure'),
                        matching: find.byType(Container),
                      )
                      .first,
                )
                .decoration!
            as BoxDecoration;
    TextStyle text() => tester.widget<Text>(find.text('Not sure')).style!;

    await _pump(
      tester,
      ToggleChip(label: 'Not sure', selected: false, onChanged: (_) {}),
    );
    expect(pill().color, AppColors.white);
    expect((pill().border! as Border).top.color, const Color(0xFFE5E7EB));
    expect((pill().border! as Border).top.width, 1);
    expect(text().color, AppColors.gray);
    expect(text().fontSize, 12);
    expect(text().fontWeight, FontWeight.w700);
    expect(find.byType(Icon), findsNothing);

    await _pump(
      tester,
      ToggleChip(label: 'Not sure', selected: true, onChanged: (_) {}),
    );
    expect(pill().color, const Color(0xFFF0FDFA));
    expect((pill().border! as Border).top.color, const Color(0xFF0D9488));
    expect((pill().border! as Border).top.width, 1.5);
    expect(text().color, AppColors.teal700);
  });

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

  testWidgets('ToggleChip: toggled state, 44 px tap area', (tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    bool on = false;
    await _pump(
      tester,
      StatefulBuilder(
        builder: (context, setState) => ToggleChip(
          label: 'Not sure',
          selected: on,
          onChanged: (v) => setState(() => on = v),
        ),
      ),
    );

    await tester.tap(find.text('Not sure'));
    await tester.pumpAndSettle();

    expect(on, isTrue);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Not sure')),
      isSemantics(isButton: true, isToggled: true, hasToggledState: true),
    );
    expect(
      tester
          .getSize(
            find.ancestor(
              of: find.text('Not sure'),
              matching: find.byType(InkWell),
            ),
          )
          .height,
      greaterThanOrEqualTo(44),
    );
    semantics.dispose();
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

  group('DateField', () {
    testWidgets('placeholder, then the date and a clear button', (
      tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      DateTime? date;
      int taps = 0;
      await _pump(
        tester,
        StatefulBuilder(
          builder: (context, setState) => DateField(
            label: 'Birthday',
            value: date,
            onTap: () => setState(() {
              taps++;
              date = DateTime(2024, 8, 12);
            }),
            onClear: () => setState(() => date = null),
          ),
        ),
      );

      expect(find.text('Pick a date'), findsOneWidget);
      expect(find.bySemanticsLabel('Birthday, not set'), findsOneWidget);

      await tester.tap(find.text('Pick a date'));
      await tester.pumpAndSettle();
      expect(taps, 1);
      expect(find.text('Aug 12, 2024'), findsOneWidget);
      expect(find.bySemanticsLabel('Birthday, Aug 12, 2024'), findsOneWidget);

      await tester.tap(find.byTooltip('Clear Birthday'));
      await tester.pumpAndSettle();
      expect(find.text('Pick a date'), findsOneWidget);
      semantics.dispose();
    });
  });

  testWidgets('confirmDiscardChanges: Discard → true, Keep editing → false', (
    tester,
  ) async {
    final List<bool> answers = [];
    await _pump(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () async =>
              answers.add(await confirmDiscardChanges(context)),
          child: const Text('leave'),
        ),
      ),
    );

    await tester.tap(find.text('leave'));
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('leave'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();

    expect(answers, [false, true]);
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
