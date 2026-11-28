import 'dart:convert';

import 'package:furkeeper/data/models/guide.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/guide/draft_guide_files.dart';
import 'package:furkeeper/data/repositories/guide/guide_repository.dart';

/// Plan B: one draft file (tools/guides_seed format: YAML-like front matter
/// + Markdown) → a [Guide] marked [Guide.draft], or null when it can't be
/// read. Same keys as the upload script checks (tools/guides_seed/lib.mjs).
Guide? parseDraftGuide(String id, String text) {
  final List<String> lines = const LineSplitter().convert(
    text.replaceFirst('﻿', ''),
  );
  if (lines.isEmpty || lines.first != '---') return null;
  final int close = lines.indexOf('---', 1);
  if (close < 0) return null;
  final Map<String, Object?> d = {};
  String? listKey;
  for (final String line in lines.sublist(1, close)) {
    final RegExpMatch? item = RegExp(r'^  - (".*")$').firstMatch(line);
    if (item != null && listKey != null) {
      (d[listKey]! as List<String>).add(jsonDecode(item[1]!) as String);
      continue;
    }
    final RegExpMatch? field = RegExp(r'^([A-Za-z][A-Za-z0-9]*):(.*)$')
        .firstMatch(line);
    if (field == null) return null;
    final String key = field[1]!;
    final String raw = field[2]!.trim();
    if (raw.isEmpty) {
      d[key] = <String>[];
      listKey = key;
      continue;
    }
    listKey = null;
    d[key] = switch (raw) {
      'true' => true,
      'false' => false,
      _ when raw.startsWith('"') => jsonDecode(raw),
      _ => int.tryParse(raw) ?? raw,
    };
  }
  final Species? species = switch (d['species']) {
    'dog' => Species.dog,
    'cat' => Species.cat,
    _ => null,
  };
  final Object? from = d['ageFromWeeks'];
  final Object? to = d['ageToWeeks'];
  final Object? topic = d['topic'];
  final Object? title = d['title'];
  if (species == null ||
      from is! int ||
      to is! int ||
      topic is! String ||
      title is! String) {
    return null;
  }
  List<String> strings(Object? v) => v is List<String> ? v : const [];
  final Object? version = d['version'];
  return Guide(
    id: id,
    species: species,
    ageFromWeeks: from,
    ageToWeeks: to,
    topic: topic,
    title: title,
    body: lines.sublist(close + 1).join('\n').trim(),
    steps: strings(d['steps']),
    sourceUrls: strings(d['sourceUrls'])
        .where((u) => u.startsWith('https://'))
        .toList(),
    reviewedBy: '',
    version: version is int ? version : 1,
    draft: true,
  );
}

/// All bundled drafts (debug dev builds only).
List<Guide> draftGuides() => [
  for (final MapEntry<String, String> e in draftGuideFiles.entries)
    ?parseDraftGuide(e.key, e.value),
];

/// Plan B: the real (published) guides plus the bundled drafts, for the
/// debug dev app only. Wired in providers.dart behind `kDebugMode`, so
/// release builds never contain the drafts. A published guide with the
/// same id wins over its draft. Nothing here touches Firestore.
class DraftGuidesRepository implements GuideRepository {
  DraftGuidesRepository({required this._inner, List<Guide>? drafts})
    : _drafts = drafts ?? draftGuides();

  final GuideRepository _inner;
  final List<Guide> _drafts;

  @override
  Stream<GuidesState> watchGuides(Species species) =>
      _inner.watchGuides(species).map((GuidesState s) {
        if (s is! GuidesReady) return s;
        final Set<String> published = {for (final Guide g in s.guides) g.id};
        return GuidesReady(
          [
            ...s.guides,
            for (final Guide d in _drafts)
              if (d.species == species && !published.contains(d.id)) d,
          ]..sort((a, b) => a.title.compareTo(b.title)),
        );
      });

  @override
  Future<Guide?> guide(String guideId) async {
    final Guide? real = await _inner.guide(guideId);
    if (real != null) return real;
    for (final Guide d in _drafts) {
      if (d.id == guideId) return d;
    }
    return null;
  }
}
