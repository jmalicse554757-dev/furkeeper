import 'package:furkeeper/data/models/report.dart';
import 'package:furkeeper/data/models/user_feedback.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/services/service_exception.dart';

/// Why sending a report or feedback failed. Each one has the text to show.
enum ReportError {
  notSignedIn,

  /// Report text is empty after trimming.
  emptyText,

  /// Rating is not 1–5.
  badRating,

  /// BR-32: 5 reports today.
  reportLimit,

  /// BR-32: 5 feedback entries today.
  feedbackLimit,

  /// The Rules said no (permission-denied).
  notAllowed,
  offline,

  /// Not confirmed in time and not saved on the phone either.
  timeout,
  unknown;

  String get message => switch (this) {
    notSignedIn => 'Please log in again.',
    emptyText => 'Please tell us what happened.',
    badRating => 'Please pick a rating.',
    reportLimit =>
      'You can send up to $dailyReportLimit reports a day. '
          'Please try again tomorrow.',
    feedbackLimit =>
      'You can send feedback up to $dailyFeedbackLimit times a day. '
          'Please try again tomorrow.',
    notAllowed => "Couldn't send this. Please try again later.",
    offline => "You're offline. Check your connection and try again.",
    timeout => 'This is taking too long. Check your connection and try again.',
    unknown => 'Something went wrong. Please try again.',
  };
}

/// What the report and feedback repositories put inside `Result.error`.
class ReportException implements Exception {
  const ReportException(this.error);

  final ReportError error;

  @override
  String toString() => 'ReportException(${error.name})';
}

/// Maps a Firestore failure to a [ReportException].
ReportException reportExceptionFor(ServiceException error) =>
    ReportException(switch (error.code) {
      'permission-denied' => ReportError.notAllowed,
      'unavailable' => ReportError.offline,
      _ => ReportError.unknown,
    });

/// Maps the shared offline-write errors (PetException) to report ones.
ReportException reportExceptionFromPet(Exception error) =>
    ReportException(switch (error) {
      PetException(error: PetError.notAllowed) => ReportError.notAllowed,
      PetException(error: PetError.offline) => ReportError.offline,
      PetException(error: PetError.timeout) => ReportError.timeout,
      _ => ReportError.unknown,
    });
