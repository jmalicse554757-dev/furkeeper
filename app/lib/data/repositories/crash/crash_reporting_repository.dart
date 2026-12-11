import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/data/repositories/user/user_repository.dart';
import 'package:furkeeper/data/services/crash_reporting_service.dart';

/// F2: crash reports only with the user's consent (`settings.crash`, off at
/// sign-up, switched on Privacy & data). Follows the signed-in user's
/// settings: on only while their loaded profile says so; signed out, no
/// profile, or crash off → off. Off by default (also in the manifest), so
/// nothing is sent before the profile is known.
class CrashReportingRepository {
  CrashReportingRepository({
    required this._auth,
    required this._users,
    required this._service,
  });

  final AuthRepository _auth;
  final UserRepository _users;
  final CrashReportingService _service;

  StreamSubscription<AppUser?>? _userSub;
  StreamSubscription<ProfileState>? _profileSub;
  String? _uid;
  bool? _enabled;

  /// True while crash reports may be sent.
  bool get enabled => _enabled ?? false;

  /// [installErrorHandlers]: the app's Flutter and platform error handlers
  /// pass errors on while [enabled] (tests leave the global handlers alone).
  void start({bool installErrorHandlers = true}) {
    if (installErrorHandlers) {
      final FlutterExceptionHandler? previous = FlutterError.onError;
      FlutterError.onError = (FlutterErrorDetails details) {
        previous?.call(details);
        recordFlutterError(details);
      };
      final bool Function(Object, StackTrace)? previousPlatform =
          PlatformDispatcher.instance.onError;
      PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
        recordError(error, stack);
        // Let any handler that was already set decide; if there was none,
        // return false so the default handler still prints it.
        return previousPlatform?.call(error, stack) ?? false;
      };
    }
    _userSub = _auth.watchUser().listen(
      (AppUser? user) => _follow(user?.uid),
      onError: (Object _) => _follow(null),
    );
  }

  /// Sent only while [enabled].
  void recordFlutterError(FlutterErrorDetails details) {
    if (enabled) unawaited(_service.recordFlutterError(details));
  }

  /// Sent only while [enabled].
  void recordError(Object error, StackTrace stack) {
    if (enabled) unawaited(_service.recordError(error, stack));
  }

  /// A caught error a repository recovered from, recorded as non-fatal.
  /// Sent only while [enabled]. Pass a PII-free error (type and operation,
  /// never names, emails or record text); the user's data is never sent.
  void recordNonFatal(Object error, StackTrace stack) {
    if (enabled) unawaited(_service.recordNonFatalError(error, stack));
  }

  void _follow(String? uid) {
    if (uid == _uid && (uid == null || _profileSub != null)) {
      if (uid == null) _set(false);
      return;
    }
    final String? previousUid = _uid;
    if (previousUid != null && uid != null && previousUid != uid) {
      // A new account's consent is unknown until its profile arrives. Stop
      // collection before listening so the previous user's choice cannot
      // authorize reports for the new user.
      _set(false);
    }
    _uid = uid;
    _profileSub?.cancel();
    _profileSub = null;
    if (uid == null) {
      _set(false);
      return;
    }
    _profileSub = _users.watchProfile(uid).listen((ProfileState state) {
      switch (state) {
        case ProfilePresent(:final profile):
          _set(profile.settings.crash);
        case ProfileMissing():
          _set(false);
        case ProfileLoading():
          break; // keep what we have until the profile is known
      }
    });
  }

  void _set(bool on) {
    if (_enabled == on) return;
    _enabled = on;
    unawaited(_service.setEnabled(on).catchError((Object _) {}));
  }

  void dispose() {
    _userSub?.cancel();
    _profileSub?.cancel();
  }
}
