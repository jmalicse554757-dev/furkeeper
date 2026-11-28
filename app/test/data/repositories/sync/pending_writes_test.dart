import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/repositories/offline_write.dart';
import 'package:furkeeper/data/repositories/sync/connection_status.dart';
import 'package:furkeeper/data/repositories/sync/pending_writes.dart';
import 'package:furkeeper/data/services/service_exception.dart';
import 'package:furkeeper/utils/result.dart';

import '../../../helpers/fake_connectivity.dart';

Future<Result<bool>> _write(
  PendingWrites pending,
  Future<void> commit, {
  bool pendingLocally = true,
}) => offlineFirstWrite<bool>(
  label: 'Record add',
  commit: commit,
  pendingLocally: () async => pendingLocally,
  value: (bool p) => p,
  pendingAfter: const Duration(milliseconds: 10),
  log: (_) {},
  pendingWrites: pending,
  display: 'Mingming · Anti-rabies record',
);

void main() {
  group('BR-38: waiting to sync', () {
    test('saved on the phone → waiting; server confirms → gone', () async {
      final PendingWrites pending = PendingWrites();
      final Completer<void> server = Completer<void>();
      final Result<bool> r = await _write(pending, server.future);
      expect((r as Ok<bool>).value, isTrue); // pendingSync
      expect(pending.waiting.single.label, 'Mingming · Anti-rabies record');

      server.complete();
      await Future<void>.delayed(Duration.zero);
      expect(pending.waiting, isEmpty);
      expect(pending.failed, isEmpty);
    });

    test(
      'server refuses later → a sync error with its reason; dismiss',
      () async {
        final PendingWrites pending = PendingWrites();
        final Completer<void> server = Completer<void>();
        await _write(pending, server.future);
        server.completeError(
          const ServiceException(ServiceSource.firestore, 'permission-denied'),
        );
        await Future<void>.delayed(Duration.zero);
        expect(pending.waiting, isEmpty);
        final PendingWrite f = pending.failed.single;
        expect(f.reason, contains('It was undone'));
        pending.dismiss(f.id);
        expect(pending.failed, isEmpty);
      },
    );

    test(
      'confirmed in time → never listed; clear() empties the list',
      () async {
        final PendingWrites pending = PendingWrites();
        await _write(pending, Future<void>.value());
        expect(pending.waiting, isEmpty);
        pending.add('x');
        pending.clear();
        expect(pending.waiting, isEmpty);
      },
    );
  });

  test('sign-out clears waiting list and sync errors (RA 10173)', () async {
    final StreamController<AppUser?> users = StreamController<AppUser?>();
    final PendingWrites pending = PendingWrites(users: users.stream);
    users.add(const AppUser(uid: 'ana'));
    await Future<void>.delayed(Duration.zero);
    pending.add('Mingming · Anti-rabies record');
    pending.fail(pending.add('Bantay · new pet'), 'permission-denied');
    users.add(const AppUser(uid: 'ana')); // same user: nothing changes
    await Future<void>.delayed(Duration.zero);
    expect(pending.waiting, hasLength(1));

    users.add(null); // sign-out
    await Future<void>.delayed(Duration.zero);
    expect(pending.waiting, isEmpty);
    expect(pending.failed, isEmpty);

    pending.add('Muning · new pet');
    users.add(const AppUser(uid: 'ben')); // another account signs in
    await Future<void>.delayed(Duration.zero);
    expect(pending.waiting, isEmpty);
    pending.dispose();
    await users.close();
  });

  group('ConnectionStatus', () {
    test('starts online, follows the phone, tells when back online', () async {
      final FakeConnectivityService phone = FakeConnectivityService(
        online: false,
      );
      final ConnectionStatus s = ConnectionStatus(service: phone);
      expect(s.online, isTrue); // nothing flashes before the first check
      await Future<void>.delayed(Duration.zero);
      expect(s.online, isFalse);

      int back = 0;
      final StreamSubscription<void> sub = s.backOnline.listen((_) => back++);
      phone.set(true);
      await Future<void>.delayed(Duration.zero);
      expect(s.online, isTrue);
      expect(back, 1);
      await sub.cancel();
      s.dispose();
    });
  });
}
