import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/repositories/account/account_repository_fake.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/sync/connection_status.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/core/session/account_notices.dart';
import 'package:furkeeper/ui/profile/delete_account_viewmodel.dart';
import 'package:furkeeper/ui/profile/relogin_viewmodel.dart';

import '../../helpers/fake_connectivity.dart';

/// BR-36: tick required, online only, re-login, notice for Welcome.
void main() {
  late AuthRepositoryFake auth;
  late AccountRepositoryFake account;
  late AccountNotices notices;
  late FakeConnectivityService net;

  Future<DeleteAccountViewModel> make() async {
    auth = AuthRepositoryFake(
      users: UserRepositoryFake(),
      signedIn: const AppUser(uid: 'u1'),
    );
    account = AccountRepositoryFake(auth);
    notices = AccountNotices();
    net = FakeConnectivityService();
    final ConnectionStatus connection = ConnectionStatus(service: net);
    addTearDown(connection.dispose);
    await pumpEventQueue();
    final DeleteAccountViewModel vm = DeleteAccountViewModel(
      account: account,
      connection: connection,
      notices: notices,
    );
    addTearDown(vm.dispose);
    return vm;
  }

  test('without the tick: disabled, and nothing happens even if run', () async {
    final DeleteAccountViewModel vm = await make();
    expect(vm.canDelete, isFalse);
    await vm.delete.execute();
    expect(account.calls['deleteAccount'], isNull);
    expect(auth.currentUser, isNotNull);
  });

  test(
    'tick + online → enabled; delete signs out and leaves the notice',
    () async {
      final DeleteAccountViewModel vm = await make();
      vm.setUnderstood(true);
      expect(vm.canDelete, isTrue);
      await vm.delete.execute();
      expect(account.calls['deleteAccount'], 1);
      expect(auth.currentUser, isNull);
      expect(notices.pending, AccountNotice.deletionScheduled);
    },
  );

  test('offline: disabled with the online message; never sent', () async {
    final DeleteAccountViewModel vm = await make();
    vm.setUnderstood(true);
    net.set(false);
    await pumpEventQueue();
    expect(vm.online, isFalse);
    expect(vm.canDelete, isFalse);
    expect(vm.error, AuthError.needsOnline.message);
    await vm.delete.execute();
    expect(account.calls['deleteAccount'], isNull);
  });

  test('old sign-in: re-login case for the sheet; notice withdrawn', () async {
    final DeleteAccountViewModel vm = await make();
    vm.setUnderstood(true);
    auth.recentSignIn = false;
    await vm.delete.execute();
    expect(needsRelogin(vm.delete.result), isTrue);
    expect(vm.error, isNull);
    expect(notices.pending, isNull);
    expect(auth.currentUser, isNotNull);
  });

  test('a failed request shows its message; notice withdrawn', () async {
    final DeleteAccountViewModel vm = await make();
    vm.setUnderstood(true);
    account.failNext = AuthError.timeout;
    await vm.delete.execute();
    expect(vm.error, AuthError.timeout.message);
    expect(notices.pending, isNull);
  });
}
