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
  final DateTime noon = DateTime(2026, 11, 27, 12);

  group('BR-29: the state comes from the app state', () {
    test('nothing due → idle', () {
      expect(BuddyMood.pick(now: noon, items: const []), BuddyState.idle);
      expect(
        BuddyMood.pick(
          now: noon,
          items: [_item(CareStatus.dueSoon, DateTime(2026, 11, 30))],
        ),
        BuddyState.idle,
      );
    });

    test('overdue or due today → remind', () {
      expect(
        BuddyMood.pick(
          now: noon,
          items: [_item(CareStatus.overdue, DateTime(2026, 11, 20))],
        ),
        BuddyState.remind,
      );
      expect(
        BuddyMood.pick(
          now: noon,
          items: [_item(CareStatus.dueSoon, DateTime(2026, 11, 27))],
        ),
        BuddyState.remind,
      );
    });

    test('the BR-15 anti-rabies prompt (an overdue item) is remind', () {
      const CareItem prompt = CareItem(
        pet: _bantay,
        record: null,
        status: CareStatus.overdue,
      );
      expect(
        BuddyMood.pick(now: noon, items: const [prompt]),
        BuddyState.remind,
      );
    });

    test('done in the last 10 s → party; then idle', () {
      final DateTime done = noon.subtract(const Duration(seconds: 3));
      expect(
        BuddyMood.pick(now: noon, items: const [], lastDoneAt: done),
        BuddyState.party,
      );
      expect(
        BuddyMood.pick(
          now: done.add(BuddyMood.partyFor),
          items: const [],
          lastDoneAt: done,
        ),
        BuddyState.idle,
      );
    });

    test('never party while something is overdue', () {
      expect(
        BuddyMood.pick(
          now: noon,
          items: [_item(CareStatus.overdue, DateTime(2026, 11, 20))],
          lastDoneAt: noon,
        ),
        BuddyState.remind,
      );
    });
  });

  group('quiet hours → sleep (default 10 PM–7 AM, BR-18)', () {
    test(
      'edges: 9:59 PM awake, 10:00 PM asleep, 6:59 AM asleep, 7:00 awake',
      () {
        DateTime at(int h, int m) => DateTime(2026, 11, 27, h, m);
        expect(
          BuddyMood.pick(now: at(21, 59), items: const []),
          BuddyState.idle,
        );
        expect(
          BuddyMood.pick(now: at(22, 0), items: const []),
          BuddyState.sleep,
        );
        expect(
          BuddyMood.pick(now: at(6, 59), items: const []),
          BuddyState.sleep,
        );
        expect(BuddyMood.pick(now: at(7, 0), items: const []), BuddyState.idle);
      },
    );

    test('sleep wins over remind (Mochi never nags at night)', () {
      expect(
        BuddyMood.pick(
          now: DateTime(2026, 11, 27, 23),
          items: [_item(CareStatus.overdue, DateTime(2026, 11, 20))],
        ),
        BuddyState.sleep,
      );
    });

    test("the user's own quiet hours, also not across midnight", () {
      const UserSettings s = UserSettings(quietFrom: '13:00', quietTo: '15:00');
      expect(
        BuddyMood.pick(now: noon, items: const [], settings: s),
        BuddyState.idle,
      );
      expect(
        BuddyMood.pick(
          now: DateTime(2026, 11, 27, 14),
          items: const [],
          settings: s,
        ),
        BuddyState.sleep,
      );
      expect(
        BuddyMood.pick(
          now: DateTime(2026, 11, 27, 23),
          items: const [],
          settings: s,
        ),
        BuddyState.idle,
      );
    });
  });

  test('BR-27: "none" hides the Buddy; mochi and missing show it', () {
    expect(BuddyChoice.isHidden('none'), isTrue);
    expect(BuddyChoice.isHidden('mochi'), isFalse);
    expect(BuddyChoice.isHidden(null), isFalse);
  });

  test('every state has its words, for every Buddy', () {
    for (final String b in BuddyChoice.buddies) {
      for (final BuddyState s in BuddyState.values) {
        expect(BuddyMood.line(s, buddy: b), isNotEmpty, reason: '$b $s');
      }
    }
  });

  group('P1a: words per Buddy (prototype screen 21)', () {
    test('hello uses the sound and name', () {
      expect(
        BuddyMood.line(BuddyState.idle, buddy: BuddyChoice.kiki),
        startsWith("Meow~ Hi, I'm Kiki, your pet care buddy!"),
      );
      expect(
        BuddyMood.line(BuddyState.idle),
        startsWith("Woof! Hi, I'm Mochi,"),
      );
    });

    test('party and sleep lines', () {
      expect(
        BuddyMood.line(BuddyState.party, buddy: BuddyChoice.bun),
        'All done! Bun does happy binky jumps.',
      );
      expect(
        BuddyMood.line(BuddyState.sleep, buddy: BuddyChoice.shelly),
        'Yawn… Shelly crawls home and hides in her shell. '
        'Reminders wait until 7:00 AM.',
      );
    });

    test('sleep names the end of the user\'s quiet hours', () {
      expect(
        BuddyMood.line(
          BuddyState.sleep,
          buddy: BuddyChoice.pip,
          settings: const UserSettings(quietTo: '06:30'),
        ),
        endsWith('Reminders wait until 6:30 AM.'),
      );
    });

    test('no dose words in any line (BR-42)', () {
      for (final String b in BuddyChoice.buddies) {
        for (final BuddyState s in BuddyState.values) {
          expect(
            BuddyMood.line(s, buddy: b),
            isNot(matches(RegExp(r'\b(mg|ml|mL|dose|tablet)\b'))),
          );
        }
      }
    });

    test('ids, names and the "None" fallback', () {
      expect(BuddyChoice.buddies, ['mochi', 'kiki', 'bun', 'pip', 'shelly']);
      expect(BuddyChoice.isValid('none'), isTrue);
      expect(BuddyChoice.isValid('dragon'), isFalse);
      expect(BuddyChoice.artOf('none'), BuddyChoice.mochi);
      expect(BuddyChoice.artOf(null), BuddyChoice.mochi);
      expect(BuddyChoice.nameOf('pip'), 'Pip');
    });
  });
}
