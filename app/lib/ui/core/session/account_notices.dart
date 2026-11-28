import 'package:flutter/foundation.dart';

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
}

/// App-wide holder for the next [AccountNotice] (provided at the app
/// root). A screen that can show it listens and calls [take].
class AccountNotices extends ChangeNotifier {
  AccountNotice? _pending;

  /// The notice waiting to be shown, if any.
  AccountNotice? get pending => _pending;

  void show(AccountNotice notice) {
    _pending = notice;
    notifyListeners();
  }

  /// Returns the waiting notice and clears it (shown once).
  AccountNotice? take() {
    final AccountNotice? notice = _pending;
    if (notice == null) return null;
    _pending = null;
    notifyListeners();
    return notice;
  }

  /// Drops [notice] if it is the one waiting (an action that set it early
  /// failed).
  void withdraw(AccountNotice notice) {
    if (_pending != notice) return;
    _pending = null;
    notifyListeners();
  }
}
