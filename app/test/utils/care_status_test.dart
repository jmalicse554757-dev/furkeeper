import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/utils/care_status.dart';

final DateTime today = DateTime(2026, 11, 21); // a Saturday

PetRecord rec(
  String id, {
  RecordType type = RecordType.deworming,
  String title = 'Deworming',
  DateTime? given,
  DateTime? due,
  bool done = false,
}) => PetRecord(
  id: id,
  petId: 'p1',
  type: type,
  title: title,
  dateGiven: given ?? DateTime(2026, 9, 1),
  nextDue: due,
  doneAt: done ? DateTime(2026, 11, 1) : null,
);

PetRecord rabies({DateTime? due}) => rec(
  'rab',
  type: RecordType.vaccine,
  title: 'Anti-rabies',
  due: due ?? DateTime(2027, 9, 1),
);

const Pet dog = Pet(id: 'p1', name: 'Kaido', species: Species.dog);

void main() {
  group('statusOf (BR-13)', () {
    CareStatus? status(
      DateTime? due, {
      bool latest = true,
      bool done = false,
    }) => statusOf(
      rec('r', due: due, done: done),
      latest: latest,
      today: today,
    );

    test('BR-13: overdue, due soon (0–7 days, ≤ 7), upcoming', () {
      expect(status(DateTime(2026, 11, 20)), CareStatus.overdue);
      expect(status(DateTime(2026, 11, 21)), CareStatus.dueSoon);
      expect(status(DateTime(2026, 11, 27)), CareStatus.dueSoon);
      expect(status(DateTime(2026, 11, 28)), CareStatus.dueSoon); // 7 days
      expect(status(DateTime(2026, 11, 29)), CareStatus.upcoming); // 8 days
    });

    test('done when marked done or replaced by a newer record', () {
      expect(status(DateTime(2026, 10, 1), done: true), CareStatus.done);
      expect(status(DateTime(2026, 10, 1), latest: false), CareStatus.done);
    });

    test('a one-off record has no status', () {
      expect(status(null), isNull);
    });
  });

  test('latestIds: newest of each type + title (any case)', () {
    final List<PetRecord> records = [
      rec('new', title: 'deworming ', given: DateTime(2026, 11, 1)),
      rec('old', given: DateTime(2026, 8, 1)),
      rec('w', type: RecordType.weight, title: 'Weight'),
    ];
    expect(latestIds(records), {'new', 'w'});
  });

  group('careItems', () {
    test('only open items; BR-15 prompt first, then most urgent', () {
      final List<CareItem> items = careItemsOf(dog, [
        rec(
          'soon',
          title: 'Flea',
          type: RecordType.fleaTick,
          due: DateTime(2026, 11, 25),
        ),
        rec('late', due: DateTime(2026, 11, 1)),
        rec('one-off', type: RecordType.vetVisit, title: 'Checkup'),
        rec(
          'done',
          title: 'Heartworm',
          type: RecordType.heartworm,
          due: DateTime(2026, 11, 2),
          done: true,
        ),
      ], today);
      expect(items.map((i) => i.record?.id), [null, 'late', 'soon']);
      expect(items[0].isRabiesPrompt, isTrue);
      expect(items[0].title, 'Anti-rabies');
      expect(items[0].needsCare, isFalse); // not in the My pets count
      expect(items[1].needsCare, isTrue);
    });

    test('an up-to-date anti-rabies record: no BR-15 flag', () {
      final CareItem item = careItemsOf(dog, [rabies()], today).single;
      expect(item.record!.id, 'rab');
      expect(item.lawRequired, isFalse);
    });

    test('BR-15: an OVERDUE anti-rabies record is flagged, first, no '
        'duplicate prompt', () {
      final List<CareItem> items = careItemsOf(dog, [
        rec('late-dw', due: DateTime(2026, 10, 1)), // overdue longer
        rabies(due: DateTime(2026, 11, 1)),
      ], today);
      expect(items.map((i) => i.record?.id), ['rab', 'late-dw']);
      final CareItem rab = items.first;
      expect(rab.status, CareStatus.overdue);
      expect(rab.isRabiesPrompt, isFalse);
      expect(rab.lawRequired, isTrue);
      expect(rab.needsCare, isTrue);
      expect(homeDueText(rab, today), 'overdue since Nov 1 · required by law');
      expect(
        rowSubtitle(rab.record!, rab.status, today),
        'Overdue since Nov 1 · required by law',
      );
      expect(items.last.lawRequired, isFalse);
    });

    test('BR-15: an old anti-rabies record with no next due → prompt', () {
      final PetRecord old = rabies().copyWith(
        nextDue: null,
        dateGiven: DateTime(2025, 11, 1),
      );
      expect(careItemsOf(dog, [old], today).single.isRabiesPrompt, isTrue);
      final PetRecord recent = old.copyWith(dateGiven: DateTime(2026, 6, 1));
      expect(careItemsOf(dog, [recent], today), isEmpty);
    });

    test('BR-15 prompt from 3 months old; no birthday = shown', () {
      expect(
        careItemsOf(
          dog.copyWith(birthday: DateTime(2026, 9, 1)),
          const [],
          today,
        ),
        isEmpty, // 2.7 months old
      );
      expect(
        careItemsOf(
          dog.copyWith(birthday: DateTime(2026, 8, 21)),
          const [],
          today,
        ).single.isRabiesPrompt,
        isTrue, // 3 months old today
      );
      expect(careItemsOf(dog, const [], today).single.isRabiesPrompt, isTrue);
    });

    test('no prompt for other species; nothing for a memorial pet', () {
      const Pet bird = Pet(id: 'p1', name: 'Kiwi', species: Species.bird);
      expect(careItemsOf(bird, const [], today), isEmpty);
      expect(
        careItemsOf(dog.copyWith(passedAway: true), [
          rec('late', due: DateTime(2026, 1, 1)),
        ], today),
        isEmpty,
      );
    });
  });

  test('upToDatePercent: not overdue ÷ open records; null with none', () {
    expect(upToDatePercent(const []), isNull);
    // A dog with no records: only the BR-15 prompt, which isn't counted.
    expect(upToDatePercent(careItemsOf(dog, const [], today)), isNull);
    final List<CareItem> items = careItemsOf(dog, [
      rabies(),
      rec('late', due: DateTime(2026, 11, 1)),
      rec(
        'flea',
        type: RecordType.fleaTick,
        title: 'Flea',
        due: DateTime(2026, 12, 1),
      ),
    ], today);
    expect(upToDatePercent(items), 67);
  });

  test('monthProgress: due this month, done ones counted', () {
    final ({int done, int total}) progress = monthProgress(
      {
        'p1': [
          rec('new', given: DateTime(2026, 11, 10), due: DateTime(2027, 2, 10)),
          rec(
            'replaced',
            given: DateTime(2026, 8, 10),
            due: DateTime(2026, 11, 10),
          ),
          rec(
            'open',
            type: RecordType.fleaTick,
            title: 'Flea',
            due: DateTime(2026, 11, 30),
          ),
          rec(
            'next',
            type: RecordType.heartworm,
            title: 'HW',
            due: DateTime(2026, 12, 1),
          ),
        ],
      },
      [dog],
      today,
    );
    expect(progress, (done: 1, total: 2));
  });

  test('dueText', () {
    CareItem item(DateTime due) => CareItem(
      pet: dog,
      record: rec('r', due: due),
      status: CareStatus.dueSoon,
    );
    expect(dueText(item(DateTime(2026, 11, 20)), today), 'overdue');
    expect(dueText(item(DateTime(2026, 11, 21)), today), 'due today');
    expect(dueText(item(DateTime(2026, 11, 22)), today), 'due tomorrow');
    expect(dueText(item(DateTime(2026, 11, 27)), today), 'due Fri');
    expect(dueText(item(DateTime(2026, 11, 28)), today), 'due Nov 28');
    expect(dueText(item(DateTime(2026, 12, 5)), today), 'due Dec 5');
    expect(
      dueText(
        const CareItem(pet: dog, record: null, status: CareStatus.overdue),
        today,
      ),
      'required by law',
    );
  });

  test('daysUntil is date-only', () {
    expect(daysUntil(DateTime(2026, 11, 22, 1), DateTime(2026, 11, 21, 23)), 1);
  });
}
