import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/repositories/sync/pending_writes.dart';

// M11 edge cases for the \"waiting to sync\" list and its sync errors (BR-38).
//
// Already covered by pending_writes_test.dart, not repeated here: saved on
// the phone then confirmed, a later refusal with its reason and dismiss, a
// write confirmed in time, clear(), sign-out/account switch and
// ConnectionStatus starting online.
//
// `utils/streams.dart` already has its edge tests (streams_test.dart and
// streams_resubscribing_test.dart: the 1-2-4-8-16-30 s cap, retry after an
// error, wake opening at once, cancel), so that half is skipped.

void main() {
  test('two waiting, one refused: the other stays waiting', () {
    final PendingWrites pending = PendingWrites();
    final int a = pending.add('Mingming · Anti-rabies record');
    final int b = pending.add('Bantay · new pet');
    expect(a, isNot(b));
    pending.fail(a, 'permission-denied');
    expect(pending.waitingCount, 1);
    expect(pending.waiting.single.label, 'Bantay · new pet');
    expect(pending.failed.single.id, a);
    expect(pending.failed.single.reason, contains('It was undone'));
  });

  test('dismissing one sync error keeps the other', () {
    final PendingWrites pending = PendingWrites();
    final int a = pending.add('Mingming · record');
    final int b = pending.add('Bantay · record');
    pending
      ..fail(a, 'permission-denied')
      ..fail(b, 'unavailable');
    expect(pending.failed, hasLength(2));
    pending.dismiss(a);
    expect(pending.failed.single.id, b);
    expect(pending.failed.single.reason, "It couldn't be saved. Please try again.");
  });

  test('failing the same write twice keeps one item, with the last code', () {
    final PendingWrites pending = PendingWrites();
    final int id = pending.add('Mingming · record');
    pending.fail(id, 'permission-denied');
    pending.fail(id, 'unavailable');
    expect(pending.failed, hasLength(1));
    expect(pending.failed.single.id, id);
    expect(pending.failed.single.reason, isNot(contains('undone')));
  });

  test('done or fail on an unknown id changes nothing', () {
    final PendingWrites pending = PendingWrites();
    pending.add('Mingming · record');
    pending
      ..done(999)
      ..fail(999, 'permission-denied')
      ..dismiss(999);
    expect(pending.waitingCount, 1);
    expect(pending.failed, isEmpty);
  });

  test('waiting and failed split the list: the counts add up', () {
    final PendingWrites pending = PendingWrites();
    for (int i = 0; i < 4; i++) {
      pending.add('Write $i');
    }
    for (final PendingWrite w in pending.waiting.take(2).toList()) {
      pending.fail(w.id, 'permission-denied');
    }
    expect(pending.waiting, hasLength(2));
    expect(pending.failed, hasLength(2));
    expect(pending.waitingCount + pending.failed.length, 4);
    expect(
      pending.waiting.every((w) => !w.failed),
      isTrue,
    );
  });

  test('a waiting write has no reason text', () {
    const PendingWrite w = PendingWrite(id: 1, label: 'x');
    expect(w.failed, isFalse);
    expect(w.reason, isEmpty);
    expect(w.failedCode, isNull);
  });

  test('clearing an empty list does not notify', () {
    final PendingWrites pending = PendingWrites();
    int notes = 0;
    pending.addListener(() => notes++);
    pending.clear();
    expect(notes, 0);
    pending.add('x');
    pending.clear();
    expect(notes, 2, reason: 'add + clear');
  });

  test('done removes only its own write', () {
    final PendingWrites pending = PendingWrites();
    final int a = pending.add('A');
    pending.add('B');
    pending.done(a);
    expect(pending.waiting.single.label, 'B');
  });
}
