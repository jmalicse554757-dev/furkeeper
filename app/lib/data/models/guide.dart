import 'package:freezed_annotation/freezed_annotation.dart';

import 'package:furkeeper/data/models/species.dart';

part 'guide.freezed.dart';

/// A published Pet care guide article, `guides/{guideId}` (M12, BR-41–44).
/// Only articles a licensed vet reviewed are published (the Rules hide the
/// rest), so [reviewedBy] and [reviewedAt] are there for every published one.
///
/// Plan B: in debug dev builds only, unreviewed [draft] articles from
/// tools/guides_seed also show, with a "Draft: not vet-reviewed yet" banner.
/// They never come from or go to Firestore.
@freezed
abstract class Guide with _$Guide {
  const factory Guide({
    required String id,
    required Species species,
    required int ageFromWeeks,
    required int ageToWeeks,

    /// "vaccines", "deworming", "never-feed", "food", "first-week", "danger".
    required String topic,
    required String title,

    /// Markdown, ends with "General guide only…". Never doses (BR-42).
    required String body,
    @Default(<String>[]) List<String> steps,
    @Default(<String>[]) List<String> sourceUrls,
    required String reviewedBy,

    /// Null only for a [draft].
    DateTime? reviewedAt,
    @Default(1) int version,

    /// Plan B: an unreviewed draft (debug dev builds only).
    @Default(false) bool draft,
  }) = _Guide;

  const Guide._();

  /// BR-44: articles about danger signs or foods to never feed show the
  /// SOS link to the nearest 24/7 vet.
  bool get showsSos {
    if (topic == 'never-feed' || topic == 'danger') return true;
    return RegExp(
      r'poison|toxic|danger|emergency|seizure|bleeding|collapse',
      caseSensitive: false,
    ).hasMatch(body);
  }

  /// "4 min read" (about 200 words a minute, at least 1).
  int get minutesToRead {
    final int words = RegExp(r'\S+').allMatches(body).length;
    return (words / 200).ceil().clamp(1, 60);
  }

  /// "Add to reminders" works for the topics the care schedule knows.
  bool get canAddToReminders => topic == 'vaccines' || topic == 'deworming';
}
