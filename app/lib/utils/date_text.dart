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
