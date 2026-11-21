/// A pet's age from its [birthday] (a date), as shown on Pet details and
/// My pets: "2 yrs 2 mos", "1 yr", "5 mos", "3 wks", "Under 1 wk".
///
/// Null when the birthday is unknown or after [now] (age hidden).
String? ageText(DateTime? birthday, DateTime now) {
  if (birthday == null) return null;
  final DateTime born = DateTime.utc(
    birthday.year,
    birthday.month,
    birthday.day,
  );
  final DateTime today = DateTime.utc(now.year, now.month, now.day);
  if (born.isAfter(today)) return null;

  // Whole calendar months, counting a month only once its day is reached.
  int months = (today.year - born.year) * 12 + today.month - born.month;
  if (today.day < born.day) months -= 1;

  if (months >= 12) {
    final int years = months ~/ 12;
    final int rest = months % 12;
    final String yearText = _plural(years, 'yr');
    return rest == 0 ? yearText : '$yearText ${_plural(rest, 'mo')}';
  }
  if (months >= 1) return _plural(months, 'mo');

  // UTC dates: no daylight-saving gaps in the day count.
  final int weeks = today.difference(born).inDays ~/ 7;
  return weeks >= 1 ? _plural(weeks, 'wk') : 'Under 1 wk';
}

String _plural(int n, String unit) => n == 1 ? '1 $unit' : '$n ${unit}s';
