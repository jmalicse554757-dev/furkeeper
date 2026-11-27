import 'package:freezed_annotation/freezed_annotation.dart';

import 'package:furkeeper/data/models/record_type.dart';

part 'pet_record.freezed.dart';

/// A health record, from `users/{uid}/pets/{petId}/records/{recordId}`
/// (M4, BR-11–16). Photos live on the phone (no path here).
///
/// No generated toString: notes and product names stay out of logs (15.7).
@Freezed(toStringOverride: false)
abstract class PetRecord with _$PetRecord {
  const factory PetRecord({
    required String id,
    required String petId,
    required RecordType type,
    required String title,

    /// A date only, at local midnight (like birthdays).
    required DateTime dateGiven,
    DateTime? nextDue,
    String? product,
    String? lotNo,
    String? clinicName,
    String? vetName,
    String? notes,
    double? weightKg,

    /// Reminders 3 days before, 1 day before and on the day (M5).
    @Default(true) bool remindD3,
    @Default(true) bool remindD1,
    @Default(true) bool remindD0,

    /// Set when marked done (BR-14).
    DateTime? doneAt,

    /// M12 (BR-43): made by "Add to reminders" in the Pet care guide, not
    /// from a vet booklet. dateGiven is the day it was added; a real record
    /// of the same item added later replaces it.
    @Default(false) bool suggested,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) = _PetRecord;

  const PetRecord._();

  bool get isDone => doneAt != null;
}

/// What Add / Edit record saves. Empty optional values are null.
@Freezed(toStringOverride: false)
abstract class RecordDraft with _$RecordDraft {
  const factory RecordDraft({
    required RecordType type,
    required String title,
    required DateTime dateGiven,
    DateTime? nextDue,
    String? product,
    String? lotNo,
    String? clinicName,
    String? vetName,
    String? notes,
    double? weightKg,
    @Default(true) bool remindD3,
    @Default(true) bool remindD1,
    @Default(true) bool remindD0,
    @Default(false) bool suggested,
  }) = _RecordDraft;

  factory RecordDraft.fromRecord(PetRecord r) => RecordDraft(
    type: r.type,
    title: r.title,
    dateGiven: r.dateGiven,
    nextDue: r.nextDue,
    product: r.product,
    lotNo: r.lotNo,
    clinicName: r.clinicName,
    vetName: r.vetName,
    notes: r.notes,
    weightKg: r.weightKg,
    remindD3: r.remindD3,
    remindD1: r.remindD1,
    remindD0: r.remindD0,
    suggested: r.suggested,
  );
}
