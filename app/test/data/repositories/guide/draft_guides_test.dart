import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/guide.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/guide/draft_guide_files.dart';
import 'package:furkeeper/data/repositories/guide/draft_guides.dart';
import 'package:furkeeper/data/repositories/guide/guide_repository.dart';
import 'package:furkeeper/data/repositories/guide/guide_repository_fake.dart';
import 'package:furkeeper/utils/care_guide.dart';

void main() {
  test('Plan B: the bundled drafts are exactly tools/guides_seed/*.md '
      '(run "npm run guides-dart" in tools/ after a change)', () {
    final Directory dir = Directory('../tools/guides_seed');
    final Map<String, String> files = {
      for (final FileSystemEntity f in dir.listSync())
        if (f is File &&
            f.path.endsWith('.md') &&
            !f.path.endsWith('README.md'))
          f.uri.pathSegments.last.replaceAll('.md', ''): f.readAsStringSync(),
    };
    expect(draftGuideFiles.keys.toSet(), files.keys.toSet());
    for (final MapEntry<String, String> e in files.entries) {
      expect(draftGuideFiles[e.key], e.value, reason: e.key);
    }
  });

  test('every draft parses as an unreviewed draft, never with a dose', () {
    final List<Guide> drafts = draftGuides();
    expect(drafts, hasLength(draftGuideFiles.length));
    final RegExp dose = RegExp(
      r'\b\d+(\.\d+)?\s*(mg|mcg|ml|cc|g|tablets?|tabs?|drops?|units?)\b|per\s*kg',
      caseSensitive: false,
    );
    for (final Guide g in drafts) {
      expect(g.draft, isTrue, reason: g.id);
      expect(g.reviewedAt, isNull, reason: g.id);
      expect(g.title, isNotEmpty, reason: g.id);
      expect(g.body.trim().split('\n').last, guideFooter, reason: g.id);
      expect(dose.hasMatch(g.body), isFalse, reason: g.id);
      expect(g.sourceUrls, isNotEmpty, reason: g.id);
    }
    expect(
      drafts.map((g) => (g.id, g.species)),
      containsAll([
        ('dog-vaccines', Species.dog),
        ('cat-vaccines', Species.cat),
        ('dog-deworming', Species.dog),
        ('cat-foods-never-feed', Species.cat),
      ]),
    );
  });

  test('bad front matter → null', () {
    expect(parseDraftGuide('x', 'no front matter'), isNull);
    expect(parseDraftGuide('x', '---\nspecies: rabbit\n---\nbody'), isNull);
  });

  group('DraftGuidesRepository', () {
    final Guide published = Guide(
      id: 'dog-vaccines',
      species: Species.dog,
      ageFromWeeks: 0,
      ageToWeeks: 1040,
      topic: 'vaccines',
      title: "Your dog's vaccines",
      body: 'Reviewed text.\n\n$guideFooter',
      reviewedBy: 'Dr. A. Santos, DVM',
      reviewedAt: DateTime(2026, 11, 20),
    );

    test('drafts join the published ones; a published id wins', () async {
      final DraftGuidesRepository repo = DraftGuidesRepository(
        inner: GuideRepositoryFake(guides: [published]),
      );
      final GuidesReady dogs =
          await repo.watchGuides(Species.dog).first as GuidesReady;
      expect(
        dogs.guides.map((g) => (g.id, g.draft)),
        [('dog-deworming', true), ('dog-vaccines', false)]
          ..sort((a, b) => a.$1.compareTo(b.$1)),
      );
      expect((await repo.guide('dog-vaccines'))!.draft, isFalse);
      expect((await repo.guide('cat-vaccines'))!.draft, isTrue);
      expect(await repo.guide('nope'), isNull);
    });

    test('other species: still nothing', () async {
      final DraftGuidesRepository repo = DraftGuidesRepository(
        inner: GuideRepositoryFake(),
      );
      final GuidesReady r =
          await repo.watchGuides(Species.rabbit).first as GuidesReady;
      expect(r.guides, isEmpty);
    });
  });
}
