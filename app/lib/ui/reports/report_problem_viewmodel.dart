import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/report.dart';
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
