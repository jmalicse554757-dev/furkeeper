/// The Manila (UTC+8, no daylight saving) date of [now] as "yyyy-mm-dd".
///
/// Daily limits (BR-32, BR-35) count per Manila day, so they reset at
/// local midnight. The Rules build the same key from `request.time`.
String manilaDayKey(DateTime now) {
  final DateTime m = now.toUtc().add(const Duration(hours: 8));
  String two(int n) => n.toString().padLeft(2, '0');
  return '${m.year.toString().padLeft(4, '0')}-${two(m.month)}-${two(m.day)}';
}

/// `counters/{uid}_{yyyy-mm-dd}`: the user's counters for that Manila day.
String dailyCounterId(String uid, DateTime now) =>
    '${uid}_${manilaDayKey(now)}';
