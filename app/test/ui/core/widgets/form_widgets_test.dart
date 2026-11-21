import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_theme.dart';
import 'package:furkeeper/data/models/sex.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/ui/core/widgets/form_widgets.dart';

Future<void> _pump(WidgetTester tester, Widget child) => tester.pumpWidget(
  MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(
      body: Padding(padding: const EdgeInsets.all(24), child: child),
    ),
  ),
);

void main() {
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
}
