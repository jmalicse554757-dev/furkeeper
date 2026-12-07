import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/utils/care_status.dart';
import 'package:furkeeper/data/repositories/pet/pet_firestore_mapping.dart';
import 'package:furkeeper/utils/reminder_plan.dart';

/// A Buddy's 4 states (Brief cut: 4 states; P1a: every Buddy).
enum BuddyState { idle, remind, party, sleep }

/// Which Buddy the user picked (`settings.buddy`, BR-27): one of
/// [buddies] or "None". The ids match the Rules list.
abstract final class BuddyChoice {
  static const String mochi = 'mochi';
  static const String kiki = 'kiki';
  static const String bun = 'bun';
  static const String pip = 'pip';
  static const String shelly = 'shelly';
  static const String none = 'none';

  /// Choose your Buddy (20) order.
  static const List<String> buddies = [mochi, kiki, bun, pip, shelly];

  static bool isHidden(String? buddy) => buddy == none;

  /// A value `settings.buddy` may hold.
  static bool isValid(String? buddy) =>
      buddy == none || buddies.contains(buddy);

  /// The Buddy whose art and words show: missing, unknown or "None"
  /// (brand screens) = Mochi.
  static String artOf(String? buddy) =>
      buddies.contains(buddy) ? buddy! : mochi;

  static BuddyProfile profileOf(String? buddy) => switch (artOf(buddy)) {
    kiki => BuddyProfile.kiki,
    bun => BuddyProfile.bun,
    pip => BuddyProfile.pip,
    shelly => BuddyProfile.shelly,
    _ => BuddyProfile.mochi,
  };

  static String nameOf(String? buddy) => profileOf(buddy).name;

  /// Words that name the user's Buddy: [named] with the Buddy's name, or
  /// [none] (neutral words) when the user chose "None". Missing = Mochi.
  static String words(
    String? buddy,
    String Function(String name) named, {
    required String none,
  }) => isHidden(buddy) ? none : named(nameOf(buddy));
}

/// A Buddy's personality: words only (P1a; prototype screens 20 and 21).
/// The state itself always comes from [BuddyMood.pick] (BR-29).
class BuddyProfile {
  const BuddyProfile._({
    required this.id,
    required this.name,
    required this.cardLine,
    required this.sound,
    required this.party,
    required this.bed,
  });

  final String id;
  final String name;

  /// Choose your Buddy card line.
  final String cardLine;
  final String sound;

  /// Celebrate words (prototype).
  final String party;

  /// Sleep words, before "Reminders wait until …" (prototype).
  final String bed;

  static const BuddyProfile mochi = BuddyProfile._(
    id: BuddyChoice.mochi,
    name: 'Mochi',
    cardLine: 'Loyal and always on time',
    sound: 'Woof!',
    party: 'Woof! Everything is done. Mochi is chasing his tail!',
    bed: 'Yawn… Mochi walks to his dog house.',
  );
  static const BuddyProfile kiki = BuddyProfile._(
    id: BuddyChoice.kiki,
    name: 'Kiki',
    cardLine: 'Calm, quiet reminders',
    sound: 'Meow~',
    party: 'All done! Kiki is boxing the feather toy.',
    bed: 'Yawn… Kiki circles her cushion and curls up.',
  );
  static const BuddyProfile bun = BuddyProfile._(
    id: BuddyChoice.bun,
    name: 'Bun',
    cardLine: 'Quick and cheerful',
    sound: 'Hop hop!',
    party: 'All done! Bun does happy binky jumps.',
    bed: 'Yawn… Bun hops into her burrow.',
  );
  static const BuddyProfile pip = BuddyProfile._(
    id: BuddyChoice.pip,
    name: 'Pip',
    cardLine: "Chirps when something's due",
    sound: 'Tweet tweet!',
    party: 'Tweet! All done. Pip is flying loops!',
    bed: 'Yawn… Pip flutters up to the nest.',
  );
  static const BuddyProfile shelly = BuddyProfile._(
    id: BuddyChoice.shelly,
    name: 'Shelly',
    cardLine: 'Slow and steady care',
    sound: 'Psst…',
    party: 'All done! Shelly breakdances on her shell!',
    bed: 'Yawn… Shelly crawls home and hides in her shell.',
  );

  static const List<BuddyProfile> all = [mochi, kiki, bun, pip, shelly];
}

/// BR-29: a Buddy's state always comes from the app's state; it never
/// decides on its own. One rule set for every Buddy (no per-Buddy logic). Pure, so every rule is unit tested.
abstract final class BuddyMood {
  /// How long the Buddy celebrates after a record is marked done.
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

  /// The words that go with a state for [buddy] (playground, Home tip
  /// line). Sleep names the end of the user's quiet hours.
  static String line(
    BuddyState state, {
    String? buddy,
    UserSettings? settings,
  }) {
    final BuddyProfile b = BuddyChoice.profileOf(buddy);
    return switch (state) {
      BuddyState.idle =>
        "${b.sound} Hi, I'm ${b.name}, your pet care buddy! I'll remind you, "
            'guide you, and cheer you on.',
      BuddyState.remind => "Psst! Something is due today. Let's check it.",
      BuddyState.party => b.party,
      BuddyState.sleep =>
        '${b.bed} Reminders wait until '
            '${_clock(ReminderTimes.from(settings).quietTo)}.',
    };
  }

  /// 420 → "7:00 AM".
  static String _clock(int minutes) {
    final int h = minutes ~/ 60;
    final int m = minutes % 60;
    final int h12 = h % 12 == 0 ? 12 : h % 12;
    return '$h12:${m.toString().padLeft(2, '0')} ${h < 12 ? 'AM' : 'PM'}';
  }
}
