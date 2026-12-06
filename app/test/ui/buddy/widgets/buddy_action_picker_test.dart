import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:furkeeper/ui/buddy/widgets/buddy_action_picker.dart';

const List<BuddyActionOption<String>> _actions = [
  BuddyActionOption(value: 'hello', label: 'Say hi'),
  BuddyActionOption(value: 'walk', label: 'Walk'),
  BuddyActionOption(value: 'remind', label: 'Reminder'),
  BuddyActionOption(value: 'party', label: 'Celebrate'),
  BuddyActionOption(value: 'error', label: 'Error'),
  BuddyActionOption(value: 'sleep', label: 'Sleep'),
  BuddyActionOption(value: 'pet', label: 'Pet me'),
  BuddyActionOption(value: 'help', label: 'Help'),
];

class _PickerHarness extends StatefulWidget {
  const _PickerHarness();

  @override
  State<_PickerHarness> createState() => _PickerHarnessState();
}

class _PickerHarnessState extends State<_PickerHarness> {
  String selected = 'hello';

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Padding(
      padding: const EdgeInsets.all(12),
      child: BuddyActionPicker<String>(
        actions: _actions,
        selected: selected,
        onSelected: (String value) => setState(() => selected = value),
      ),
    ),
  );
}

void main() {
  testWidgets('shows eight caller-ordered action labels', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: _PickerHarness()));

    expect(_actions.map((BuddyActionOption<String> option) => option.label), [
      'Say hi',
      'Walk',
      'Reminder',
      'Celebrate',
      'Error',
      'Sleep',
      'Pet me',
      'Help',
    ]);
    for (final BuddyActionOption<String> option in _actions) {
      expect(find.text(option.label), findsOneWidget);
    }
  });

  testWidgets('selection is exposed and taps report the selected value', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: _PickerHarness()));
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pump();

    final Finder selected = find.bySemanticsLabel('Say hi');
    expect(
      tester
          .getSemantics(selected)
          .getSemanticsData()
          .flagsCollection
          .isSelected,
      Tristate.isTrue,
    );
    final Finder reminder = find.bySemanticsLabel('Reminder');
    expect(
      tester.getSemantics(reminder).getSemanticsData().flagsCollection.isButton,
      isTrue,
    );
    expect(
      tester
          .getSemantics(reminder)
          .getSemanticsData()
          .hasAction(SemanticsAction.tap),
      isTrue,
    );
    expect(tester.getSize(find.byKey(const Key('buddyAction-2'))).height, 48);

    await tester.tap(reminder);
    await tester.pump();
    expect(
      tester
          .getSemantics(find.bySemanticsLabel('Reminder'))
          .getSemanticsData()
          .flagsCollection
          .isSelected,
      Tristate.isTrue,
    );
    expect(
      tester
          .getSemantics(find.bySemanticsLabel('Say hi'))
          .getSemanticsData()
          .flagsCollection
          .isSelected,
      Tristate.isFalse,
    );
    semantics.dispose();
  });
}
