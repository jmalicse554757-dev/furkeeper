import 'package:freezed_annotation/freezed_annotation.dart';

part 'pet.freezed.dart';
part 'pet.g.dart';

/// A pet, from `users/{uid}/pets/{petId}` (Master Plan section 11).
@freezed
abstract class Pet with _$Pet {
  const factory Pet({
    /// The Firestore document ID.
    required String id,
    required String name,

    /// One of the species values in Master Plan section 12.2.
    required String species,
    DateTime? birthday,
  }) = _Pet;

  factory Pet.fromJson(Map<String, Object?> json) => _$PetFromJson(json);
}
