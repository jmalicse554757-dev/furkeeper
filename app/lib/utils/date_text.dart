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
