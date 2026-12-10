import 'package:furkeeper/data/repositories/birthday/birthday_repository.dart';
import 'package:furkeeper/data/services/local_prefs_service.dart';

/// [BirthdayRepository] in the phone's prefs: "petId|year" and
/// "petId|year|month" entries (random ids, never names). Entries older than
/// last year are dropped on write.
class BirthdayRepositoryLocal implements BirthdayRepository {
  BirthdayRepositoryLocal({required this._prefs});

  static const String seenKey = 'birthdays.seen';

  final LocalPrefsService _prefs;

  @override
  Future<bool> seen(String petId, int year, {int? month}) async {
    final List<String> seen = await _prefs.getStringList(seenKey) ?? const [];
    return seen.contains(birthdaySeenEntry(petId, year, month: month));
  }

  @override
  Future<void> markSeen(String petId, int year, {int? month}) async {
    final List<String> seen = await _prefs.getStringList(seenKey) ?? const [];
    final String entry = birthdaySeenEntry(petId, year, month: month);
    if (seen.contains(entry)) return;
    await _prefs.setStringList(seenKey, [
      for (final String e in seen)
        if (_yearOf(e) >= year - 1) e,
      entry,
    ]);
  }

  /// The year part (the 2nd), or 0 for a broken entry (dropped).
  static int _yearOf(String entry) {
    final List<String> parts = entry.split('|');
    return parts.length < 2 ? 0 : int.tryParse(parts[1]) ?? 0;
  }
}
