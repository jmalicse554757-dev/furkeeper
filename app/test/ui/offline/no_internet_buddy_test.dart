import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/ui/offline/no_internet_view.dart';
import 'package:furkeeper/utils/buddy_mood.dart';

void _noop() {}

/// The view inside the app's [BuddyScope]: `null` = signed out (no setting).
Widget _view({String? buddy}) => MaterialApp(
  home: BuddyScope(
    buddy: buddy,
    child: Scaffold(body: NoInternetView(onTryAgain: _noop)),
  ),
);

void main() {
  Finder mochi() => find.descendant(
    of: find.byType(BuddyImage),
    matching: find.byType(SvgPicture),
  );

  testWidgets('signed in with Buddy "None": no Mochi', (tester) async {
    await tester.pumpWidget(_view(buddy: BuddyChoice.none));

    expect(mochi(), findsNothing);
    expect(find.text(NoInternetView.title), findsOneWidget);
  });

  testWidgets('signed in with Mochi chosen: Mochi shows', (tester) async {
    await tester.pumpWidget(_view(buddy: BuddyChoice.mochi));

    expect(mochi(), findsOneWidget);
  });

  testWidgets('signed out (no Buddy setting): Mochi shows', (tester) async {
    await tester.pumpWidget(_view());

    expect(mochi(), findsOneWidget);
  });
}
