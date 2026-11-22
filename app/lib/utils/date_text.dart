const List<String> _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// A date as the prototype shows it: "Aug 12, 2024" (English only in
/// Phase 1, so no intl package).
String shortDate(DateTime date) =>
    '${_months[date.month - 1]} ${date.day}, ${date.year}';

/// Add record's date given: "Today, Oct 26" for today, else "Oct 26, 2026".
String givenDateText(DateTime date, DateTime today) {
  if (date.year == today.year &&
      date.month == today.month &&
      date.day == today.day) {
    return 'Today, ${_months[date.month - 1]} ${date.day}';
  }
  return shortDate(date);
}

const List<String> _weekdays = [
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

/// "Fri".
String weekdayName(DateTime date) => _weekdays[date.weekday - 1];

/// "Oct 30".
String monthDay(DateTime date) => '${_months[date.month - 1]} ${date.day}';

/// "Oct 2027".
String monthYear(DateTime date) => '${_months[date.month - 1]} ${date.year}';

/// "8:00 AM".
String clockTime(DateTime time) {
  final int h = time.hour % 12 == 0 ? 12 : time.hour % 12;
  final String m = time.minute.toString().padLeft(2, '0');
  return '$h:$m ${time.hour < 12 ? 'AM' : 'PM'}';
}

/// Notifications list time: "8:00 AM" today, "Mon" within the last week,
/// else "Oct 24".
String feedTime(DateTime at, DateTime now) {
  final DateTime day = DateTime(at.year, at.month, at.day);
  final DateTime today = DateTime(now.year, now.month, now.day);
  final int days = today.difference(day).inDays;
  if (days <= 0) return clockTime(at);
  if (days < 7) return weekdayName(at);
  return monthDay(at);
}
