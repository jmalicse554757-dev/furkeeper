import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/ui/core/widgets/app_background.dart';

Future<void> _pump(
  WidgetTester tester, {
  bool icons = true,
  bool highContrast = false,
  Widget? child,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = const Size(390, 844);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(
        size: const Size(390, 844),
        highContrast: highContrast,
      ),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: AppBackground(
          icons: icons,
          page: const Color(0xFFF6F7F8),
          child: child ?? const Center(child: Text('Content')),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('page color, glows and the line icons', (tester) async {
    await _pump(tester);

    expect(
      tester.widget<ColoredBox>(find.byType(ColoredBox).first).color,
      const Color(0xFFF6F7F8),
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is GlowPainter,
      ),
      findsOneWidget,
    );
    expect(find.byType(SvgPicture), findsNWidgets(9));
    expect(find.text('Content'), findsOneWidget);
  });

  testWidgets('decoration is excluded from semantics', (tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await _pump(tester);

    final List<String> labels = find.semantics
        .byPredicate((SemanticsNode n) => n.label.isNotEmpty)
        .evaluate()
        .map((SemanticsNode n) => n.label)
        .toList();
    expect(labels, ['Content']);
    semantics.dispose();
  });

  testWidgets('taps on an icon or glow reach the content', (tester) async {
    int taps = 0;
    await _pump(
      tester,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => taps++,
        child: const SizedBox.expand(),
      ),
    );

    // The top-right heart icon and the strongest glow are here.
    await tester.tapAt(const Offset(262, 38));
    await tester.tapAt(const Offset(350, 30));
    expect(taps, 2);
  });

  testWidgets('no icons in high contrast (glows stay)', (tester) async {
    await _pump(tester, highContrast: true);
    expect(find.byType(SvgPicture), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is GlowPainter,
      ),
      findsOneWidget,
    );
  });

  testWidgets('icons: false turns them off', (tester) async {
    await _pump(tester, icons: false);
    expect(find.byType(SvgPicture), findsNothing);
  });

  test('glow spec: 4 circles, colors fade to transparent', () {
    expect(appGlows.map((g) => (g.center, g.radius)), [
      (const Offset(350, 30), 210.0),
      (const Offset(10, 250), 150.0),
      (const Offset(400, 640), 170.0),
      (const Offset(-10, 760), 120.0),
    ]);
    for (final Glow g in appGlows) {
      expect(g.colors.last.a, 0);
    }
    expect(appGlows.first.colors.first, const Color(0x8C2DD4BF));
  });
}
