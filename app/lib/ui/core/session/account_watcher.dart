import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/repositories/account/account_repository.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/data/repositories/device/device_repository.dart';
import 'package:furkeeper/data/repositories/user/user_repository.dart';
import 'package:furkeeper/ui/core/session/account_notices.dart';
import 'package:furkeeper/utils/result.dart';

/// M10 account upkeep for the signed-in user, for the whole app run
/// (created at the app root):
/// - BR-06: a real sign-in registers this phone (and may sign out the
///   oldest device); an existing session only checks in; a phone that gets
///   revoked signs itself out;
/// - BR-36: a sign-in during the 30-day grace period cancels the deletion;
/// - after a verify-and-change link, the new email is copied into the
///   profile.
/// Each step shows its [AccountNotice] once. Logs codes only (15.7).
class AccountWatcher {
  AccountWatcher({
    required this._auth,
    required this._users,
    required this._devices,
    required this._account,
    required this._notices,
    void Function(String message)? log,
  }) : _log = log ?? debugPrint {
    _authSub = _auth.watchUser().listen(_onUser, onError: (Object _) {});
  }

  final AuthRepository _auth;
  final UserRepository _users;
  final DeviceRepository _devices;
  final AccountRepository _account;
  final AccountNotices _notices;
  final void Function(String message) _log;

  StreamSubscription<AppUser?>? _authSub;
  StreamSubscription<ProfileState>? _profileSub;
  StreamSubscription<bool>? _revokedSub;

  /// False until the first auth event: a user in it was remembered from
  /// last time (app start), any later one is a real sign-in.
  bool _authSeen = false;
  String? _uid;
  String? _authEmail;
  bool _freshSignIn = false;
  bool _devicesDone = false;
  bool _deletionChecked = false;
  bool _syncingEmail = false;
  UserProfile? _profile;

  /// Completes when the current user's device step has run (tests).
  @visibleForTesting
  Future<void> get idle => _idle?.future ?? Future.value();
  Completer<void>? _idle;

  void _onUser(AppUser? user) {
    final bool startup = !_authSeen;
    _authSeen = true;
    _authEmail = user?.email;
    if (user?.uid == _uid) {
      // Same user, e.g. after a reload: the email may have changed.
      _maybeSyncEmail();
      return;
    }
    _stop();
    _uid = user?.uid;
    if (user == null) return;
    _freshSignIn = !startup;
    _idle = Completer<void>();
    _profileSub = _users.watchProfile(user.uid).listen(_onProfile);
  }

  void _onProfile(ProfileState state) {
    if (state is! ProfilePresent) return; // no profile yet (consent first)
    _profile = state.profile;
    if (!_deletionChecked) {
      _deletionChecked = true;
      if (state.profile.deletionRequestedAt != null) {
        unawaited(_cancelDeletion());
      }
    }
    _maybeSyncEmail();
    if (!_devicesDone) {
      _devicesDone = true;
      unawaited(_deviceStep());
    }
  }

  Future<void> _cancelDeletion() async {
    final String? uid = _uid;
    if (uid == null) return;
    final Result<void> r = await _users.cancelDeletion(uid);
    if (r is Ok<void> && uid == _uid) {
      _notices.show(AccountNotice.deletionCancelled);
    } else if (r is Error<void>) {
      _log('Deletion cancel failed');
    }
  }

  void _maybeSyncEmail() {
    final String? uid = _uid;
    final String? email = _authEmail;
    final UserProfile? profile = _profile;
    if (uid == null || email == null || profile == null || _syncingEmail) {
      return;
    }
    if (profile.email.toLowerCase() == email.toLowerCase()) return;
    _syncingEmail = true;
    unawaited(() async {
      try {
        // The Rules compare with the token's email: get a fresh token.
        await _auth.refreshToken();
        final Result<void> r = await _users.syncEmail(uid: uid, email: email);
        if (r is Ok<void> && uid == _uid) {
          _notices.show(AccountNotice.emailChanged);
        }
      } finally {
        _syncingEmail = false;
      }
    }());
  }

  Future<void> _deviceStep() async {
    final String? uid = _uid;
    if (uid == null) return;
    try {
      if (_freshSignIn) {
        final Result<DeviceSignIn> r = await _devices.registerSignIn(uid);
        if (uid != _uid) return;
        switch (r) {
          case Ok(:final value):
            if (value.signedOutOldest) {
              _notices.show(AccountNotice.oldestDeviceSignedOut);
            }
          case Error():
            // Not registered (offline…): an old revoked flag must not sign
            // out this fresh sign-in, so don't watch it. Next sign-in again.
            _log('Device registration failed');
            return;
        }
      } else {
        await _devices.checkIn(uid);
        if (uid != _uid) return;
      }
      _revokedSub = _devices.watchRevoked(uid).listen((bool revoked) {
        if (revoked && uid == _uid) unawaited(_signOutRevoked());
      });
    } finally {
      if (!(_idle?.isCompleted ?? true)) _idle!.complete();
    }
  }

  Future<void> _signOutRevoked() async {
    _revokedSub?.cancel();
    _revokedSub = null;
    _notices.show(AccountNotice.revokedByNewDevice);
    final Result<void> r = await _account.signOut();
    if (r is Error<void>) _log('Sign-out after revoke failed');
  }

  void _stop() {
    _profileSub?.cancel();
    _revokedSub?.cancel();
    _profileSub = null;
    _revokedSub = null;
    _profile = null;
    _devicesDone = false;
    _deletionChecked = false;
    _syncingEmail = false;
    if (!(_idle?.isCompleted ?? true)) _idle!.complete();
  }

  void dispose() {
    _authSub?.cancel();
    _stop();
  }
}
