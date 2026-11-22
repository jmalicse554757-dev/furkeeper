import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/repositories/reminder/reminder_repository.dart';
import 'package:furkeeper/utils/command.dart';
import 'package:furkeeper/utils/result.dart';

/// Allow notifications (screen 15): the explainer before the Android 13+
/// system dialog. Either button counts as "shown" (asked once).
class AllowNotificationsViewModel extends ChangeNotifier {
  AllowNotificationsViewModel({required this._reminders}) {
    turnOn = Command0<bool>(_turnOn);
    later = Command0<void>(_later);
  }

  final ReminderRepository _reminders;

  /// "Turn on reminders": true when the phone now allows them.
  late final Command0<bool> turnOn;

  /// "Maybe later": the app still works; Due soon / Overdue show in the app.
  late final Command0<void> later;

  Future<Result<bool>> _turnOn() async =>
      Result.ok(await _reminders.requestPermission());

  Future<Result<void>> _later() async {
    await _reminders.markExplainerShown();
    return const Result.ok(null);
  }

  static const String deniedMessage =
      'Reminders are off. You can turn them on later in Notifications.';

  @override
  void dispose() {
    turnOn.dispose();
    later.dispose();
    super.dispose();
  }
}
