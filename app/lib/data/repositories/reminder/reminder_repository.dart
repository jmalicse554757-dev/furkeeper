import 'dart:async';

/// What a reminder tap opens: Record details of [petId]/[recordId], or
/// (D8) the birthday celebration of [petId].
class ReminderTap {
  const ReminderTap({required this.petId, required this.recordId})
    : birthday = false;

  /// D8: a birthday reminder (no record).
  const ReminderTap.birthday(this.petId) : recordId = '', birthday = true;

  final String petId;
  final String recordId;
  final bool birthday;

  /// "record|petId|recordId" or "birthday|petId" (ids only).
  String get payload =>
      birthday ? 'birthday|$petId' : 'record|$petId|$recordId';

  static ReminderTap? parse(String payload) {
    final List<String> parts = payload.split('|');
    if (parts.length == 2 && parts[0] == 'birthday' && parts[1].isNotEmpty) {
      return ReminderTap.birthday(parts[1]);
    }
    if (parts.length != 3 || parts[0] != 'record') return null;
    if (parts[1].isEmpty || parts[2].isEmpty) return null;
    return ReminderTap(petId: parts[1], recordId: parts[2]);
  }
}

/// What a debug test did: allowed = the phone may show notifications;
/// waiting = reminders now scheduled on the phone (planned + test).
class TestNotice {
  const TestNotice({required this.allowed, this.waiting = 0});

  final bool allowed;
  final int waiting;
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

  /// Debug builds: one test reminder after [delay] (smoke check). Asks for
  /// permission first when needed; never touches the planned reminders.
  Future<TestNotice> sendTestReminder(Duration delay);

  /// Debug builds: a test notification right now (tells "can't show" apart
  /// from "scheduled late").
  Future<TestNotice> showTestNow();

  void dispose();
}
