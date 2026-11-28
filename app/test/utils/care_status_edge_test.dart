import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/utils/care_schedule.dart';
import 'package:furkeeper/utils/care_status.dart';

// Edge cases for BR-13 / BR-15 / BR-43.
//
// Already covered, so skipped here:
//   care_status_test.dart:
//     - 'BR-13: overdue, due soon (0-7 days, <= 7), upcoming' (due yesterday,
//       today, +7, +8 with plain dates)
//     - 'done when marked done or replaced by a newer record'
//     - 'a one-off record has no status'
//     - 'latestIds: newest of each type + title (any case)'
//     - 'only open items; BR-15 prompt first, then most urgent'
//     - 'an up-to-date anti-rabies record: no BR-15 flag'
//     - 'BR-15: an OVERDUE anti-rabies record is flagged, first, no duplicate
//       prompt' (listed first, "required by law", needs care)
//     - 'BR-15: an old anti-rabies record with no next due -> prompt'
//     - 'BR-15 prompt from 3 months old; no birthday = shown'
//     - 'no prompt for other species; nothing for a memorial pet'
//     - 'upToDatePercent: not overdue / open records; null with none'
//   care_status_suggested_test.dart:
//     - 'a real record entered later wins, even with an older date given'
//     - 'a suggestion added after an older real record is the current one'
//     - suggestions never count for Home, needs care or Up to date
//
// Fixed local DateTimes only: no DateTime.now(), so the day the suite runs
// never changes a result.
//
// Records reach care_status newest first; ties on date given keep whichever
// comes first in the list (latestIds uses putIfAbsent), as tested below.

PetRecord _rec(
  String id, {
  RecordType type = RecordType.deworming,
  String title = 'Deworming',
  DateTime? given,
  DateTime? due,
  DateTime? doneAt,
  bool suggested = false,
  DateTime? created,
}) => PetRecord(
  id: id,
  petId: 'p1',
  type: type,
  title: title,
  dateGiven: given ?? DateTime(2026, 9, 1),
  nextDue: due,
  doneAt: doneAt,
  suggested: suggested,
  createdAt: created,
);

PetRecord _rabies({
  String id = 'rab',
  DateTime? given,
  DateTime? due,
}) => _rec(
  id,
  type: RecordType.vaccine,
  title: 'Anti-rabies',
  given: given ?? DateTime(2026, 9, 1),
  due: due,
);

const Pet _dog = Pet(id: 'p1', name: 'Kaido', species: Species.dog);
const Pet _cat = Pet(id: 'p1', name: 'Muning', species: Species.cat);

/// The real records among the items (a dog with no anti-rabies record also
/// gets the BR-15 prompt, which is not a record).
List<CareItem> _records(List<CareItem> items) => [
  for (final CareItem i in items)
    if (!i.isRabiesPrompt) i,
];

void main() {
  group('status edges around midnight', () {
    final DateTime lateNight = DateTime(2026, 3, 1, 23, 59, 59, 999);

    test('due at 00:00 tomorrow, looked at 23:59 today, is due soon', () {
      final PetRecord r = _rec('r', due: DateTime(2026, 3, 2));
      expect(statusOf(r, latest: true, today: lateNight), CareStatus.dueSoon);
      expect(daysUntil(r.nextDue!, lateNight), 1);
      expect(
        dueText(
          CareItem(pet: _dog, record: r, status: CareStatus.dueSoon),
          lateNight,
        ),
        'due tomorrow',
      );
    });

    test('due at 23:59 today counts as due today all day', () {
      final PetRecord r = _rec('r', due: DateTime(2026, 3, 1, 23, 59, 59, 999));
      expect(
        statusOf(r, latest: true, today: DateTime(2026, 3, 1)),
        CareStatus.dueSoon,
      );
      expect(daysUntil(r.nextDue!, lateNight), 0);
      expect(dueText(CareItem(pet: _dog, record: r, status: CareStatus.dueSoon),
          lateNight), 'due today');
    });

    test('due at 23:59 yesterday is overdue even at 00:00 today', () {
      final PetRecord r = _rec('r', due: DateTime(2026, 2, 28, 23, 59));
      expect(
        statusOf(r, latest: true, today: DateTime(2026, 3, 1)),
        CareStatus.overdue,
      );
      expect(
        statusOf(r, latest: true, today: DateTime(2026, 3, 1, 0, 0, 0, 1)),
        CareStatus.overdue,
      );
    });

    test('the 7 / 8 day edge holds at 23:59 as well', () {
      CareStatus? at(int days, DateTime today) => statusOf(
        _rec('r', due: DateTime(2026, 3, 1).add(Duration(days: days))),
        latest: true,
        today: today,
      );
      expect(at(7, lateNight), CareStatus.dueSoon);
      expect(at(8, lateNight), CareStatus.upcoming);
      expect(at(-1, lateNight), CareStatus.overdue);
    });
  });

  group('the newest record of an item is the live one', () {
    test('the same title with another type is a separate item', () {
      final List<PetRecord> records = [
        _rec('dw', title: 'Deworming', given: DateTime(2026, 11, 1)),
        _rec(
          'vax',
          type: RecordType.vaccine,
          title: 'Deworming',
          given: DateTime(2026, 8, 1),
        ),
      ];
      expect(latestIds(records), {'dw', 'vax'});
      expect(careKey(records[0]) == careKey(records[1]), isFalse);
    });

    test('two records with the same date given: the first in the list wins',
        () {
      // The repository sends newest first, so the tie keeps its first entry.
      final DateTime sameDay = DateTime(2026, 11, 10);
      final List<PetRecord> records = [
        _rec('first', given: sameDay, due: DateTime(2026, 12, 10)),
        _rec('second', given: sameDay, due: DateTime(2026, 12, 10)),
      ];
      expect(latestIds(records), {'first'});
      final List<CareItem> items = careItemsOf(_dog, records, sameDay);
      expect(_records(items).map((i) => i.record?.id), ['first']);
    });

    test('a record with doneAt is not open', () {
      final PetRecord done = _rec(
        'done',
        due: DateTime(2026, 1, 1), // long overdue
        doneAt: DateTime(2026, 1, 2),
      );
      expect(
        statusOf(done, latest: true, today: DateTime(2026, 3, 1)),
        CareStatus.done,
      );
      expect(
        _records(careItemsOf(_dog, [done], DateTime(2026, 3, 1))),
        isEmpty,
      );
    });

    test('a done newest record closes an older overdue one', () {
      final List<PetRecord> records = [
        _rec(
          'new',
          given: DateTime(2026, 2, 1),
          due: DateTime(2026, 5, 1),
          doneAt: DateTime(2026, 2, 2),
        ),
        _rec('old', given: DateTime(2025, 8, 1), due: DateTime(2025, 11, 1)),
      ];
      expect(latestIds(records), {'new'});
      expect(
        _records(careItemsOf(_dog, records, DateTime(2026, 3, 1))),
        isEmpty,
      );
    });
  });

  group('suggestions (BR-43)', () {
    final DateTime today = DateTime(2026, 11, 27);

    test('a real record added before the suggestion is not open', () {
      // The suggestion is the current one, so the real record counts as
      // replaced even though its next due date has passed.
      final List<PetRecord> records = [
        _rec(
          'sug',
          given: DateTime(2026, 11, 27),
          created: DateTime(2026, 11, 27, 10),
          suggested: true,
        ),
        _rec(
          'real',
          given: DateTime(2026, 10, 1),
          due: DateTime(2026, 11, 1),
          created: DateTime(2026, 11, 26),
        ),
      ];
      expect(latestIds(records), {'sug'});
      expect(_records(careItemsOf(_dog, records, today)), isEmpty);
    });

    test('two suggestions for the same item: the first in the list wins', () {
      final List<PetRecord> records = [
        _rec(
          'sug-new',
          given: DateTime(2026, 11, 27),
          created: DateTime(2026, 11, 27),
          suggested: true,
        ),
        _rec(
          'sug-old',
          given: DateTime(2026, 11, 20),
          created: DateTime(2026, 11, 20),
          suggested: true,
        ),
      ];
      expect(latestIds(records), {'sug-new'});
    });

    test('a suggestion keeps a real rabies record from counting as given', () {
      expect(
        CareSchedule.isRabies(
          _rec('s', type: RecordType.vaccine, title: 'Anti-rabies',
              suggested: true),
        ),
        isTrue,
      );
      final List<CareItem> items = careItemsOf(_dog, [
        _rec(
          'sug',
          type: RecordType.vaccine,
          title: 'Anti-rabies',
          given: today,
          created: today,
          suggested: true,
        ),
      ], today);
      expect(items.single.isRabiesPrompt, isTrue);
    });
  });

  group('Up to date %', () {
    final DateTime today = DateTime(2026, 11, 21);

    test('all open records overdue is 0, the prompt is still not counted', () {
      final List<CareItem> items = careItemsOf(_dog, [
        _rec('a', due: DateTime(2026, 11, 1)),
        _rec(
          'b',
          type: RecordType.fleaTick,
          title: 'Flea',
          due: DateTime(2026, 11, 2),
        ),
      ], today);
      expect(items.any((i) => i.isRabiesPrompt), isTrue);
      expect(upToDatePercent(items), 0);
    });

    test('rounds to whole percent', () {
      final List<CareItem> items = careItemsOf(_dog, [
        _rec('late', due: DateTime(2026, 11, 1)),
        for (int i = 0; i < 5; i++)
          _rec(
            'ok$i',
            type: RecordType.fleaTick,
            title: 'Flea $i',
            due: DateTime(2026, 12, 1),
          ),
      ], today);
      expect(upToDatePercent(items), 83); // 5 / 6 = 83.3
    });
  });

  group('BR-15 anti-rabies prompt', () {
    final Pet puppy = _dog.copyWith(birthday: DateTime(2026, 8, 22));

    test('exactly 3 months old: the day before, on and after', () {
      // 3 months after Aug 22 is Nov 22.
      expect(careItemsOf(puppy, const [], DateTime(2026, 11, 21)), isEmpty);
      expect(
        careItemsOf(puppy, const [], DateTime(2026, 11, 22))
            .single
            .isRabiesPrompt,
        isTrue,
      );
      expect(
        careItemsOf(puppy, const [], DateTime(2026, 11, 23))
            .single
            .isRabiesPrompt,
        isTrue,
      );
    });

    test('cats get the prompt too', () {
      expect(
        careItemsOf(_cat, const [], DateTime(2026, 3, 1)).single.isRabiesPrompt,
        isTrue,
      );
    });

    test('a newest anti-rabies with no next due: 364 / 365 / 366 days', () {
      List<CareItem> after(int days) => careItemsOf(
            _dog,
            [
              _rabies(
                given: DateTime(2026, 11, 21).subtract(Duration(days: days)),
              ),
            ],
            DateTime(2026, 11, 21),
          );
      // 364 days: 12 months later is still ahead, not stale yet.
      expect(after(364), isEmpty);
      // 365 and 366 days: 12 months have passed, so the prompt returns.
      expect(after(365).single.isRabiesPrompt, isTrue);
      expect(after(366).single.isRabiesPrompt, isTrue);
    });

    test('a Feb 29 record going stale in a non-leap year', () {
      final PetRecord leap = _rabies(given: DateTime(2028, 2, 29));
      expect(
        careItemsOf(_dog, [leap], DateTime(2029, 2, 27)),
        isEmpty, // 2029-02-28 is still ahead
      );
      expect(
        careItemsOf(_dog, [leap], DateTime(2029, 2, 28)).single.isRabiesPrompt,
        isTrue,
      );
    });

    test('a record titled "Anti-rabies" that is not a vaccine is no shot', () {
      final PetRecord wrongType =
          _rec('x', type: RecordType.deworming, title: 'Anti-rabies');
      expect(CareSchedule.isRabies(wrongType), isFalse);
      expect(
        careItemsOf(_dog, [wrongType], DateTime(2026, 11, 21))
            .single
            .isRabiesPrompt,
        isTrue,
      );
    });

    test('an overdue anti-rabies alone: one item, law required, no prompt',
        () {
      final List<CareItem> items = careItemsOf(
        _dog,
        [_rabies(due: DateTime(2026, 11, 1))],
        DateTime(2026, 11, 21),
      );
      expect(items.length, 1);
      final CareItem rab = items.single;
      expect(rab.isRabiesPrompt, isFalse);
      expect(rab.lawRequired, isTrue);
      expect(rab.needsCare, isTrue);
      expect(rab.title, 'Anti-rabies');
    });

    test('an overdue anti-rabies comes before a longer overdue item', () {
      final List<CareItem> items = careItemsOf(_dog, [
        _rec('dw', due: DateTime(2026, 6, 1)), // overdue for longer
        _rabies(due: DateTime(2026, 11, 1)),
      ], DateTime(2026, 11, 21));
      expect(items.first.record?.id, 'rab');
      expect(items.last.record?.id, 'dw');
      expect(items.last.lawRequired, isFalse);
    });
  });
}
