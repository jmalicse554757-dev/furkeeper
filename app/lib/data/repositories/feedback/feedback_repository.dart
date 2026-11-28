import 'package:furkeeper/data/models/user_feedback.dart';
import 'package:furkeeper/data/repositories/report/report_repository.dart';
import 'package:furkeeper/utils/result.dart';

/// Send feedback (screen 27). M9. Write-only: feedback is never read back.
abstract class FeedbackRepository {
  /// [UserFeedback.text] is trimmed and cut to [feedbackTextLimit] UTF-16
  /// units (whole characters); it may be empty.
  /// Errors (ReportException): notSignedIn, badRating, feedbackLimit
  /// (BR-32: 5 a day), notAllowed, offline, timeout, unknown.
  Future<Result<SentWrite>> send(UserFeedback feedback);
}
