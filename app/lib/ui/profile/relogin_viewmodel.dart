import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/utils/command.dart';
import 'package:furkeeper/utils/result.dart';

/// True when [result] says the action needs the re-login sheet first
/// (15.4 #4: sign-in older than 5 minutes). The screen then opens the
/// sheet and, if it returns true, runs the same command again.
bool needsRelogin(Result<Object?>? result) => switch (result) {
  Error(error: AuthException(error: AuthError.needsRecentLogin)) => true,
  _ => false,
};

/// The message to show for a failed [result], or null (ok, still running,
/// a closed Google picker, or the re-login case the sheet handles).
String? messageFor(Result<Object?>? result) => switch (result) {
  Error(error: AuthException(error: AuthError.needsRecentLogin)) => null,
  Error(error: AuthException(:final error)) => error.message,
  Error() => AuthError.unknown.message,
  _ => null,
};

/// The re-login sheet (change email/password, Download my data, Delete
/// account). Email accounts type their password; Google-only accounts
/// continue with Google. Pop the sheet with true when [done].
class ReloginViewModel extends ChangeNotifier {
  ReloginViewModel({required this._auth}) {
    withPassword = Command1<void, String>(_withPassword)
      ..addListener(notifyListeners);
    withGoogle = Command0<void>(_withGoogle)..addListener(notifyListeners);
  }

  final AuthRepository _auth;

  /// Re-login with the account password (email accounts).
  late final Command1<void, String> withPassword;

  /// Re-login through the Google picker (Google-only accounts).
  late final Command0<void> withGoogle;

  bool _done = false;

  /// The account email (shown read-only in the sheet).
  String get email => _auth.currentUser?.email ?? '';

  /// Google-only: show only "Continue with Google", no password field.
  bool get googleOnly => _auth.currentUser?.googleOnly ?? false;

  /// True once the re-login worked: close the sheet with true.
  bool get done => _done;

  bool get busy => withPassword.running || withGoogle.running;

  /// The last error to show (wrong password, offline…), or null.
  String? get error => messageFor(withPassword.result ?? withGoogle.result);

  Future<Result<void>> _withPassword(String password) async {
    if (password.isEmpty) {
      return const Result.error(AuthException(AuthError.wrongCredentials));
    }
    return _finish(await _auth.reauthenticate(password: password));
  }

  Future<Result<void>> _withGoogle() async =>
      _finish(await _auth.reauthenticate());

  Result<void> _finish(Result<void> result) {
    if (result is Ok<void>) _done = true;
    return result;
  }

  @override
  void dispose() {
    withPassword.dispose();
    withGoogle.dispose();
    super.dispose();
  }
}
