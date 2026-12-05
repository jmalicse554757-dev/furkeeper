import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/ui/buddy/buddy_playground_screen.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';

import '../../helpers/pump_app.dart';

/// The label the screen must give its pet button.
const String _petLabel = 'Pet Mochi';

/// X5: the playground's Mochi is a real button for TalkBack.
///
/// It used to be a bare `GestureDetector`, which creates no semantics node at
/// all: a screen reader never announced it and `labeledTapTargetGuideline`
/// could not flag it (nothing to flag). The widget is now wrapped in
/// `Semantics(button: true, label: …)`, and these two cases hold that in place.
void main() {
  /// Pumps the app, lets it settle on Home, then opens the playground.
  /// Widget tests keep `BuddyImage.motion` off, so nothing loops and
  /// `pumpAndSettle` is safe here.
  Future<GoRouter> open(WidgetTester tester) async {
    final GoRouter router = await pumpApp(tester);
    router.pushNamed(AppRouteNames.buddyPlayground);
    await tester.pumpAndSettle();
    expect(find.byType(BuddyPlaygroundScreen), findsOneWidget);
    return router;
  }

  testWidgets('the buddy is a labelled button TalkBack can find', (
    tester,
  ) async {
    await open(tester);
    final SemanticsHandle handle = tester.ensureSemantics();
    // The semantics tree is built on the next frame after the handle exists.
    await tester.pump();

    final Finder pet = find.bySemanticsLabel(_petLabel);
    expect(
      pet,
      findsOneWidget,
      reason: 'Mochi must be a labelled button, not a bare GestureDetector',
    );
    final SemanticsData data = tester.getSemantics(pet).getSemanticsData();
    expect(data.label, _petLabel);
    expect(data.flagsCollection.isButton, isTrue);
    expect(data.hasAction(SemanticsAction.tap), isTrue);
    handle.dispose();
  });

  testWidgets('tapping the labelled button pets the buddy (the hop runs)', (
    tester,
  ) async {
    await open(tester);

    // The hop only runs when motion is on; widget tests normally turn it off.
    // Turn it on after settling, or Mochi's idle loop would never settle.
    BuddyImage.motion = true;
    addTearDown(() => BuddyImage.motion = false);

    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pump();

    // The labelled button must be the one around Mochi, not a stray wrapper.
    final Finder pet = find.bySemanticsLabel(_petLabel);
    expect(pet, findsOneWidget);
    expect(
      find.ancestor(
        of: find.byKey(const Key('playgroundBuddy')),
        matching: pet,
      ),
      findsOneWidget,
      reason: 'the label belongs to the button around the drawing',
    );

    // The hop's Transform sits right above the buddy image.
    final Finder hop = find
        .ancestor(
          of: find.byKey(const Key('playgroundBuddy')),
          matching: find.byType(Transform),
        )
        .first;
    double hopY() => tester.widget<Transform>(hop).transform.getTranslation().y;

    expect(
      hopY(),
      moreOrLessEquals(0, epsilon: 0.001),
      reason: 'Mochi starts on the ground',
    );

    // A tap inside the button (on the drawing) runs the hop.
    await tester.tap(find.byKey(const Key('playgroundBuddy')));
    // The first frame only starts the ticker (zero elapsed), so advance after.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));
    expect(hopY(), lessThan(-1), reason: 'Tapping the button must run the hop');

    // Let the hop finish so no timer outlives the test.
    await tester.pump(const Duration(milliseconds: 400));
    handle.dispose();
  });
}
