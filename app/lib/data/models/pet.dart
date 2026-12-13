import 'package:freezed_annotation/freezed_annotation.dart';

import 'package:furkeeper/data/models/sex.dart';
import 'package:furkeeper/data/models/species.dart';

part 'pet.freezed.dart';

/// A pet, from `users/{uid}/pets/{petId}` (Master Plan section 11, BR-08).
///
/// The photo isn't here: in Phase 1 it lives on the phone as
/// `pets/{id}.jpg` (Decisions: no photoPath in Firestore).
///
/// No generated toString, so an accidental print never shows the pet's
/// name or health notes (Master Plan 15.7).
@Freezed(toStringOverride: false)
abstract class Pet with _$Pet {
  const factory Pet({
    /// The Firestore document ID (a random 20-character auto-id).
    required String id,
    required String name,
    required Species species,

    /// The kind typed in when [species] is [Species.other] (BR-08). Only
    /// saved for "Other"; null or empty on old data shows "Other".
    String? otherSpecies,
    String? breed,
    String? motherBreed,
    String? fatherBreed,
    Sex? sex,

    /// A date only, at local midnight. Null = unknown (age hidden).
    DateTime? birthday,
    double? weightKg,

    /// "Allergies and conditions", set on Edit pet.
    String? allergies,
    @Default(false) bool passedAway,
    DateTime? passedAwayAt,

    /// Server times; an estimate while the write is still pending.
    DateTime? createdAt,
    DateTime? updatedAt,
  }) = _Pet;

  const Pet._();

  /// "Not sure" on the form = both parents' breeds unknown.
  bool get parentsUnknown => motherBreed == null && fatherBreed == null;

  /// What to show for the species everywhere a pet is listed (card, Info,
  /// PDF): the typed-in kind when "Other" is picked and filled, else the
  /// species label. Old "Other" data with no kind falls back to "Other".
  String get speciesLabel {
    final String? other = otherSpecies;
    if (species == Species.other && other != null && other.isNotEmpty) {
      return other;
    }
    return species.label;
  }
}

/// What the Add pet / Edit pet form saves. Empty optional values are null
/// (a cleared field is removed from Firestore, never saved as "").
@Freezed(toStringOverride: false)
abstract class PetDraft with _$PetDraft {
  const factory PetDraft({
    required String name,
    required Species species,
    String? otherSpecies,
    String? breed,
    String? motherBreed,
    String? fatherBreed,
    Sex? sex,
    DateTime? birthday,
    double? weightKg,
    String? allergies,
  }) = _PetDraft;

  /// The form's starting values for Edit pet.
  factory PetDraft.fromPet(Pet pet) => PetDraft(
    name: pet.name,
    species: pet.species,
    otherSpecies: pet.otherSpecies,
    breed: pet.breed,
    motherBreed: pet.motherBreed,
    fatherBreed: pet.fatherBreed,
    sex: pet.sex,
    birthday: pet.birthday,
    weightKg: pet.weightKg,
    allergies: pet.allergies,
  );
}
