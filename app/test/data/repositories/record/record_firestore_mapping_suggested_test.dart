import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/repositories/record/record_firestore_mapping.dart';

void main() {
  final RecordDraft suggestion = RecordDraft(
    type: RecordType.vaccine,
    title: 'Anti-rabies',
    dateGiven: DateTime(2026, 11, 27),
    nextDue: DateTime(2027, 2, 27),
    suggested: true,
  );

  test('M12: suggested is stored only when true (Rules: needs nextDue)', () {
    expect(newRecordToMap(suggestion)[RecordFields.suggested], isTrue);
    expect(
      newRecordToMap(suggestion.copyWith(suggested: false))
          .containsKey(RecordFields.suggested),
      isFalse,
    );
  });

  test('read back: suggested true; missing or not a bool = false', () {
    final Map<String, Object?> data = {
      ...newRecordToMap(suggestion),
      RecordFields.dateGiven: DateTime(2026, 11, 27),
    };
    expect(recordFromMap('r1', 'p1', data)!.suggested, isTrue);
    expect(
      recordFromMap('r1', 'p1', {
        ...data,
        RecordFields.suggested: 'yes',
      })!.suggested,
      isFalse,
    );
    data.remove(RecordFields.suggested);
    expect(recordFromMap('r1', 'p1', data)!.suggested, isFalse);
  });

  test('editing a suggestion keeps it; making it real removes the key', () {
    final PetRecord before = PetRecord(
      id: 'r1',
      petId: 'p1',
      type: RecordType.vaccine,
      title: 'Anti-rabies',
      dateGiven: DateTime(2026, 11, 27),
      nextDue: DateTime(2027, 2, 27),
      suggested: true,
    );
    final RecordDraft kept = RecordDraft.fromRecord(before)
        .copyWith(product: 'Nobivac');
    expect(kept.suggested, isTrue);
    expect(recordChangesToMap(before, kept).remove, isEmpty);

    final RecordDraft real = kept.copyWith(suggested: false);
    expect(recordChangesToMap(before, real).remove, {RecordFields.suggested});
  });
}
