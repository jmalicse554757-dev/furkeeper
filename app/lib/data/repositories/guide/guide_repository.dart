import 'package:furkeeper/data/models/guide.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/services/guide_firestore_service.dart';

/// A guide doc → [Guide], or null when it isn't a complete published,
/// reviewed article (the Rules make that impossible, but bad data must not
/// crash the guide).
Guide? guideFromMap(String id, Map<String, Object?> d) {
  final Species? species = switch (d['species']) {
    'dog' => Species.dog,
    'cat' => Species.cat,
    _ => null,
  };
  final Object? from = d['ageFromWeeks'];
  final Object? to = d['ageToWeeks'];
  final Object? topic = d['topic'];
  final Object? title = d['title'];
  final Object? body = d['body'];
  final Object? by = d['reviewedBy'];
  final Object? at = d['reviewedAt'];
  if (species == null ||
      from is! int ||
      to is! int ||
      topic is! String ||
      title is! String ||
      title.trim().isEmpty ||
      body is! String ||
      by is! String ||
      by.trim().isEmpty ||
      at is! DateTime ||
      d['published'] != true) {
    return null;
  }
  List<String> strings(Object? v) => [
    if (v is List)
      for (final Object? x in v)
        if (x is String) x,
  ];
  final Object? version = d['version'];
  return Guide(
    id: id,
    species: species,
    ageFromWeeks: from,
    ageToWeeks: to,
    topic: topic,
    title: title,
    body: body,
    steps: strings(d['steps']),
    sourceUrls: strings(d['sourceUrls'])
        .where((u) => u.startsWith('https://'))
        .toList(),
    reviewedBy: by,
    reviewedAt: at,
    version: version is int ? version : 1,
  );
}

/// What the guide list knows right now.
sealed class GuidesState {
  const GuidesState();
}

final class GuidesLoading extends GuidesState {
  const GuidesLoading();
}

/// Published guides for one species (empty until a vet reviews them).
final class GuidesReady extends GuidesState {
  const GuidesReady(this.guides);

  final List<Guide> guides;
}

final class GuidesError extends GuidesState {
  const GuidesError();
}

/// Pet care guide articles (M12). Read-only; only published, vet-reviewed
/// guides ever reach the app (BR-41). Dogs and cats only in Phase 1.
abstract class GuideRepository {
  /// Published guides for [species], sorted by title. Other species → an
  /// empty list ("coming soon").
  Stream<GuidesState> watchGuides(Species species);

  Future<Guide?> guide(String guideId);
}

class GuideRepositoryFirestore implements GuideRepository {
  GuideRepositoryFirestore({required this._service});

  final GuideFirestoreService _service;

  static String? wire(Species s) => switch (s) {
    Species.dog => 'dog',
    Species.cat => 'cat',
    _ => null,
  };

  @override
  Stream<GuidesState> watchGuides(Species species) async* {
    final String? w = wire(species);
    if (w == null) {
      yield const GuidesReady([]);
      return;
    }
    yield const GuidesLoading();
    try {
      await for (final List<GuideDoc> docs in _service.watchPublished(w)) {
        final List<Guide> guides = [
          for (final GuideDoc d in docs) ?guideFromMap(d.id, d.data),
        ]..sort((a, b) => a.title.compareTo(b.title));
        yield GuidesReady(guides);
      }
    } on Object {
      yield const GuidesError();
    }
  }

  @override
  Future<Guide?> guide(String guideId) async {
    try {
      final GuideDoc? d = await _service.get(guideId);
      return d == null ? null : guideFromMap(d.id, d.data);
    } on Object {
      return null;
    }
  }
}
