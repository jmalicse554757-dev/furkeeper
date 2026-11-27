import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/app/config/policy.dart';
import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/data/repositories/onboarding/onboarding_repository.dart';
import 'package:furkeeper/data/repositories/user/user_repository.dart';
import 'package:furkeeper/data/services/service_exception.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/utils/result.dart';

/// App-wide session: the signed-in user, their profile and the onboarding
/// flag, turned into one [status] for the router and the Splash.
class SessionViewModel extends ChangeNotifier implements SessionState {
  SessionViewModel({
    required this._authRepository,
    required this._userRepository,
    required this._onboardingRepository,
    Duration onboardingReadTimeout = defaultOnboardingReadTimeout,
    this.startupCheckTimeout = defaultStartupCheckTimeout,
    this.logTransitions = false,
  }) {
    _authSub = _authRepository.watchUser().listen(
      _onUser,
      onError: _onAuthError,
    );
    _onboardingSub = _onboardingRepository.watchOnboardingSeen().listen(
      _onOnboardingSeen,
      onError: (Object _) => _onOnboardingSeen(false),
    );
    // A stuck prefs plugin must not hold the app on Splash.
    _onboardingTimer = Timer(onboardingReadTimeout, () {
      if (_onboardingSeen == null) _onOnboardingSeen(false);
    });
  }

  static const Duration defaultOnboardingReadTimeout = Duration(
    milliseconds: 1200,
  );

  /// The startup account check never holds the Splash longer than this.
  static const Duration defaultStartupCheckTimeout = Duration(seconds: 3);

  final Duration startupCheckTimeout;

  /// Debug builds print each status change (names only, never user data).
  final bool logTransitions;

  final AuthRepository _authRepository;
  final UserRepository _userRepository;
  final OnboardingRepository _onboardingRepository;

  StreamSubscription<AppUser?>? _authSub;
  StreamSubscription<ProfileState>? _profileSub;
  StreamSubscription<bool>? _onboardingSub;
  Timer? _onboardingTimer;
  bool _disposed = false;

  bool _authKnown = false;
  AppUser? _user;
  ProfileState _profile = const ProfileLoading();
  bool? _onboardingSeen;
  String? _lastError;

  /// The first user seen at startup is checked once with the server.
  bool _startupUserSeen = false;
  bool _checkingStartupUser = false;
  SessionStatus? _loggedStatus;

  AppUser? get user => _user;

  UserProfile? get profile => switch (_profile) {
    ProfilePresent(:final profile) => profile,
    _ => null,
  };

  @override
  bool get hasProfile => profile != null;

  @override
  int? get petCount => profile?.petCount;

  @override
  String? get profileName => profile?.name;

  @override
  UserSettings? get settings => profile?.settings;

  /// BR-04: checked before sharing a PDF or downloading data (Week 8).
  bool get emailVerified => _user?.emailVerified ?? false;

  /// The last profile stream error code (for example `permission-denied`),
  /// for the offline screen in M11. Never personal data.
  String? get lastError => _lastError;

  @override
  bool get onboardingSeen => _onboardingSeen ?? false;

  @override
  SessionStatus get status {
    if (!_authKnown || _onboardingSeen == null) return SessionStatus.loading;
    if (_user == null) return SessionStatus.signedOut;
    if (_checkingStartupUser) return SessionStatus.loading;
    return switch (_profile) {
      ProfileLoading() => SessionStatus.loading,
      ProfileMissing() => SessionStatus.needsConsent,
      ProfilePresent(:final profile) =>
        profile.policyVersion == currentPolicyVersion
            ? SessionStatus.ready
            : SessionStatus.needsConsent, // BR-05
    };
  }

  /// Refreshes the user, for example after email verification (BR-04).
  Future<Result<AppUser?>> reloadUser() async {
    final Result<AppUser?> result = await _authRepository.reloadUser();
    if (result case Ok(:final value)) _onUser(value);
    return result;
  }

  void _onUser(AppUser? user) {
    final bool newUser = user?.uid != _user?.uid;
    _user = user;
    _authKnown = true;
    if (!_startupUserSeen) {
      _startupUserSeen = true;
      // A user remembered from last time may have been deleted or disabled
      // since (the SDK only notices at the next token refresh). Fresh
      // sign-ins later in the session don't need this.
      if (user != null) unawaited(_checkStartupUser());
    }
    if (newUser) {
      _profileSub?.cancel();
      _profileSub = null;
      _profile = const ProfileLoading();
      _lastError = null;
      if (user != null) {
        _profileSub = _userRepository
            .watchProfile(user.uid)
            .listen(_onProfile, onError: _onProfileError);
      }
    }
    _notify();
  }

  /// One reload at startup (Splash waits, at most [startupCheckTimeout]).
  /// A deleted, disabled or expired account is signed out by the repository
  /// (→ Log in). Offline or any other error changes nothing.
  Future<void> _checkStartupUser() async {
    _checkingStartupUser = true;
    final Timer limit = Timer(startupCheckTimeout, _endStartupCheck);
    final Result<AppUser?> result = await _authRepository.reloadUser();
    limit.cancel();
    switch (result) {
      case Ok(:final value?):
        _user = value; // fresh emailVerified (BR-04)
      case Error(error: AuthException(error: AuthError.accountGone)):
        // Signed out by the repository. Drop the user now, so the old
        // profile can't read as "ready" before the auth stream catches up.
        _onUser(null);
      default:
        break; // offline or other errors change nothing
    }
    _endStartupCheck();
  }

  void _endStartupCheck() {
    if (!_checkingStartupUser) return;
    _checkingStartupUser = false;
    _notify();
  }

  void _onProfile(ProfileState state) {
    _profile = state;
    _lastError = null;
    _notify();
  }

  // An error never means "no profile": that could ask for a second consent.
  // Keep what we had (loading stays loading) and remember the code.
  void _onProfileError(Object error) {
    _lastError = error is ServiceException ? error.code : 'unknown';
    debugPrint('Profile stream error: $_lastError');
    _notify();
  }

  void _onAuthError(Object error) {
    _lastError = error is ServiceException ? error.code : 'unknown';
    debugPrint('Auth stream error: $_lastError');
    _notify();
  }

  void _onOnboardingSeen(bool seen) {
    _onboardingTimer?.cancel();
    _onboardingSeen = seen || (_onboardingSeen ?? false);
    _notify();
  }

  void _notify() {
    if (_disposed) return;
    if (logTransitions) {
      final SessionStatus now = status;
      if (now != _loggedStatus) {
        // Status names only: never names, emails or ids (15.7).
        debugPrint('Session: ${_loggedStatus?.name ?? 'start'} → ${now.name}');
        _loggedStatus = now;
      }
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _authSub?.cancel();
    _profileSub?.cancel();
    _onboardingSub?.cancel();
    _onboardingTimer?.cancel();
    super.dispose();
  }
}
