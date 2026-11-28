import 'package:freezed_annotation/freezed_annotation.dart';

part 'user_feedback.freezed.dart';

/// Feedback text: 0..500 UTF-16 units (Rules).
const int feedbackTextLimit = 500;

/// BR-32: at most 5 feedback entries per user per (Manila) day.
const int dailyFeedbackLimit = 5;

/// "What do you like?" chips (prototype 27). The Rules allow exactly these
/// wire values, each at most once.
enum FeedbackLike {
  reminders('reminders', 'Reminders'),
  vetMap('vet_map', 'Vet map'),
  buddies('buddies', 'Buddies'),
  sharePdf('share_pdf', 'Share PDF'),
  cleanDesign('clean_design', 'Clean design');

  const FeedbackLike(this.wire, this.label);

  final String wire;
  final String label;
}

/// `feedback/{id}` (M9, Send feedback 27). Named UserFeedback because
/// Flutter already has a `Feedback` class. Write-only: the app never reads
/// feedback back.
@freezed
abstract class UserFeedback with _$UserFeedback {
  const factory UserFeedback({
    /// 1–5 (the face rating).
    required int rating,
    @Default(<FeedbackLike>{}) Set<FeedbackLike> likes,

    /// Optional; "" when empty.
    @Default('') String text,

    /// May the team email the user about it.
    @Default(false) bool canEmail,
  }) = _UserFeedback;
}
