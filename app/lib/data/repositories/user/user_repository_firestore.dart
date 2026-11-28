import 'dart:async';

import 'package:furkeeper/app/config/policy.dart';
import 'package:furkeeper/data/models/consent_choices.dart';
import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/user/profile_name.dart';
import 'package:furkeeper/data/repositories/user/user_firestore_mapping.dart';
import 'package:furkeeper/data/repositories/user/user_repository.dart';
import 'package:furkeeper/data/services/service_exception.dart';
import 'package:furkeeper/data/services/user_firestore_service.dart';
import 'package:furkeeper/utils/streams.dart';
import 'package:furkeeper/utils/buddy_mood.dart';
import 'package:furkeeper/utils/deadline.dart';
import 'package:furkeeper/utils/result.dart';

class UserRepositoryFirestore implements UserRepository {
  UserRepositoryFirestore({
    required this._service,
    this.actionLimit = accountActionLimit,
    this.buddyWait = const Duration(seconds: 5),
    this.wake,
  });

  /// M11: fires when the phone is back online (a failed stream retries).
  final Stream<void>? wake;

  final UserFirestoreService _service;

  /// Time budget for [acceptPolicy] (30 s; tests may change it). Sign-up's
  /// batch is timed by the auth repository that calls it.
  final Duration actionLimit;

  /// The latest profile seen per uid, for [acceptPolicy] (no extra read,
  /// works offline).
  final Map<String, UserProfile> _latest = {};

  @override
  Stream<ProfileState> watchProfile(String uid) {
    // M11: back after an error (backoff, or at once when online again).
    return resubscribing(() => _service.watchUser(uid), wake: wake).map((
      UserDocSnapshot snapshot,
    ) {
      final Map<String, Object?>? data = snapshot.data;
      if (data == null) {
        _latest.remove(uid);
        // Missing in the cache isn't proof: wait for the server (A5).
        return snapshot.fromCache
            ? const ProfileLoading()
            : const ProfileMissing();
      }
      final UserProfile profile = profileFromMap(data);
      _latest[uid] = profile;
      return ProfilePresent(profile);
    });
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
    // Privacy by default (RA 10173): optional consents start off.
    const ConsentChoices choices = ConsentChoices(
      terms: true,
      dataProcessing: true,
      crash: false,
      tips: false,
    );
    final UserSettings settings = UserSettings(
      crash: choices.crash,
      tips: choices.tips,
    );

    try {
      await _service.createUserWithConsent(
        uid: uid,
        version: currentPolicyVersion,
        user: newUserToMap(
          name: normalizeProfileName(name, email),
          email: email,
          policyVersion: currentPolicyVersion,
          settings: settings,
        ),
        consent: consentToMap(choices),
      );
      return const Result.ok(null);
    } on ServiceException catch (error) {
      return Result.error(authExceptionFor(error));
    }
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
    final UserProfile? current = _latest[uid];
    if (current == null) {
      return const Result.error(AuthException(AuthError.profileNotLoaded));
    }
    // Already on this version (its consent doc exists and can't be written
    // again, Rules: create only) or a newer one: never write it backwards.
    if (policyAccepted(current.policyVersion)) {
      return const Result.ok(null);
    }

    final ConsentChoices choices = ConsentChoices(
      terms: true,
      dataProcessing: true,
      crash: current.settings.crash,
      tips: current.settings.tips,
    );
    // On timeout Firestore keeps the write queued; the local cache already
    // shows the new version, so the session moves on and it syncs later.
    return timedAccountAction('acceptPolicy', actionLimit, (
      Deadline deadline,
    ) async {
      try {
        await deadline.run(
          _service.acceptPolicy(
            uid: uid,
            version: currentPolicyVersion,
            consent: consentToMap(choices),
            userUpdate: {UserFields.policyVersion: currentPolicyVersion},
          ),
        );
        return const Result.ok(null);
      } on ServiceException catch (error) {
        return Result.error(authExceptionFor(error));
      }
    });
  }

  /// How long [setBuddy] waits for the server before trusting the queue
  /// (5 s; tests may change it).
  final Duration buddyWait;

  @override
  Future<Result<void>> setBuddy({
    required String uid,
    required String buddy,
  }) async {
    if (buddy != BuddyChoice.mochi && buddy != BuddyChoice.none) {
      return const Result.error(AuthException(AuthError.unknown));
    }
    final Future<void> write = _service.updateUser(uid, {
      '${UserFields.settings}.buddy': buddy,
    });
    try {
      await write.timeout(buddyWait);
      return const Result.ok(null);
    } on TimeoutException {
      // Offline: Firestore keeps it queued and the cache already shows it.
      write.ignore();
      return const Result.ok(null);
    } on ServiceException catch (error) {
      return Result.error(authExceptionFor(error));
    }
  }
}
