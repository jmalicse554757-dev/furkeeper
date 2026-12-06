import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/ui/buddy/widgets/buddy_bottom_bar.dart';

void main() {
  testWidgets('three labelled 48 dp shortcuts call their callbacks', (
    tester,
  ) async {
    int adds = 0;
    int answers = 0;
    int reports = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: BuddyBottomBar(
              addRecordLabel: 'Add record',
              quickAnswersLabel: 'Quick answers',
              reportProblemLabel: 'Report a problem',
              onAddRecord: () => adds++,
              onQuickAnswers: () => answers++,
              onReportProblem: () => reports++,
            ),
          ),
        ),
      ),
    );
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pump();

    for (final (String label, String key) in [
      ('Add record', 'buddyShortcut-add-record'),
      ('Quick answers', 'buddyShortcut-quick-answers'),
      ('Report a problem', 'buddyShortcut-report-a-problem'),
    ]) {
      final Finder button = find.bySemanticsLabel(label);
      expect(
        tester.getSemantics(button).getSemanticsData().flagsCollection.isButton,
        isTrue,
      );
      expect(
        tester
            .getSemantics(button)
            .getSemanticsData()
            .hasAction(SemanticsAction.tap),
        isTrue,
      );
      expect(tester.getSize(find.byKey(Key(key))).height, 48);
      await tester.tap(button);
    }

    expect(adds, 1);
    expect(answers, 1);
    expect(reports, 1);
    expect(
      (tester
                  .widget<Container>(find.byKey(const Key('buddyBottomBar')))
                  .decoration!
              as BoxDecoration)
          .color,
      AppColors.white,
    );
    semantics.dispose();
  });
}
