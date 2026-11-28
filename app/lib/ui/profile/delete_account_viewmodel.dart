import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/repositories/account/account_repository.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/sync/connection_status.dart';
import 'package:furkeeper/ui/core/session/account_notices.dart';
import 'package:furkeeper/ui/profile/relogin_viewmodel.dart';
import 'package:furkeeper/utils/command.dart';
import 'package:furkeeper/utils/result.dart';

/// Delete account (25), BR-36. The "I understand" tick is required; the
/// request is online only; on success the session signs out and Welcome /
/// Log in shows [AccountNotice.deletionScheduled]. Screen 25 builds only
/// from this class (Codex C12).
class DeleteAccountViewModel extends ChangeNotifier {
  DeleteAccountViewModel({
    required this._account,
    required this._connection,
    required this._notices,
  }) {
    delete = Command0<void>(_delete)..addListener(notifyListeners);
    _connection.addListener(notifyListeners);
  }

  final AccountRepository _account;
  final ConnectionStatus _connection;
  final AccountNotices _notices;

  bool _understood = false;

  /// "Delete my account": re-login within 5 min first (on
  /// `needsRelogin(delete.result)` open the sheet, then run it again).
  late final Command0<void> delete;

  /// The "I understand this deletes all my pets' records" tick.
  bool get understood => _understood;

  void setUnderstood(bool value) {
    _understood = value;
    notifyListeners();
  }

  /// Offline: the button stays gray with "You need to be online for this."
  bool get online => _connection.online;

  /// Red and tappable only with the tick, online, and not running.
  bool get canDelete => _understood && online && !delete.running;

  bool get busy => delete.running;

  /// The last failed attempt's message, or null.
  String? get error => !online && !delete.running
      ? AuthError.needsOnline.message
      : messageFor(delete.result);

  Future<Result<void>> _delete() async {
    if (!_understood) {
      // Never without the tick (BR-36), even if the button was reached.
      return const Result.error(AuthException(AuthError.invalidProfile));
    }
    if (!_connection.online) {
      return const Result.error(AuthException(AuthError.needsOnline));
    }
    // Set first: the sign-out closes this screen before we could.
    _notices.show(AccountNotice.deletionScheduled);
    final Result<void> result = await _account.deleteAccount();
    if (result is Error<void>) {
      _notices.withdraw(AccountNotice.deletionScheduled);
    }
    return result;
  }

  @override
  void dispose() {
    _connection.removeListener(notifyListeners);
    delete.dispose();
    super.dispose();
  }
}
