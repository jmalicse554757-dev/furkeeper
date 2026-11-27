import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/utils/care_status.dart';
import 'package:furkeeper/data/repositories/pet/pet_firestore_mapping.dart';
import 'package:furkeeper/utils/reminder_plan.dart';

/// Mochi's 4 states in Phase 1 (Brief cut: Mochi only, 4 states).
enum BuddyState { idle, remind, party, sleep }

/// Which Buddy the user picked (`settings.buddy`, BR-27). Phase 1 has
/// Mochi and "None"; the other names show as "Coming soon".
abstract final class BuddyChoice {
  static const String mochi = 'mochi';
  static const String none = 'none';

  static bool isHidden(String? buddy) => buddy == none;
}

/// BR-29: Mochi's state always comes from the app's state; it never decides
/// on its own. Pure, so every rule is unit tested.
abstract final class BuddyMood {
  /// How long Mochi celebrates after a record is marked done.
  static const Duration partyFor = Duration(seconds: 10);

  /// In order:
  /// 1. inside the user's quiet hours (default 10 PM–7 AM, BR-18) → sleep;
  /// 2. anything overdue or due today → remind;
  /// 3. a record marked done in the last [partyFor] → party (never while
  ///    something is overdue or due today, BR-29);
  /// 4. otherwise → idle.
  static BuddyState pick({
    required DateTime now,
    required Iterable<CareItem> items,
    UserSettings? settings,
    DateTime? lastDoneAt,
  }) {
    if (isQuiet(now, settings)) return BuddyState.sleep;
    if (needsCare(items, now)) return BuddyState.remind;
    if (lastDoneAt != null &&
        !now.isBefore(lastDoneAt) &&
        now.difference(lastDoneAt) < partyFor) {
      return BuddyState.party;
    }
    return BuddyState.idle;
  }

  /// Inside the quiet hours of [settings] (bad or missing values fall back
  /// to the defaults, the same as the reminder plan).
  static bool isQuiet(DateTime now, UserSettings? settings) {
    final ReminderTimes t = ReminderTimes.from(settings);
    final int m = now.hour * 60 + now.minute;
    if (t.quietFrom == t.quietTo) return false;
    return t.quietFrom < t.quietTo
        ? m >= t.quietFrom && m < t.quietTo
        : m >= t.quietFrom || m < t.quietTo;
  }

  /// Something overdue or due today. The BR-15 "add anti-rabies" prompt is
  /// an overdue item in the app (Home shows it first), so it counts too.
  static bool needsCare(Iterable<CareItem> items, DateTime now) {
    final DateTime today = dateOnly(now);
    for (final CareItem item in items) {
      if (item.status == CareStatus.overdue) return true;
      final DateTime? due = item.due;
      if (item.status == CareStatus.dueSoon &&
          due != null &&
          !dateOnly(due).isAfter(today)) {
        return true;
      }
    }
    return false;
  }

  /// The words that go with a state (playground, Home tip line).
  static String line(BuddyState state) => switch (state) {
    BuddyState.idle =>
      "Woof! Hi, I'm Mochi, your pet care buddy! I'll remind you, guide you, "
          'and cheer you on.',
    BuddyState.remind => 'Psst! Something is due today. Let\'s check it.',
    BuddyState.party => 'All done! Great job keeping your pet healthy.',
    BuddyState.sleep => 'Zzz… quiet hours. Reminders wait until morning.',
  };
}
