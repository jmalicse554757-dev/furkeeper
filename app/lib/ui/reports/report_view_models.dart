import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/report.dart';
import 'package:furkeeper/data/models/user_feedback.dart';
import 'package:furkeeper/data/repositories/feedback/feedback_repository.dart';
import 'package:furkeeper/data/repositories/report/report_error.dart';
import 'package:furkeeper/data/repositories/report/report_repository.dart';
import 'package:furkeeper/utils/result.dart';
import 'package:furkeeper/utils/text_limits.dart';

class ReportProblemViewModel extends ChangeNotifier {
  ReportProblemViewModel({required this.repository, this.category});

  final ReportRepository repository;
  ReportCategory? category;
  String text = '';
  bool busy = false;
  ReportError? error;
  SentWrite? sent;

  bool get canSend =>
      !busy && sent == null && category != null && text.trim().isNotEmpty;

  void chooseCategory(ReportCategory value) {
    category = value;
    notifyListeners();
  }

  void changeText(String value) {
    text = fitUtf16(value, reportTextLimit);
    error = null;
    notifyListeners();
  }

  Future<void> send() async {
    if (!canSend) return;
    busy = true;
    error = null;
    notifyListeners();
    final Result<SentWrite> result = await repository.send(
      category: category!,
      text: fitUtf16(text.trim(), reportTextLimit),
    );
    switch (result) {
      case Ok<SentWrite>(:final value):
        sent = value;
      case Error<SentWrite>(error: ReportException(:final error)):
        this.error = error;
      case Error<SentWrite>():
        error = ReportError.unknown;
    }
    busy = false;
    notifyListeners();
  }
}

class MyReportsViewModel extends ChangeNotifier {
  MyReportsViewModel(this.repository) {
    _listen();
  }

  final ReportRepository repository;
  late StreamSubscription<ReportsState> _subscription;
  ReportsState state = const ReportsLoading();

  void _listen() {
    _subscription = repository.watchMine().listen((ReportsState next) {
      state = next;
      notifyListeners();
    });
  }

  Future<void> retry() async {
    state = const ReportsLoading();
    notifyListeners();
    await _subscription.cancel();
    _listen();
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}

class SendFeedbackViewModel extends ChangeNotifier {
  SendFeedbackViewModel(this.repository);

  final FeedbackRepository repository;
  int? rating;
  final Set<FeedbackLike> likes = {};
  String text = '';
  bool canEmail = false;
  bool busy = false;
  ReportError? error;
  SentWrite? sent;

  bool get canSend => !busy && sent == null && rating != null;

  void chooseRating(int value) {
    rating = value;
    notifyListeners();
  }

  void toggleLike(FeedbackLike value) {
    if (!likes.add(value)) likes.remove(value);
    notifyListeners();
  }

  void changeText(String value) {
    text = fitUtf16(value, feedbackTextLimit);
    error = null;
    notifyListeners();
  }

  void setCanEmail(bool value) {
    canEmail = value;
    notifyListeners();
  }

  Future<void> send() async {
    if (!canSend) return;
    busy = true;
    error = null;
    notifyListeners();
    final Result<SentWrite> result = await repository.send(
      UserFeedback(
        rating: rating!,
        likes: Set.unmodifiable(likes),
        text: fitUtf16(text.trim(), feedbackTextLimit),
        canEmail: canEmail,
      ),
    );
    switch (result) {
      case Ok<SentWrite>(:final value):
        sent = value;
      case Error<SentWrite>(error: ReportException(:final error)):
        this.error = error;
      case Error<SentWrite>():
        error = ReportError.unknown;
    }
    busy = false;
    notifyListeners();
  }
}
