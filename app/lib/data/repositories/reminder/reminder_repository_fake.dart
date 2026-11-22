import 'dart:async';

import 'package:furkeeper/data/repositories/reminder/reminder_repository.dart';

/// In-memory reminders for widget tests. Not wired into the app.
class ReminderRepositoryFake implements ReminderRepository {
  ReminderRepositoryFake({this.isAllowed = false, this.shown = false});

  /// What [allowed] answers; [requestPermission] sets it to [grant].
  bool isAllowed;
  bool grant = true;
  bool shown;

  final StreamController<ReminderTap> _taps = StreamController.broadcast();
  final Map<String, int> calls = {};

  void _call(String name) =>
      calls.update(name, (n) => n + 1, ifAbsent: () => 1);

  /// Simulates a tap on a reminder.
  void tap(ReminderTap tap) => _taps.add(tap);

  @override
  Stream<ReminderTap> get taps => _taps.stream;

  @override
  Future<void> start() async => _call('start');

  @override
  Future<void> onResume() async => _call('onResume');

  @override
  Future<bool> allowed() async => isAllowed;

  @override
  Future<bool> requestPermission() async {
    _call('requestPermission');
    shown = true;
    isAllowed = grant;
    return grant;
  }

  @override
  Future<bool> explainerShown() async => shown;

  @override
  Future<void> markExplainerShown() async {
    _call('markExplainerShown');
    shown = true;
  }

  @override
  Future<TestNotice> sendTestReminder(Duration delay) async {
    _call('sendTestReminder');
    return TestNotice(allowed: isAllowed, waiting: 1);
  }

  @override
  Future<TestNotice> showTestNow() async {
    _call('showTestNow');
    return TestNotice(allowed: isAllowed);
  }

  @override
  void dispose() => _taps.close();
}
