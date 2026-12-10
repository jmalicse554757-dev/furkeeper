import 'package:furkeeper/data/repositories/birthday/birthday_repository.dart';

/// In-memory [BirthdayRepository], for tests. [seenAll] = every card already
/// shown (app tests that aren't about birthdays never see one).
class BirthdayRepositoryFake implements BirthdayRepository {
  BirthdayRepositoryFake({this.seenAll = false});

  final bool seenAll;

  /// "petId|year" (birthday) and "petId|year|month" (monthly) entries
  /// marked seen.
  final Set<String> marked = {};

  @override
  Future<bool> seen(String petId, int year, {int? month}) async =>
      seenAll || marked.contains(birthdaySeenEntry(petId, year, month: month));

  @override
  Future<void> markSeen(String petId, int year, {int? month}) async =>
      marked.add(birthdaySeenEntry(petId, year, month: month));
}
