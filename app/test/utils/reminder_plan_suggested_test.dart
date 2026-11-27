import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/utils/care_status.dart';
import 'package:furkeeper/utils/reminder_plan.dart';

const Pet _bantay = Pet(id: 'p1', name: 'Bantay', species: Species.dog);

void main() {
  test(
    'real record replaces suggestion: one live item, reminders only from the '
    'real record (BR-43)',
    () {
      final DateTime now = DateTime(2026, 11, 27, 9);
      final PetRecord suggestion = PetRecord(
        id: 'sug',
        petId: 'p1',
        type: RecordType.vaccine,
        title: 'Anti-rabies',
        dateGiven: DateTime(2026, 11, 20),
        nextDue: DateTime(2026, 12, 10),
        suggested: true,
        createdAt: DateTime(2026, 11, 20),
      );
      // The vet's real record of the same item, entered after the suggestion
      // (with an older date given).
      final PetRecord real = PetRecord(
        id: 'real',
        petId: 'p1',
        type: RecordType.vaccine,
        title: 'Anti-rabies',
        dateGiven: DateTime(2026, 11, 15),
        nextDue: DateTime(2027, 11, 15),
        createdAt: DateTime(2026, 11, 26),
      );
      // Newest first by date given, like the repository.
      final List<PetRecord> records = [suggestion, real];

      // One live item: the real record.
      expect(latestIds(records), {'real'});
      expect(careItemsOf(_bantay, records, now).map((i) => i.record?.id), [
        'real',
      ]);

      // Reminders only from the real record: the suggestion's Dec 10 ones
      // are no longer planned (the sync cancels them).
      final List<PlannedReminder> plan = ReminderPlanner.plan(
        [_bantay],
        {'p1': records},
        const ReminderTimes(),
        now,
      );
      expect(plan, isNotEmpty);
      expect(plan.every((r) => r.recordId == 'real'), isTrue);

      // Before the real record: the suggestion's reminders were planned.
      final List<PlannedReminder> before = ReminderPlanner.plan(
        [_bantay],
        {
          'p1': [suggestion],
        },
        const ReminderTimes(),
        now,
      );
      expect(before.map((r) => r.recordId).toSet(), {'sug'});
    },
  );
}
