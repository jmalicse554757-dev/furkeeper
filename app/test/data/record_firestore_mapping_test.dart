import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/repositories/record/record_firestore_mapping.dart';

void main() {
  final DateTime given = DateTime(2026, 11, 2, 15, 30);
  final DateTime due = DateTime(2027, 2, 2);

  RecordDraft draft({
    String title = 'Deworming',
    DateTime? nextDue,
    String? product,
    String? notes,
    bool d1 = true,
  }) => RecordDraft(
    type: RecordType.deworming,
    title: title,
    dateGiven: given,
    nextDue: nextDue,
    product: product,
    notes: notes,
    remindD1: d1,
  );

  group('newRecordToMap', () {
    test('a minimal record: type, title, date only', () {
      expect(newRecordToMap(draft()), {
        'type': 'deworming',
        'title': 'Deworming',
        'dateGiven': DateTime(2026, 11, 2),
      });
    });

    test('next due adds the remind map; text is trimmed; "" left out', () {
      final Map<String, Object?> map = newRecordToMap(
        draft(
          title: '  Deworming ',
          nextDue: due,
          product: ' Drontal ',
          notes: '   ',
          d1: false,
        ),
      );
      expect(map['title'], 'Deworming');
      expect(map['product'], 'Drontal');
      expect(map.containsKey('notes'), isFalse);
      expect(map['nextDue'], due);
      expect(map['remind'], {'d3': true, 'd1': false, 'd0': true});
    });

    test('a weight record keeps weightKg', () {
      final Map<String, Object?> map = newRecordToMap(
        RecordDraft(
          type: RecordType.weight,
          title: 'Weight',
          dateGiven: given,
          weightKg: 12.5,
        ),
      );
      expect(map['type'], 'weight');
      expect(map['weightKg'], 12.5);
    });
  });

  group('recordChangesToMap', () {
    final PetRecord before = recordFromMap('r1', 'p1', {
      ...newRecordToMap(draft(nextDue: due, product: 'Drontal')),
      'createdAt': DateTime(2026, 11, 2),
    })!;

    test('nothing changed = nothing to write', () {
      final changes = recordChangesToMap(
        before,
        RecordDraft.fromRecord(before),
      );
      expect(changes.set, isEmpty);
      expect(changes.remove, isEmpty);
    });

    test('a changed reminder sets the whole remind map', () {
      final changes = recordChangesToMap(
        before,
        RecordDraft.fromRecord(before).copyWith(remindD3: false),
      );
      expect(changes.set, {
        'remind': {'d3': false, 'd1': true, 'd0': true},
      });
    });

    test('clearing next due removes nextDue and remind', () {
      final changes = recordChangesToMap(
        before,
        RecordDraft.fromRecord(before).copyWith(nextDue: null, product: ''),
      );
      expect(changes.set, isEmpty);
      expect(changes.remove, {'nextDue', 'remind', 'product'});
    });
  });

  group('recordFromMap', () {
    test('reads every field', () {
      final PetRecord r = recordFromMap('r1', 'p1', {
        'type': 'vaccine',
        'title': 'Anti-rabies',
        'dateGiven': given,
        'nextDue': due,
        'product': 'Rabisin',
        'lotNo': 'L-22',
        'clinicName': 'Sample Clinic',
        'vetName': 'Dr. A',
        'notes': 'Fine',
        'weightKg': 12,
        'remind': {'d3': false, 'd1': true, 'd0': true},
        'doneAt': DateTime(2026, 11, 3),
      })!;
      expect(r.id, 'r1');
      expect(r.petId, 'p1');
      expect(r.type, RecordType.vaccine);
      expect(r.dateGiven, DateTime(2026, 11, 2));
      expect(r.weightKg, 12.0);
      expect(r.remindD3, isFalse);
      expect(r.remindD1, isTrue);
      expect(r.isDone, isTrue);
      expect(r.lotNo, 'L-22');
    });

    test('missing remind = all on', () {
      final PetRecord r = recordFromMap('r1', 'p1', newRecordToMap(draft()))!;
      expect([r.remindD3, r.remindD1, r.remindD0], [true, true, true]);
    });

    test('unknown type, no title or no date = null', () {
      expect(
        recordFromMap('r', 'p', {
          'type': 'surgery',
          'title': 'x',
          'dateGiven': given,
        }),
        isNull,
      );
      expect(
        recordFromMap('r', 'p', {'type': 'weight', 'dateGiven': given}),
        isNull,
      );
      expect(recordFromMap('r', 'p', {'type': 'weight', 'title': 'x'}), isNull);
    });
  });

  test('compareRecords: newest date first, then newest createdAt', () {
    PetRecord r(String id, DateTime date, [DateTime? created]) => PetRecord(
      id: id,
      petId: 'p',
      type: RecordType.weight,
      title: 'Weight',
      dateGiven: date,
      createdAt: created,
    );
    final List<PetRecord> list = [
      r('a', DateTime(2026, 1, 1), DateTime(2026, 1, 1)),
      r('b', DateTime(2026, 3, 1), DateTime(2026, 3, 1)),
      r('c', DateTime(2026, 3, 1), DateTime(2026, 3, 2)),
      r('d', DateTime(2026, 3, 1)),
    ]..sort(compareRecords);
    expect(list.map((r) => r.id), ['d', 'c', 'b', 'a']);
  });
}
