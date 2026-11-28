import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/utils/buddy_mood.dart';
import 'package:furkeeper/utils/care_status.dart';

const Pet _bantay = Pet(id: 'p1', name: 'Bantay', species: Species.dog);

CareItem _item(CareStatus status, DateTime due) => CareItem(
  pet: _bantay,
  status: status,
  record: PetRecord(
    id: 'r1',
    petId: 'p1',
    type: RecordType.deworming,
    title: 'Deworming',
    dateGiven: DateTime(2026, 8, 1),
    nextDue: due,
  ),
);

void main() {
  // buddy_mood_test.dart already covers these, so they are not repeated here:
  // - the default edges 9:59 PM / 10:00 PM / 6:59 AM / 7:00 AM, all four in
  //   one test: "edges: 9:59 PM awake, 10:00 PM asleep, 6:59 AM asleep,
  //   7:00 awake";
  // - the custom 13:00-15:00 range at noon, 2:00 PM and 11:00 PM, in
  //   "the user's own quiet hours, also not across midnight";
  // - only the BR-15 anti-rabies prompt (no other items) at noon → remind, in
  //   "the BR-15 anti-rabies prompt (an overdue item) is remind";
  // - done 3 s ago → party and done + 10 s → idle, plus overdue + done →
  //   remind, in "done in the last 10 s → party; then idle" and
  //   "never party while something is overdue".
  // These are the boundaries in between.
  group('custom quiet hours edges', () {
    const UserSettings s = UserSettings(quietFrom: '13:00', quietTo: '15:00');

    BuddyState at(int h, int m) =>
        BuddyMood.pick(now: DateTime(2026, 11, 27, h, m), items: const [], settings: s);

    test('12:59 is awake, 13:00 is sleep', () {
      expect(at(12, 59), BuddyState.idle);
      expect(at(13, 0), BuddyState.sleep);
    });

    test('14:59 is still sleep, 15:00 is awake', () {
      expect(at(14, 59), BuddyState.sleep);
      expect(at(15, 0), BuddyState.idle);
    });
  });

  test('sleep beats remind at 11:30 PM with an overdue item', () {
    expect(
      BuddyMood.pick(
        now: DateTime(2026, 11, 27, 23, 30),
        items: [_item(CareStatus.overdue, DateTime(2026, 11, 20))],
      ),
      BuddyState.sleep,
    );
  });

  group('the party window: open below 10 s, closed at 10 s', () {
    final DateTime noon = DateTime(2026, 11, 27, 12);

    test('done 9 s ago → party', () {
      expect(
        BuddyMood.pick(
          now: noon,
          items: const [],
          lastDoneAt: noon.subtract(const Duration(seconds: 9)),
        ),
        BuddyState.party,
      );
    });

    test('exactly 10 s ago → idle (the window is closed at 10 s)', () {
      expect(
        BuddyMood.pick(
          now: noon,
          items: const [],
          lastDoneAt: noon.subtract(const Duration(seconds: 10)),
        ),
        BuddyState.idle,
      );
    });

    test('11 s ago → idle', () {
      expect(
        BuddyMood.pick(
          now: noon,
          items: const [],
          lastDoneAt: noon.subtract(const Duration(seconds: 11)),
        ),
        BuddyState.idle,
      );
    });

    test('done 2 s ago but something is overdue → remind, never party', () {
      expect(
        BuddyMood.pick(
          now: noon,
          items: [_item(CareStatus.overdue, DateTime(2026, 11, 20))],
          lastDoneAt: noon.subtract(const Duration(seconds: 2)),
        ),
        BuddyState.remind,
      );
    });
  });

  group('due today vs due tomorrow', () {
    final DateTime noon = DateTime(2026, 11, 27, 12);

    test('due later today → remind', () {
      expect(
        BuddyMood.pick(
          now: noon,
          items: [_item(CareStatus.dueSoon, DateTime(2026, 11, 27, 23, 59))],
        ),
        BuddyState.remind,
      );
    });

    test('due tomorrow → idle', () {
      expect(
        BuddyMood.pick(
          now: noon,
          items: [_item(CareStatus.dueSoon, DateTime(2026, 11, 28))],
        ),
        BuddyState.idle,
      );
    });
  });

  test('nothing at all → idle', () {
    expect(
      BuddyMood.pick(now: DateTime(2026, 11, 27, 12), items: const []),
      BuddyState.idle,
    );
  });
}
