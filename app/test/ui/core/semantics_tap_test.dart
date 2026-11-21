import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/app/theme/app_theme.dart';
import 'package:furkeeper/data/models/sex.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/ui/core/widgets/app_text_field.dart';
import 'package:furkeeper/ui/core/widgets/auth_scaffold.dart';
import 'package:furkeeper/ui/core/widgets/form_widgets.dart';
import 'package:furkeeper/ui/pets/widgets/pet_form_widgets.dart';

/// Custom buttons replace their children's semantics (excludeSemantics), so
/// each one must give TalkBack its own tap action. Activates every control
/// through semantics only, like a TalkBack double-tap.
void main() {
  testWidgets('TalkBack can activate every custom control', (tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    final List<String> taps = [];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                RoundBackButton(onPressed: () => taps.add('back')),
                ChoicePills<Species>(
                  options: const [Species.dog],
                  labelOf: (s) => s.label,
                  selected: null,
                  onSelected: (_) => taps.add('pill'),
                ),
                SegmentedToggle<Sex>(
                  options: Sex.values,
                  labelOf: (s) => s.label,
                  selected: null,
                  onChanged: (_) => taps.add('sex'),
                ),
                ToggleChip(
                  label: 'Not sure',
                  selected: false,
                  onChanged: (_) => taps.add('chip'),
                ),
                PhotoCircle(image: null, onTap: () => taps.add('photo')),
                DateField(
                  label: 'Birthday',
                  value: null,
                  onTap: () => taps.add('date'),
                  onClear: () {},
                ),
                AppTextField(
                  label: 'Password',
                  controller: TextEditingController(),
                  obscure: true,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    for (final String label in [
      'Back',
      'Dog',
      'Male',
      'Not sure',
      'Add pet photo',
      'Birthday, not set',
    ]) {
      tester.semantics.tap(find.semantics.byLabel(label));
    }
    await tester.pump();
    expect(taps, ['back', 'pill', 'sex', 'chip', 'photo', 'date']);

    tester.semantics.tap(find.semantics.byLabel('Show password'));
    await tester.pump();
    expect(find.bySemanticsLabel('Hide password'), findsOneWidget);
    semantics.dispose();
  });
}
