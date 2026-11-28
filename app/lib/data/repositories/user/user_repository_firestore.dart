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
import 'package:furkeeper/utils/profile_fields.dart';
import 'package:furkeeper/utils/result.dart';
import 'package:furkeeper/utils/text_limits.dart';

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

  /// How long [setBuddy] and the other settings/profile writes wait for the
  /// server before trusting the queue (5 s; tests may change it).
  final Duration buddyWait;

  /// A small write that's fine to queue offline: waits [buddyWait] for the
  /// server, then trusts the queue (the cache already shows it).
  Future<Result<void>> _queued(Future<void> write) async {
    try {
      await write.timeout(buddyWait);
      return const Result.ok(null);
    } on TimeoutException {
      write.ignore();
      return const Result.ok(null);
    } on ServiceException catch (error) {
      return Result.error(authExceptionFor(error));
    }
  }

  @override
  Future<Result<void>> setBuddy({
    required String uid,
    required String buddy,
  }) async {
    if (buddy != BuddyChoice.mochi && buddy != BuddyChoice.none) {
      return const Result.error(AuthException(AuthError.unknown));
    }
    // Offline: Firestore keeps it queued and the cache already shows it.
    return _queued(
      _service.updateUser(uid, {'${UserFields.settings}.buddy': buddy}),
    );
  }

  @override
  Future<Result<void>> updateProfile({
    required String uid,
    required String name,
    String? phone,
    String? city,
  }) {
    final String fittedName = fitUtf16(
      name.trim(),
      maxProfileNameLength,
    ).trim();
    final String? fittedPhone = normalizedPhone(phone);
    if (fittedName.isEmpty ||
        (fittedPhone != null && !phonePattern.hasMatch(fittedPhone))) {
      return Future.value(
        const Result.error(AuthException(AuthError.invalidProfile)),
      );
    }
    final String? fittedCity = normalizedCity(city);
    return _queued(
      _service.updateUser(
        uid,
        {
          UserFields.name: fittedName,
          UserFields.phone: ?fittedPhone,
          UserFields.city: ?fittedCity,
        },
        remove: {
          if (fittedPhone == null) UserFields.phone,
          if (fittedCity == null) UserFields.city,
        },
      ),
    );
  }

  @override
  Future<Result<void>> setReminderTimes({
    required String uid,
    String? remindAt,
    String? quietFrom,
    String? quietTo,
  }) {
    final Map<String, String> times = {
      SettingsFields.remindAt: ?remindAt,
      SettingsFields.quietFrom: ?quietFrom,
      SettingsFields.quietTo: ?quietTo,
    };
    if (times.values.any((String t) => !settingsTimePattern.hasMatch(t))) {
      return Future.value(
        const Result.error(AuthException(AuthError.invalidProfile)),
      );
    }
    if (times.isEmpty) return Future.value(const Result.ok(null));
    return _queued(
      _service.updateUser(uid, {
        for (final MapEntry<String, String> e in times.entries)
          '${UserFields.settings}.${e.key}': e.value,
      }),
    );
  }

  @override
  Future<Result<void>> setOptionalConsent({
    required String uid,
    required OptionalConsent consent,
    required bool value,
  }) => _queued(
    _service.setOptionalConsent(uid: uid, key: consent.wire, value: value),
  );

  @override
  Future<Result<void>> requestDeletion(String uid) => timedAccountAction(
    'requestDeletion',
    actionLimit,
    (Deadline deadline) async {
      try {
        await deadline.run(_service.setDeletionRequested(uid, requested: true));
        return const Result.ok(null);
      } on ServiceException catch (error) {
        return Result.error(
          AuthException(switch (error.code) {
            'unavailable' => AuthError.needsOnline,
            // Rules: the sign-in is older than 5 minutes.
            'permission-denied' => AuthError.needsRecentLogin,
            _ => AuthError.unknown,
          }),
        );
      }
    },
  );

  @override
  Future<Result<void>> cancelDeletion(String uid) =>
      _queued(_service.setDeletionRequested(uid, requested: false));

  @override
  Future<Result<void>> syncEmail({
    required String uid,
    required String email,
  }) => _queued(_service.updateUser(uid, {UserFields.email: email}));

  @override
  Future<DateTime?> consentAcceptedAt({
    required String uid,
    required String version,
  }) => _service.consentAcceptedAt(uid, version);
}
