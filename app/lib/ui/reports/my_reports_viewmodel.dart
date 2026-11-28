import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/repositories/report/report_repository.dart';

class MyReportsViewModel extends ChangeNotifier {
  MyReportsViewModel(this.repository) {
    _listen();
  }

  final ReportRepository repository;
  late StreamSubscription<ReportsState> _subscription;
  ReportsState state = const ReportsLoading();
  bool _disposed = false;

  void _listen() {
    if (_disposed) return;
    _subscription = repository.watchMine().listen((ReportsState next) {
      if (_disposed) return;
      state = next;
      notifyListeners();
    });
  }

  Future<void> retry() async {
    if (_disposed) return;
    state = const ReportsLoading();
    notifyListeners();
    final StreamSubscription<ReportsState> current = _subscription;
    await current.cancel();
    if (_disposed) return;
    _listen();
  }

  @override
  void dispose() {
    _disposed = true;
    _subscription.cancel();
    super.dispose();
  }
}
