import 'dart:async';

/// What a reminder tap opens: Record details of [petId]/[recordId].
class ReminderTap {
  const ReminderTap({required this.petId, required this.recordId});

  final String petId;
  final String recordId;

  /// "record|petId|recordId" (ids only).
  String get payload => 'record|$petId|$recordId';

  static ReminderTap? parse(String payload) {
    final List<String> parts = payload.split('|');
    if (parts.length != 3 || parts[0] != 'record') return null;
    if (parts[1].isEmpty || parts[2].isEmpty) return null;
    return ReminderTap(petId: parts[1], recordId: parts[2]);
  }
}

/// Keeps the reminders on this phone equal to the plan (BR-17–20): every
/// change to the user, living pets, records or `users.settings` schedules
/// again at once (BR-19); memorial pets get none (BR-10); sign-out cancels
/// all. Also owns the notification permission (screen 15).
abstract class ReminderRepository {
  /// Starts following the signed-in user. Call once at app start.
  Future<void> start();

  /// Reminder taps (and the one that opened the app).
  Stream<ReminderTap> get taps;

  /// The app came back to the front: re-check the time zone (and the plan).
  Future<void> onResume();

  /// The phone lets the app show reminders.
  Future<bool> allowed();

  /// Android 13+ system dialog; marks the explainer as shown.
  Future<bool> requestPermission();

  /// The Allow notifications explainer (15) was shown (any answer).
  Future<bool> explainerShown();
  Future<void> markExplainerShown();

  /// Debug builds: one test reminder after [delay] (smoke check).
  Future<void> sendTestReminder(Duration delay);

  void dispose();
}
