import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/sex.dart';
import 'package:furkeeper/data/models/species.dart';

/// Field names of `users/{uid}/pets/{petId}`. They must match `validPet`
/// in firebase/firestore.rules (rules_shape_test checks it).
abstract final class PetFields {
  static const String name = 'name';
  static const String species = 'species';
  static const String otherSpecies = 'otherSpecies';
  static const String breed = 'breed';
  static const String motherBreed = 'motherBreed';
  static const String fatherBreed = 'fatherBreed';
  static const String sex = 'sex';
  static const String birthday = 'birthday';
  static const String weightKg = 'weightKg';
  static const String allergies = 'allergies';
  static const String passedAway = 'passedAway';
  static const String passedAwayAt = 'passedAwayAt'; // set by the service
  static const String createdAt = 'createdAt'; // set by the service
  static const String updatedAt = 'updatedAt'; // set by the service

  /// The optional keys a form can set or clear.
  static const List<String> optional = [
    otherSpecies,
    breed,
    motherBreed,
    fatherBreed,
    sex,
    birthday,
    weightKg,
    allergies,
  ];
}

/// [date] as a date only, at local midnight.
///
/// Birthdays are saved this way: in the Philippines local midnight is
/// 16:00 UTC the day before, so "today" is never after `request.time`
/// (UTC midnight of today would be, before 8 AM).
DateTime dateOnly(DateTime date) {
  final DateTime local = date.toLocal();
  return DateTime(local.year, local.month, local.day);
}

/// Trims [value]; empty → null (a cleared field is removed, never "").
String? _text(String? value) {
  final String? trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}

/// The draft's optional fields as stored values (missing = null).
Map<String, Object?> _optionalValues(PetDraft draft) => {
  // Only "Other" keeps a typed-in kind; any other species clears it.
  PetFields.otherSpecies: draft.species == Species.other
      ? _text(draft.otherSpecies)
      : null,
  PetFields.breed: _text(draft.breed),
  PetFields.motherBreed: _text(draft.motherBreed),
  PetFields.fatherBreed: _text(draft.fatherBreed),
  PetFields.sex: draft.sex?.wire,
  PetFields.birthday: draft.birthday == null ? null : dateOnly(draft.birthday!),
  PetFields.weightKg: draft.weightKg,
  PetFields.allergies: _text(draft.allergies),
};

/// A new pet doc, without createdAt/updatedAt (the service adds server
/// timestamps). Missing optional fields are left out.
Map<String, Object?> newPetToMap(PetDraft draft) => {
  PetFields.name: draft.name.trim(),
  PetFields.species: draft.species.wire,
  for (final MapEntry<String, Object?> e in _optionalValues(draft).entries)
    if (e.value != null) e.key: e.value,
  PetFields.passedAway: false,
};

/// What an Edit pet save changes: keys to [set] and keys to [remove]
/// (cleared fields). Both empty = nothing changed. updatedAt is added by
/// the service.
({Map<String, Object?> set, Set<String> remove}) petChangesToMap(
  Pet before,
  PetDraft after,
) {
  final Map<String, Object?> old = {
    PetFields.name: before.name,
    PetFields.species: before.species.wire,
    ..._optionalValues(PetDraft.fromPet(before)),
  };
  final Map<String, Object?> now = {
    PetFields.name: after.name.trim(),
    PetFields.species: after.species.wire,
    ..._optionalValues(after),
  };
  final Map<String, Object?> set = {};
  final Set<String> remove = {};
  for (final MapEntry<String, Object?> e in now.entries) {
    if (e.value == old[e.key]) continue;
    if (e.value == null) {
      remove.add(e.key);
    } else {
      set[e.key] = e.value;
    }
  }
  return (set: set, remove: remove);
}

/// The pet in a stored doc, or null when the doc can't be read (unknown
/// species or no name; the Rules make that impossible, but old or bad data
/// must not crash the list).
Pet? petFromMap(String id, Map<String, Object?> data) {
  final Object? name = data[PetFields.name];
  final Species? species = Species.fromWire(data[PetFields.species]);
  if (name is! String || species == null) return null;

  String? text(String key) {
    final Object? value = data[key];
    return value is String && value.isNotEmpty ? value : null;
  }

  DateTime? time(String key) {
    final Object? value = data[key];
    return value is DateTime ? value : null;
  }

  final Object? weight = data[PetFields.weightKg];
  final DateTime? birthday = time(PetFields.birthday);
  return Pet(
    id: id,
    name: name,
    species: species,
    otherSpecies: text(PetFields.otherSpecies),
    breed: text(PetFields.breed),
    motherBreed: text(PetFields.motherBreed),
    fatherBreed: text(PetFields.fatherBreed),
    sex: Sex.fromWire(data[PetFields.sex]),
    birthday: birthday == null ? null : dateOnly(birthday),
    weightKg: weight is num ? weight.toDouble() : null,
    allergies: text(PetFields.allergies),
    passedAway: data[PetFields.passedAway] == true,
    passedAwayAt: time(PetFields.passedAwayAt),
    createdAt: time(PetFields.createdAt),
    updatedAt: time(PetFields.updatedAt),
  );
}

/// My pets order: living pets first, then passed-away pets; each by
/// createdAt (oldest first). A pet still waiting for its server createdAt
/// is the newest.
int comparePets(Pet a, Pet b) {
  if (a.passedAway != b.passedAway) return a.passedAway ? 1 : -1;
  final DateTime? ca = a.createdAt;
  final DateTime? cb = b.createdAt;
  if (ca == null && cb != null) return 1;
  if (ca != null && cb == null) return -1;
  if (ca != null && cb != null) {
    final int byTime = ca.compareTo(cb);
    if (byTime != 0) return byTime;
  }
  return a.id.compareTo(b.id);
}
