/// D8: which birthday celebrations this phone has already shown, per pet
/// per year, and which monthly cards (months 1-11) per pet per [month].
/// Kept on the phone only; clearing app data resets it.
abstract class BirthdayRepository {
  /// [month] null = the birthday; 1-12 = that month's monthly card.
  Future<bool> seen(String petId, int year, {int? month});

  Future<void> markSeen(String petId, int year, {int? month});
}

/// "petId|year" for a birthday, "petId|year|month" for a monthly card
/// (random ids, never names).
String birthdaySeenEntry(String petId, int year, {int? month}) =>
    month == null ? '$petId|$year' : '$petId|$year|$month';
