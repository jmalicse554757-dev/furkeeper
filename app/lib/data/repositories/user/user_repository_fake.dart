import 'dart:async';

import 'package:furkeeper/app/config/policy.dart';
import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/user/profile_name.dart';
import 'package:furkeeper/data/repositories/user/user_repository.dart';
import 'package:furkeeper/utils/result.dart';
import 'package:furkeeper/utils/streams.dart';

/// In-memory profiles, for widget tests and screens before 2E.
class UserRepositoryFake implements UserRepository {
  UserRepositoryFake({Map<String, UserProfile>? profiles})
    : _profiles = {...?profiles};

  final Map<String, UserProfile> _profiles;
  final StreamController<String> _changes = StreamController.broadcast();

  /// Set to make the next write fail with this error.
  AuthError? failNextWrite;

  UserProfile? profileOf(String uid) => _profiles[uid];

  /// Replaces [uid]'s profile (as if another phone changed it).
  void setProfile(String uid, UserProfile profile) {
    _profiles[uid] = profile;
    _changes.add(uid);
  }

  ProfileState _stateOf(String uid) {
    final UserProfile? profile = _profiles[uid];
    return profile == null ? const ProfileMissing() : ProfilePresent(profile);
  }

  @override
  Stream<ProfileState> watchProfile(String uid) => currentThenChanges(
    () => _stateOf(uid),
    _changes.stream.where((id) => id == uid).map(_stateOf),
  );

  Result<void>? _failure() {
    final AuthError? error = failNextWrite;
    if (error == null) return null;
    failNextWrite = null;
    return Result.error(AuthException(error));
  }

  @override
  Future<Result<void>> createProfileWithConsent({
    required String uid,
    required String name,
    required String email,
    required bool terms,
    required bool dataProcessing,
  }) async {
    if (!terms || !dataProcessing) {
      return const Result.error(AuthException(AuthError.missingConsent));
    }
    final Result<void>? failure = _failure();
    if (failure != null) return failure;

    _profiles[uid] = UserProfile(
      name: normalizeProfileName(name, email),
      email: email,
      createdAt: DateTime.now(),
      policyVersion: currentPolicyVersion,
      settings: const UserSettings(),
    );
    _changes.add(uid);
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> acceptPolicy({
    required String uid,
    required bool terms,
    required bool dataProcessing,
  }) async {
    if (!terms || !dataProcessing) {
      return const Result.error(AuthException(AuthError.missingConsent));
    }
    final UserProfile? current = _profiles[uid];
    if (current == null) {
      return const Result.error(AuthException(AuthError.profileNotLoaded));
    }
    // Same rule as the Firestore repository: never write it backwards.
    if (policyAccepted(current.policyVersion)) return const Result.ok(null);
    final Result<void>? failure = _failure();
    if (failure != null) return failure;

    _profiles[uid] = current.copyWith(policyVersion: currentPolicyVersion);
    _changes.add(uid);
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> setBuddy({
    required String uid,
    required String buddy,
  }) async {
    final UserProfile? current = _profiles[uid];
    if (current == null) {
      return const Result.error(AuthException(AuthError.profileNotLoaded));
    }
    final Result<void>? failure = _failure();
    if (failure != null) return failure;
    _profiles[uid] = current.copyWith(
      settings: current.settings.copyWith(buddy: buddy),
    );
    _changes.add(uid);
    return const Result.ok(null);
  }
}
