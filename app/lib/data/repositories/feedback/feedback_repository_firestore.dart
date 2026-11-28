import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/user_feedback.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/data/repositories/feedback/feedback_repository.dart';
import 'package:furkeeper/data/repositories/offline_write.dart';
import 'package:furkeeper/data/repositories/report/report_error.dart';
import 'package:furkeeper/data/repositories/report/report_firestore_mapping.dart';
import 'package:furkeeper/data/repositories/report/report_repository.dart';
import 'package:furkeeper/data/repositories/report/report_repository_firestore.dart';
import 'package:furkeeper/data/repositories/sync/pending_writes.dart';
import 'package:furkeeper/data/services/report_firestore_service.dart';
import 'package:furkeeper/utils/manila_day.dart';
import 'package:furkeeper/utils/result.dart';
import 'package:furkeeper/utils/text_limits.dart';

class FeedbackRepositoryFirestore implements FeedbackRepository {
  FeedbackRepositoryFirestore({
    required this._service,
    required this._auth,
    this.pendingAfter = const Duration(seconds: 3),
    this._pending,
    DateTime Function()? now,
    void Function(String message)? log,
  }) : _now = now ?? DateTime.now,
       _log = log ?? _debugLog;

  static void _debugLog(String message) => debugPrint(message);

  final ReportFirestoreService _service;
  final AuthRepository _auth;
  final PendingWrites? _pending;
  final DateTime Function() _now;

  /// See [offlineFirstWrite].
  final Duration pendingAfter;

  /// Logs action names and error codes only: never feedback text (15.7).
  final void Function(String message) _log;

  @override
  Future<Result<SentWrite>> send(UserFeedback feedback) async {
    final String? uid = _auth.currentUser?.uid;
    if (uid == null) {
      return const Result.error(ReportException(ReportError.notSignedIn));
    }
    if (feedback.rating < 1 || feedback.rating > 5) {
      return const Result.error(ReportException(ReportError.badRating));
    }
    final String counterId = dailyCounterId(uid, _now());
    if (await countToday(_service, counterId, CounterFields.feedback) >=
        dailyFeedbackLimit) {
      return const Result.error(ReportException(ReportError.feedbackLimit));
    }
    final String text = fitUtf16(
      feedback.text.trim(),
      feedbackTextLimit,
    ).trim();
    final String feedbackId = _service.newFeedbackId();
    final Result<SentWrite> result = await offlineFirstWrite(
      label: 'Feedback send',
      pendingWrites: _pending,
      display: 'Feedback',
      commit: _service.addFeedback(
        feedbackId: feedbackId,
        counterId: counterId,
        feedback: newFeedbackToMap(uid: uid, feedback: feedback, text: text),
      ),
      pendingLocally: () => _service.feedbackPendingLocally(feedbackId),
      value: (bool pending) => SentWrite(id: feedbackId, pendingSync: pending),
      pendingAfter: pendingAfter,
      log: _log,
    );
    return switch (result) {
      Ok() => result,
      Error(:final error) => Result.error(reportExceptionFromPet(error)),
    };
  }
}
