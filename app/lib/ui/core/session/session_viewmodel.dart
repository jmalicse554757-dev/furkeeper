import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/app/config/policy.dart';
import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/user_profile.dart';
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

  AppUser? get user => _user;

  UserProfile? get profile => switch (_profile) {
    ProfilePresent(:final profile) => profile,
    _ => null,
  };

  @override
  bool get hasProfile => profile != null;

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
    return switch (_profile) {
      ProfileLoading() => SessionStatus.loading,
      ProfileMissing() => SessionStatus.needsConsent,
      ProfilePresent(:final profile) =>
        profile.policyVersion == kPolicyVersion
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
    if (!_disposed) notifyListeners();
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
