import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/repositories/offline_write.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/sync/pending_writes.dart';
import 'package:furkeeper/data/services/service_exception.dart';
import 'package:furkeeper/utils/result.dart';

// M11 edge cases for the offline-first write (BR-38): what happens when the
// phone does not have it either, when the label is missing, and what the log
// and the sync error may contain.
//
// Already covered by pending_writes_test.dart, not repeated here: saved on the
// phone then confirmed, a later refusal becoming a sync error, dismiss, and
// a write confirmed before the deadline.

Future<Result<bool>> _write({
  required Future<void> commit,
  Future<bool> Function()? pendingLocally,
  PendingWrites? pendingWrites,
  String? display = 'Mingming · Anti-rabies record',
  List<String>? logs,
  Future<void> Function()? onFailure,
  String label = 'Record add',
}) => offlineFirstWrite<bool>(
  label: label,
  commit: commit,
  pendingLocally: pendingLocally ?? () async => true,
  value: (bool pendingSync) => pendingSync,
  pendingAfter: const Duration(milliseconds: 10),
  log: (String m) => logs?.add(m),
  onFailure: onFailure,
  pendingWrites: pendingWrites,
  display: display,
);

void main() {
  test('not saved on the phone and no server answer → timeout', () async {
    final PendingWrites pending = PendingWrites();
    final List<String> logs = [];
    int failures = 0;
    final Result<bool> r = await _write(
      commit: Completer<void>().future,
      pendingLocally: () async => false,
      pendingWrites: pending,
      logs: logs,
      onFailure: () async => failures++,
    );
    expect(((r as Error<bool>).error as PetException).error, PetError.timeout);
    expect(pending.waiting, isEmpty, reason: 'nothing is waiting to sync');
    expect(logs.single, 'Record add timed out');
    expect(failures, 1);
  });

  test('pendingLocally that throws counts as not saved → timeout', () async {
    final Result<bool> r = await _write(
      commit: Completer<void>().future,
      pendingLocally: () async => throw StateError('no cache'),
    );
    expect(((r as Error<bool>).error as PetException).error, PetError.timeout);
  });

  test('a pending write runs onFailure only if the server then refuses', () async {
    final PendingWrites pending = PendingWrites();
    final Completer<void> server = Completer<void>();
    int failures = 0;
    final Result<bool> r = await _write(
      commit: server.future,
      pendingWrites: pending,
      onFailure: () async => failures++,
    );
    expect((r as Ok<bool>).value, isTrue);
    expect(failures, 0);
    server.completeError(
      const ServiceException(ServiceSource.firestore, 'permission-denied'),
    );
    await Future<void>.delayed(Duration.zero);
    expect(failures, 1);
  });

  test('a later refusal logs the action and code, never the label', () async {
    final PendingWrites pending = PendingWrites();
    final List<String> logs = [];
    final Completer<void> server = Completer<void>();
    await _write(commit: server.future, pendingWrites: pending, logs: logs);
    server.completeError(
      const ServiceException(ServiceSource.firestore, 'permission-denied'),
    );
    await Future<void>.delayed(Duration.zero);
    expect(logs.single, contains('Record add failed after it was saved'));
    expect(logs.single, contains('permission-denied'));
    expect(logs.join(), isNot(contains('Mingming')));
    expect(logs.join(), isNot(contains('Anti-rabies')));
  });

  test('no display label → nothing is added to the list', () async {
    final PendingWrites pending = PendingWrites();
    final Result<bool> r = await _write(
      commit: Completer<void>().future,
      pendingWrites: pending,
      display: null,
    );
    expect((r as Ok<bool>).value, isTrue);
    expect(pending.waiting, isEmpty);
    expect(pending.failed, isEmpty);
  });

  test('no PendingWrites at all → still ok(true), no crash', () async {
    final Result<bool> r = await _write(commit: Completer<void>().future);
    expect((r as Ok<bool>).value, isTrue);
  });

  test('refused before the deadline: PetError.notAllowed, no entry', () async {
    final PendingWrites pending = PendingWrites();
    final Result<bool> r = await _write(
      commit: Future<void>.error(
        const ServiceException(ServiceSource.firestore, 'permission-denied'),
      ),
      pendingWrites: pending,
    );
    expect(((r as Error<bool>).error as PetException).error, PetError.notAllowed);
    expect(pending.waiting, isEmpty);
  });

  test('offline before the deadline: PetError.offline', () async {
    final Result<bool> r = await _write(
      commit: Future<void>.error(
        const ServiceException(ServiceSource.firestore, 'unavailable'),
      ),
    );
    expect(((r as Error<bool>).error as PetException).error, PetError.offline);
  });

  test('errorCode: a service code, or the error type for anything else', () {
    expect(
      errorCode(
        const ServiceException(ServiceSource.firestore, 'permission-denied'),
      ),
      'permission-denied',
    );
    expect(errorCode(StateError('x')), 'StateError');
    expect(errorCode('plain'), 'String');
  });
}
