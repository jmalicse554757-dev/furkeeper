import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/repositories/pet/pet_firestore_mapping.dart';

/// Field names of `users/{uid}/pets/{petId}/records/{recordId}`. They must
/// match `validRecord` in firebase/firestore.rules (rules_shape_test).
abstract final class RecordFields {
  static const String type = 'type';
  static const String title = 'title';
  static const String dateGiven = 'dateGiven';
  static const String nextDue = 'nextDue';
  static const String product = 'product';
  static const String lotNo = 'lotNo';
  static const String clinicName = 'clinicName';
  static const String vetName = 'vetName';
  static const String notes = 'notes';
  static const String weightKg = 'weightKg';

  /// {d3, d1, d0}: only when there is a next due date (M5 reads it).
  static const String remind = 'remind';
  static const String doneAt = 'doneAt'; // set by the service

  /// M12 (BR-43): true only for a guide suggestion; left out otherwise.
  static const String suggested = 'suggested';
  static const String createdAt = 'createdAt'; // set by the service
  static const String updatedAt = 'updatedAt'; // set by the service

  static const String remindD3 = 'd3';
  static const String remindD1 = 'd1';
  static const String remindD0 = 'd0';

  /// The optional keys a form can set or clear.
  static const List<String> optional = [
    nextDue,
    product,
    lotNo,
    clinicName,
    vetName,
    notes,
    weightKg,
    remind,
    suggested,
  ];
}

/// Trims [value]; empty → null (a cleared field is removed, never "").
String? _text(String? value) {
  final String? trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}

/// The draft as stored values (missing = null).
Map<String, Object?> _values(RecordDraft draft) => {
  RecordFields.type: draft.type.wire,
  RecordFields.title: draft.title.trim(),
  RecordFields.dateGiven: dateOnly(draft.dateGiven),
  RecordFields.nextDue: draft.nextDue == null ? null : dateOnly(draft.nextDue!),
  RecordFields.product: _text(draft.product),
  RecordFields.lotNo: _text(draft.lotNo),
  RecordFields.clinicName: _text(draft.clinicName),
  RecordFields.vetName: _text(draft.vetName),
  RecordFields.notes: _text(draft.notes),
  RecordFields.weightKg: draft.weightKg,
  RecordFields.remind: draft.nextDue == null
      ? null
      : {
          RecordFields.remindD3: draft.remindD3,
          RecordFields.remindD1: draft.remindD1,
          RecordFields.remindD0: draft.remindD0,
        },
  RecordFields.suggested: draft.suggested ? true : null,
};

/// A new record doc, without createdAt/updatedAt (the service adds server
/// timestamps). Missing optional fields are left out.
Map<String, Object?> newRecordToMap(RecordDraft draft) => {
  for (final MapEntry<String, Object?> e in _values(draft).entries)
    if (e.value != null) e.key: e.value,
};

bool _same(Object? a, Object? b) {
  if (a is Map && b is Map) {
    return a.length == b.length &&
        a.entries.every((e) => b.containsKey(e.key) && b[e.key] == e.value);
  }
  return a == b;
}

/// What an Edit record save changes: keys to [set] and keys to [remove]
/// (cleared fields). Both empty = nothing changed. updatedAt is added by
/// the service.
({Map<String, Object?> set, Set<String> remove}) recordChangesToMap(
  PetRecord before,
  RecordDraft after,
) {
  final Map<String, Object?> old = _values(RecordDraft.fromRecord(before));
  final Map<String, Object?> now = _values(after);
  final Map<String, Object?> set = {};
  final Set<String> remove = {};
  for (final MapEntry<String, Object?> e in now.entries) {
    if (_same(e.value, old[e.key])) continue;
    if (e.value == null) {
      remove.add(e.key);
    } else {
      set[e.key] = e.value;
    }
  }
  return (set: set, remove: remove);
}

/// The record in a stored doc, or null when it can't be read (unknown type,
/// no title or date; the Rules make that impossible, but bad data must not
/// crash the list).
PetRecord? recordFromMap(String id, String petId, Map<String, Object?> data) {
  final RecordType? type = RecordType.fromWire(data[RecordFields.type]);
  final Object? title = data[RecordFields.title];
  final Object? given = data[RecordFields.dateGiven];
  if (type == null || title is! String || given is! DateTime) return null;

  String? text(String key) {
    final Object? value = data[key];
    return value is String && value.isNotEmpty ? value : null;
  }

  DateTime? time(String key) {
    final Object? value = data[key];
    return value is DateTime ? value : null;
  }

  final Object? weight = data[RecordFields.weightKg];
  final Object? remind = data[RecordFields.remind];
  bool reminder(String key) =>
      remind is! Map || remind[key] is! bool || remind[key] == true;
  final DateTime? nextDue = time(RecordFields.nextDue);
  return PetRecord(
    id: id,
    petId: petId,
    type: type,
    title: title,
    dateGiven: dateOnly(given),
    nextDue: nextDue == null ? null : dateOnly(nextDue),
    product: text(RecordFields.product),
    lotNo: text(RecordFields.lotNo),
    clinicName: text(RecordFields.clinicName),
    vetName: text(RecordFields.vetName),
    notes: text(RecordFields.notes),
    weightKg: weight is num ? weight.toDouble() : null,
    remindD3: reminder(RecordFields.remindD3),
    remindD1: reminder(RecordFields.remindD1),
    remindD0: reminder(RecordFields.remindD0),
    doneAt: time(RecordFields.doneAt),
    suggested: data[RecordFields.suggested] == true,
    createdAt: time(RecordFields.createdAt),
    updatedAt: time(RecordFields.updatedAt),
  );
}

/// Newest first: by date given, then createdAt (a record still waiting for
/// its server createdAt is the newest), then id.
int compareRecords(PetRecord a, PetRecord b) {
  final int byDate = b.dateGiven.compareTo(a.dateGiven);
  if (byDate != 0) return byDate;
  final DateTime? ca = a.createdAt;
  final DateTime? cb = b.createdAt;
  if (ca == null && cb != null) return -1;
  if (ca != null && cb == null) return 1;
  if (ca != null && cb != null) {
    final int byTime = cb.compareTo(ca);
    if (byTime != 0) return byTime;
  }
  return a.id.compareTo(b.id);
}
