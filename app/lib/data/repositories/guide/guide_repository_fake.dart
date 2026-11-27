import 'package:furkeeper/data/models/guide.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/guide/guide_repository.dart';

/// In-memory guides for tests and the dev gallery (published ones only).
class GuideRepositoryFake implements GuideRepository {
  GuideRepositoryFake({List<Guide> guides = const []}) : guides = [...guides];

  final List<Guide> guides;

  /// When true, [watchGuides] reports an error.
  bool fail = false;

  @override
  Stream<GuidesState> watchGuides(Species species) async* {
    if (fail) {
      yield const GuidesError();
      return;
    }
    yield GuidesReady(
      guides.where((g) => g.species == species).toList()
        ..sort((a, b) => a.title.compareTo(b.title)),
    );
  }

  @override
  Future<Guide?> guide(String guideId) async {
    for (final Guide g in guides) {
      if (g.id == guideId) return g;
    }
    return null;
  }
}
