import 'package:flutter/foundation.dart';

import 'package:furkeeper/ui/core/session/session_state.dart';

/// One-time account messages that outlive the screen that caused them
/// (the screen closes when the session signs out or changes).
enum AccountNotice {
  /// Delete account (25) done; shown on Welcome / Log in.
  deletionScheduled(
    'Your account will be deleted in 30 days. Log in before then to keep it.',
  ),

  /// Signed in during the 30-day grace period (BR-36).
  deletionCancelled('Welcome back! Your account deletion was cancelled.'),

  /// Another phone signed in as the 4th device (BR-06).
  revokedByNewDevice('Signed out: your account was used on a 4th device.'),

  /// This phone was the 4th: the oldest one was signed out (BR-06).
  oldestDeviceSignedOut('We signed out your oldest device.'),

  /// "Sign out of all devices" done (15.4 #3).
  signedOutEverywhere(
    'Signed out of all devices. If you think someone else used your '
    'account, change your password after you log in.',
  ),

  /// The verify-and-change link was opened; the account email changed.
  emailChanged('Your email is updated.');

  const AccountNotice(this.message);

  final String message;

  /// Shown once the session is signed out (Welcome / Log in); the others
  /// once it is ready. So "deleted in 30 days" never flashes on Delete
  /// account before the sign-out has happened.
  bool get afterSignOut => switch (this) {
    deletionScheduled || revokedByNewDevice || signedOutEverywhere => true,
    deletionCancelled || oldestDeviceSignedOut || emailChanged => false,
  };
}

/// The first waiting notice if it may be shown in [status] now, else null.
AccountNotice? noticeToShow(AccountNotices notices, SessionStatus status) {
  final AccountNotice? notice = notices.pending;
  if (notice == null) return null;
  final bool ok = notice.afterSignOut
      ? status == SessionStatus.signedOut
      : status == SessionStatus.ready;
  return ok ? notice : null;
}

/// App-wide queue of [AccountNotice]s (provided at the app root). A screen
/// that can show one listens and calls [take]. Notices are shown in the
/// order they arrived, one after another; none is lost by a newer one.
class AccountNotices extends ChangeNotifier {
  final List<AccountNotice> _waiting = <AccountNotice>[];

  /// The first notice waiting to be shown, if any.
  AccountNotice? get pending => _waiting.isEmpty ? null : _waiting.first;

  /// Adds [notice] to the end of the queue. The same notice twice counts
  /// once.
  void show(AccountNotice notice) {
    if (_waiting.contains(notice)) return;
    _waiting.add(notice);
    notifyListeners();
  }

  /// Returns the first waiting notice and drops it (shown once).
  AccountNotice? take() {
    if (_waiting.isEmpty) return null;
    final AccountNotice notice = _waiting.removeAt(0);
    notifyListeners();
    return notice;
  }

  /// Drops [notice] if it is still waiting (an action that set it early
  /// failed).
  void withdraw(AccountNotice notice) {
    if (!_waiting.remove(notice)) return;
    notifyListeners();
  }
}
