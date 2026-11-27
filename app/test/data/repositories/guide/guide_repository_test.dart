import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/guide.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/guide/guide_repository.dart';
import 'package:furkeeper/data/services/guide_firestore_service.dart';
import 'package:furkeeper/data/services/service_exception.dart';

Map<String, Object?> _doc({Map<String, Object?> extra = const {}}) => {
  'species': 'dog',
  'ageFromWeeks': 0,
  'ageToWeeks': 1040,
  'topic': 'vaccines',
  'title': "Your dog's vaccines",
  'body': '## Start\n\nGeneral guide only. Your vet decides the exact schedule for your pet.',
  'steps': ['Ask your vet', 7],
  'sourceUrls': ['https://wsava.org/', 'http://insecure.example'],
  'reviewedBy': 'Dr. A. Santos, DVM',
  'reviewedAt': DateTime(2026, 11, 20),
  'version': 2,
  'published': true,
  ...extra,
};

class _Service implements GuideFirestoreService {
  final StreamController<List<GuideDoc>> c = StreamController();
  GuideDoc? one;

  @override
  Stream<List<GuideDoc>> watchPublished(String species) => c.stream;

  @override
  Future<GuideDoc?> get(String guideId) async => one;
}

void main() {
  test('BR-41: a published, reviewed doc → Guide (https sources only)', () {
    final Guide g = guideFromMap('dog-vaccines', _doc())!;
    expect(g.species, Species.dog);
    expect(g.steps, ['Ask your vet']);
    expect(g.sourceUrls, ['https://wsava.org/']);
    expect(g.reviewedBy, 'Dr. A. Santos, DVM');
    expect(g.version, 2);
    expect(g.canAddToReminders, isTrue);
  });

  test('a draft, no reviewer or no review date, or bad data → null', () {
    expect(guideFromMap('x', _doc(extra: {'published': false})), isNull);
    expect(guideFromMap('x', _doc(extra: {'reviewedBy': ' '})), isNull);
    expect(guideFromMap('x', _doc(extra: {'reviewedAt': ''})), isNull);
    expect(guideFromMap('x', _doc(extra: {'species': 'rabbit'})), isNull);
    expect(guideFromMap('x', _doc(extra: {'title': ''})), isNull);
  });

  test('BR-44: never-feed or danger words show SOS; read time', () {
    expect(guideFromMap('x', _doc())!.showsSos, isFalse);
    expect(
      guideFromMap('x', _doc(extra: {'topic': 'never-feed'}))!.showsSos,
      isTrue,
    );
    expect(
      guideFromMap(
        'x',
        _doc(extra: {'body': 'Lilies are toxic to cats.'}),
      )!.showsSos,
      isTrue,
    );
    expect(guideFromMap('x', _doc())!.minutesToRead, 1);
  });

  test(
    'watchGuides: loading, then sorted guides; an error → GuidesError',
    () async {
      final _Service s = _Service();
      final GuideRepositoryFirestore repo = GuideRepositoryFirestore(
        service: s,
      );
      final List<GuidesState> seen = [];
      final StreamSubscription<GuidesState> sub = repo
          .watchGuides(Species.dog)
          .listen(seen.add);
      await Future<void>.delayed(Duration.zero);
      s.c.add([
        GuideDoc(
          id: 'b',
          data: _doc(extra: {'title': 'Zz'}),
        ),
        GuideDoc(
          id: 'a',
          data: _doc(extra: {'title': 'Aa'}),
        ),
        GuideDoc(
          id: 'draft',
          data: _doc(extra: {'published': false}),
        ),
      ]);
      await Future<void>.delayed(Duration.zero);
      s.c.addError(
        const ServiceException(ServiceSource.firestore, 'unavailable'),
      );
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      expect(seen[0], isA<GuidesLoading>());
      expect((seen[1] as GuidesReady).guides.map((g) => g.id), ['a', 'b']);
      expect(seen[2], isA<GuidesError>());
    },
  );

  test('other species: an empty list at once ("coming soon")', () async {
    final GuideRepositoryFirestore repo = GuideRepositoryFirestore(
      service: _Service(),
    );
    final GuidesState s = await repo.watchGuides(Species.rabbit).first;
    expect((s as GuidesReady).guides, isEmpty);
  });
}
