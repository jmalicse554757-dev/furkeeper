import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/guide/draft_guides.dart';
import 'package:furkeeper/data/repositories/guide/guide_repository.dart';
import 'package:furkeeper/data/repositories/guide/guide_repository_fake.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/ui/guide/guide_article_screen.dart';
import 'package:furkeeper/ui/guide/guide_screen.dart';
import 'package:furkeeper/ui/guide/widgets/draft_banner.dart';

import '../../helpers/pump_app.dart';

final Pet _bantay = Pet(
  id: 'Pet2bbbbbbbbbbbbbbbb',
  name: 'Bantay',
  species: Species.dog,
  birthday: DateTime(2023, 3, 14),
  createdAt: DateTime(2026, 1, 2),
);

Future<GoRouter> _open(WidgetTester tester, GuideRepository guides) async {
  tester.view
    ..physicalSize = const Size(1170, 2532)
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final GoRouter router = await pumpApp(
    tester,
    petRepository: PetRepositoryFake(pets: [_bantay]),
    guideRepository: guides,
  );
  router.pushNamed(AppRouteNames.guide);
  await tester.pumpAndSettle();
  return router;
}

void main() {
  testWidgets('Plan B, debug dev: drafts show with the banner; the article '
      'has no "Reviewed by" and no Add to reminders', (tester) async {
    await _open(tester, DraftGuidesRepository(inner: GuideRepositoryFake()));
    const String title = "Your dog's vaccines";
    await tester.scrollUntilVisible(find.text(title), 300);
    expect(find.text(DraftBanner.text), findsWidgets);
    expect(find.text(GuideScreen.reviewing(null)), findsNothing);

    await tester.ensureVisible(find.text(title));
    await tester.pumpAndSettle();
    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(GuideArticleScreen),
        matching: find.text(DraftBanner.text),
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Reviewed by'), findsNothing);
    expect(find.textContaining("Add to Bantay's reminders"), findsNothing);
  });

  testWidgets('without drafts (release): "still checking", no banner', (
    tester,
  ) async {
    await _open(tester, GuideRepositoryFake());
    await tester.scrollUntilVisible(
      find.text(GuideScreen.reviewing(null)),
      300,
    );
    expect(find.text(GuideScreen.reviewing(null)), findsOneWidget);
    expect(find.text(DraftBanner.text), findsNothing);
  });
}
