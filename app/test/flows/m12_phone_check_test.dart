import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/guide.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/guide/guide_repository_fake.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/utils/care_guide.dart';

import '../helpers/pump_app.dart';

/// F25: the M12 steps of docs/handoff/Final_phone_check.md that do not need a
/// real phone. "A vet-reviewed article is uploaded by the script" and the
/// browser link need a real phone / the laptop.

final Pet _bantay = Pet(
  id: 'Pet2bbbbbbbbbbbbbbbb',
  name: 'Bantay',
  species: Species.dog,
  birthday: DateTime(2023, 3, 14),
  createdAt: DateTime(2026, 1, 2),
);

final Pet _bun = Pet(
  id: 'Pet3cccccccccccccccc',
  name: 'Bun',
  species: Species.rabbit,
  createdAt: DateTime(2026, 1, 3),
);

Guide _guide({
  String id = 'dog-vaccines',
  String topic = 'vaccines',
  String title = "Your dog's vaccines",
  Species species = Species.dog,
}) => Guide(
  id: id,
  species: species,
  ageFromWeeks: 0,
  ageToWeeks: 1040,
  topic: topic,
  title: title,
  body:
      '## Anti-rabies every year\n\nYour vet gives the right dose.\n\n'
      '$guideFooter',
  sourceUrls: const ['https://wsava.org/guidelines'],
  reviewedBy: 'Dr. A. Santos, DVM',
  reviewedAt: DateTime(2026, 11, 20),
);

Future<GoRouter> _openGuide(
  WidgetTester tester, {
  List<Pet> pets = const [],
  List<Guide> guides = const [],
}) async {
  final GoRouter router = await pumpApp(
    tester,
    petRepository: PetRepositoryFake(pets: pets),
    recordRepository: RecordRepositoryFake(),
    guideRepository: GuideRepositoryFake(guides: guides),
  );
  router.pushNamed(AppRouteNames.guide);
  await tester.pumpAndSettle();
  return router;
}

void main() {
  // ---------- A) Guide home (page 31) ----------

  testWidgets('M12-A1 one chip per pet, and a rabbit gets guide soon', (
    tester,
  ) async {
    await _openGuide(tester, pets: [_bantay, _bun]);

    expect(find.textContaining('Bantay'), findsWidgets);
    expect(find.textContaining('Bun'), findsWidgets);
    expect(find.textContaining('guide soon'), findsWidgets);
  });

  testWidgets('M12-A2 the month card matches the pet age, no doses', (
    tester,
  ) async {
    await _openGuide(tester, pets: [_bantay]);

    expect(find.textContaining('THIS MONTH FOR BANTAY'), findsWidgets);
    expect(find.textContaining('anti-rabies'), findsWidgets);
    expect(find.textContaining('mg'), findsNothing);
  });

  testWidgets('M12-A3 with no vet-reviewed articles it says still checking', (
    tester,
  ) async {
    await _openGuide(tester, pets: [_bantay]);
    await tester.scrollUntilVisible(
      find.textContaining('still checking'),
      240,
      scrollable: find.byType(Scrollable).first,
    );

    expect(find.textContaining('still checking'), findsWidgets);
  });

  // ---------- B) Article (page 32) ----------

  testWidgets('M12-B1 a reviewed article shows the title, read time and sources', (
    tester,
  ) async {
    final GoRouter router = await _openGuide(
      tester,
      pets: [_bantay],
      guides: [_guide()],
    );
    router.pushNamed(
      AppRouteNames.guideArticle,
      pathParameters: {AppRouteParams.articleId: 'dog-vaccines'},
    );
    await tester.pumpAndSettle();

    expect(find.text("Your dog's vaccines"), findsWidgets);
    expect(find.textContaining('Pet care guide · '), findsWidgets);
    expect(find.textContaining('Reviewed by Dr. A. Santos, DVM'), findsWidgets);
    expect(find.textContaining('Sources'), findsWidgets);
  });

  testWidgets('M12-B3 an article can add the suggested reminders', (
    tester,
  ) async {
    final GoRouter router = await _openGuide(
      tester,
      pets: [_bantay],
      guides: [_guide()],
    );
    router.pushNamed(
      AppRouteNames.guideArticle,
      pathParameters: {AppRouteParams.articleId: 'dog-vaccines'},
      queryParameters: {AppRouteParams.petQuery: _bantay.id},
    );
    await tester.pumpAndSettle();

    expect(find.textContaining("Add to Bantay's reminders"), findsWidgets);
  });
}
