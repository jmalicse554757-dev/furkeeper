import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/guide.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/guide/guide_repository_fake.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/ui/guide/guide_article_screen.dart';
import 'package:furkeeper/ui/guide/guide_screen.dart';
import 'package:furkeeper/utils/care_guide.dart';

import '../../helpers/pump_app.dart';

final DateTime _now = DateTime.now();

final Pet _mingming = Pet(
  id: 'Pet1aaaaaaaaaaaaaaaa',
  name: 'Mingming',
  species: Species.cat,
  birthday: DateTime(_now.year, _now.month, _now.day - 84),
  createdAt: DateTime(2026, 1, 1),
);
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
  String id = 'cat-vaccines',
  String topic = 'vaccines',
  String title = "Your cat's vaccines",
  String body =
      '## Kitten core protection\n\nCore doses every 2–4 weeks. Your vet '
      'gives the right dose.\n\n$guideFooter',
}) => Guide(
  id: id,
  species: Species.cat,
  ageFromWeeks: 0,
  ageToWeeks: 1040,
  topic: topic,
  title: title,
  body: body,
  sourceUrls: const ['https://wsava.org/guidelines'],
  reviewedBy: 'Dr. A. Santos, DVM',
  reviewedAt: DateTime(2026, 11, 20),
);

void _phone(WidgetTester tester) {
  tester.view
    ..physicalSize = const Size(1170, 2532)
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Future<GoRouter> _open(
  WidgetTester tester, {
  List<Pet>? pets,
  List<Guide> guides = const [],
  RecordRepositoryFake? records,
}) async {
  _phone(tester);
  final GoRouter router = await pumpApp(
    tester,
    petRepository: PetRepositoryFake(pets: pets ?? [_mingming, _bantay]),
    recordRepository: records ?? RecordRepositoryFake(),
    guideRepository: GuideRepositoryFake(guides: guides),
  );
  router.pushNamed(AppRouteNames.guide);
  await tester.pumpAndSettle();
  return router;
}

void main() {
  group('Pet care guide (31)', () {
    testWidgets('pet chips, this month, what to do at this age', (
      tester,
    ) async {
      await _open(tester);
      expect(find.text(GuideScreen.title), findsOneWidget);
      expect(find.text('Mingming · kitten'), findsOneWidget);
      expect(find.text('Bantay · adult'), findsOneWidget);
      expect(find.text('THIS MONTH FOR MINGMING'), findsOneWidget);
      expect(find.text('Mingming is 12 weeks old'), findsOneWidget);
      expect(find.text(GuideScreen.atThisAge), findsOneWidget);
      expect(find.textContaining('kitten shot (FVRCP)'), findsWidgets);

      await tester.tap(find.text('Bantay · adult'));
      await tester.pumpAndSettle();
      expect(find.text('THIS MONTH FOR BANTAY'), findsOneWidget);
      expect(find.text('Vaccine: anti-rabies every year'), findsOneWidget);
    });

    testWidgets('BR-41: no published article yet → the vet-review note', (
      tester,
    ) async {
      await _open(tester);
      await tester.scrollUntilVisible(
        find.text(GuideScreen.reviewing(null)),
        300,
      );
      expect(find.text(GuideScreen.reviewing(null)), findsOneWidget);
      await tester.scrollUntilVisible(find.text(guideFooter), 300);
      expect(find.text(guideFooter), findsOneWidget);
    });

    testWidgets('BR-44: other species → coming soon', (tester) async {
      await _open(tester, pets: [_bun]);
      expect(find.textContaining(guideComingSoon), findsOneWidget);
      expect(find.text(GuideScreen.atThisAge), findsNothing);
    });

    testWidgets('no pets: Dog / Cat chips with a young pet stage', (
      tester,
    ) async {
      await _open(tester, pets: const []);
      expect(find.text('FOR A NEW PUPPY'), findsOneWidget);
      await tester.tap(find.text('Cat'));
      await tester.pumpAndSettle();
      expect(find.text('FOR A NEW KITTEN'), findsOneWidget);
    });
  });

  group('Guide article (32)', () {
    Future<void> openArticle(
      WidgetTester tester, {
      required Guide guide,
      RecordRepositoryFake? records,
    }) async {
      await _open(tester, guides: [guide], records: records);
      await tester.scrollUntilVisible(find.text(guide.title), 300);
      await tester.tap(find.text(guide.title));
      await tester.pumpAndSettle();
    }

    testWidgets('BR-41: body, sources, reviewed by, footer; no SOS here', (
      tester,
    ) async {
      await openArticle(tester, guide: _guide());
      expect(find.byType(GuideArticleScreen), findsOneWidget);
      expect(find.text('Pet care guide · 1 min read'), findsOneWidget);
      expect(find.text('Kitten core protection'), findsOneWidget);
      expect(find.text('wsava.org'), findsOneWidget);
      expect(
        find.text('Reviewed by Dr. A. Santos, DVM on Nov 20, 2026'),
        findsOneWidget,
      );
      expect(find.text(guideFooter), findsOneWidget);
      expect(find.text(GuideArticleScreen.sosLine), findsNothing);
    });

    testWidgets('BR-44: foods to never feed show the SOS link', (tester) async {
      await openArticle(
        tester,
        guide: _guide(
          id: 'cat-foods-never-feed',
          topic: 'never-feed',
          title: 'Foods to keep away from cats',
          body:
              'Lilies are dangerous.\n\n${GuideArticleScreen.sosLine}\n\n'
              '$guideFooter',
        ),
      );
      // The SOS line shows once, as the red link (not twice).
      expect(find.text(GuideArticleScreen.sosLine), findsOneWidget);
      expect(find.textContaining("Add to Mingming's"), findsNothing);
    });

    testWidgets('BR-43: Add to reminders → suggested records, once', (
      tester,
    ) async {
      final RecordRepositoryFake records = RecordRepositoryFake();
      await openArticle(tester, guide: _guide(), records: records);
      await tester.tap(find.text("Add to Mingming's reminders"));
      await tester.pumpAndSettle();
      final List<PetRecord> added = records.records
          .where((r) => r.petId == _mingming.id)
          .toList();
      expect(
        added.map((r) => r.title),
        unorderedEquals(['4-in-1', 'Anti-rabies']),
      );
      expect(added.every((r) => r.suggested && r.nextDue != null), isTrue);
      expect(
        find.textContaining('Added 2 suggested reminders'),
        findsOneWidget,
      );
      // Let the snackbar go: it covers the button.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      await tester.tap(find.text("Add to Mingming's reminders"));
      await tester.pumpAndSettle();
      expect(find.text("Already in Mingming's reminders."), findsOneWidget);
      expect(
        records.records.where((r) => r.petId == _mingming.id),
        hasLength(2),
      );
    });
  });
}
