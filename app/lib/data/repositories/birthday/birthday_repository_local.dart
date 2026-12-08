import 'package:furkeeper/data/repositories/birthday/birthday_repository.dart';
import 'package:furkeeper/data/services/local_prefs_service.dart';

/// [BirthdayRepository] in the phone's prefs: "petId|year" entries (random
/// ids, never names). Entries older than last year are dropped on write.
class BirthdayRepositoryLocal implements BirthdayRepository {
  BirthdayRepositoryLocal({required this._prefs});

  static const String seenKey = 'birthdays.seen';

  final LocalPrefsService _prefs;

  static String _entry(String petId, int year) => '$petId|$year';

  @override
  Future<bool> seen(String petId, int year) async {
    final List<String> seen = await _prefs.getStringList(seenKey) ?? const [];
    return seen.contains(_entry(petId, year));
  }

  @override
  Future<void> markSeen(String petId, int year) async {
    final List<String> seen = await _prefs.getStringList(seenKey) ?? const [];
    final String entry = _entry(petId, year);
    if (seen.contains(entry)) return;
    await _prefs.setStringList(seenKey, [
      for (final String e in seen)
        if ((int.tryParse(e.split('|').last) ?? 0) >= year - 1) e,
      entry,
    ]);
  }
}
