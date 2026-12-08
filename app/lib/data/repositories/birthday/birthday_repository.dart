/// D8: which birthday celebrations this phone has already shown, per pet
/// per year. Kept on the phone only; clearing app data resets it.
abstract class BirthdayRepository {
  Future<bool> seen(String petId, int year);

  Future<void> markSeen(String petId, int year);
}
