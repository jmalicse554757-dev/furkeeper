import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/ui/onboarding/welcome_screen.dart';
import 'package:furkeeper/ui/onboarding/widgets/buddy_parade.dart';
import 'package:furkeeper/utils/buddy_mood.dart';

import '../../../helpers/fake_session.dart';
import '../../../helpers/pump_app.dart';

Future<void> _pump(
  WidgetTester tester, {
  bool reduceMotion = false,
  String? buddy,
}) => tester.pumpWidget(
  MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: BuddyScope(
        buddy: buddy,
        child: const Center(child: SizedBox(width: 342, child: BuddyParade())),
      ),
    ),
  ),
);

double _left(WidgetTester tester, String id) =>
    tester.getTopLeft(find.byKey(Key('parade_$id'))).dx;

void main() {
  tearDown(() => BuddyImage.motion = false);

  test('walk path: out, turn, back, turn (prototype fk-walk)', () {
    expect(BuddyParade.walkAt(0), (0.0, false));
    expect(BuddyParade.walkAt(0.24), (0.5, false));
    expect(BuddyParade.walkAt(0.49), (1.0, false));
    final (double back, bool left) = BuddyParade.walkAt(0.74);
    expect(back, closeTo(0.5, 1e-9));
    expect(left, isTrue);
    expect(BuddyParade.walkAt(0.99), (0.0, false));
    expect(BuddyParade.walkAt(1.24), (0.5, false)); // loops
  });

  test('every Buddy walks, each with its own speed and start', () {
    expect(BuddyParade.walks.keys, BuddyChoice.buddies);
    expect(BuddyParade.walks.values.map((w) => w.$1.inSeconds), [
      12,
      15,
      11,
      13,
      28,
    ]);
  });

  testWidgets('all 5 Buddies are on the line', (tester) async {
    await _pump(tester);
    for (final String id in BuddyChoice.buddies) {
      expect(find.byKey(Key('parade_$id')), findsOneWidget, reason: id);
    }
    expect(find.byType(SvgPicture), findsNWidgets(5));
  });

  testWidgets('shows for everyone, "None" included (brand screen)', (
    tester,
  ) async {
    await _pump(tester, buddy: BuddyChoice.none);
    expect(find.byType(SvgPicture), findsNWidgets(5));
  });

  testWidgets('motion: the Buddies walk', (tester) async {
    BuddyImage.motion = true;
    await _pump(tester);
    final double before = _left(tester, 'mochi');
    await tester.pump(const Duration(seconds: 2));
    expect(_left(tester, 'mochi'), greaterThan(before));
    expect(tester.hasRunningAnimations, isTrue);
    await _pump(tester, reduceMotion: true); // stop the ticker
  });

  testWidgets('BR-30: reduce motion → still, spread along the line', (
    tester,
  ) async {
    BuddyImage.motion = true;
    await _pump(tester, reduceMotion: true);
    expect(tester.hasRunningAnimations, isFalse);
    final List<double> xs = [
      for (final String id in BuddyChoice.buddies) _left(tester, id),
    ];
    for (int i = 1; i < xs.length; i++) {
      expect(xs[i], greaterThan(xs[i - 1]));
    }
    await tester.pump(const Duration(seconds: 2));
    expect(_left(tester, 'kiki'), xs[1]);
  });

  testWidgets('screen readers skip the parade', (tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await _pump(tester);
    expect(
      find.bySemanticsLabel(RegExp('Mochi|Kiki|Bun|Pip|Shelly')),
      findsNothing,
    );
    semantics.dispose();
  });

  testWidgets('Splash never waits for the parade (motion on)', (tester) async {
    BuddyImage.motion = true;
    final FakeSession session = FakeSession(
      status: SessionStatus.signedOut,
      onboardingSeen: false,
      settings: const UserSettings(buddy: BuddyChoice.none),
    );
    await pumpApp(tester, session: session, settle: false);
    expect(find.byType(BuddyParade), findsOneWidget);
    expect(find.text(BuddyParade.caption), findsOneWidget);
    // Same 2 s minimum as before; the parade keeps walking meanwhile.
    await tester.pump(const Duration(milliseconds: 2100));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.byType(BuddyParade), findsNothing);
  });
}
