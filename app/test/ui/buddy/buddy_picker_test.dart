import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:furkeeper/ui/buddy/widgets/buddy_picker.dart';
import 'package:furkeeper/utils/buddy_mood.dart';

void main() {
  testWidgets('shows caller profiles and reports the preview selection', (
    tester,
  ) async {
    String? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BuddyPicker(
            buddies: BuddyProfile.all,
            selectedId: BuddyChoice.mochi,
            onSelected: (String id) => selected = id,
          ),
        ),
      ),
    );
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pump();

    expect(find.byKey(const Key('buddyPicker')), findsOneWidget);
    for (final BuddyProfile buddy in BuddyProfile.all) {
      expect(find.text(buddy.name), findsOneWidget);
    }
    expect(
      tester.getSemantics(find.bySemanticsLabel('Mochi')),
      matchesSemantics(
        label: 'Mochi',
        isButton: true,
        isSelected: true,
        hasSelectedState: true,
        isInMutuallyExclusiveGroup: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
      ),
    );

    await tester.tap(find.byKey(const Key('buddyPreview-shelly')));
    expect(selected, BuddyChoice.shelly);
    semantics.dispose();
  });
}
