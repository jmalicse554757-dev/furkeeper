import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/data/repositories/device/device_repository.dart';
import 'package:furkeeper/data/repositories/notification/notification_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/user/user_repository.dart';
import 'package:furkeeper/data/services/file_share_service.dart';
import 'package:furkeeper/data/services/local_prefs_service.dart';
import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/utils/result.dart';

/// Local prefs flag: clear the Firestore cache at the next app start,
/// before Firestore is used (Master Plan 15.7; set on every sign-out).
const String clearFirestoreCacheKey = 'firestore.clearCacheOnStart';

/// Local prefs that hold the signed-out user's data, removed on sign-out.
/// App flags (onboarding seen, explainers, tips, device id) stay.
const List<String> personalPrefsKeys = [
  NotificationRepositoryFirestore.readKey,
];

/// Account actions that span several repositories: Delete account (BR-36)
/// and sign-out with clean-up (15.7, BR-06).
abstract class AccountRepository {
  /// Delete account (25): sign-in in the last 5 minutes → deletion request
  /// (online only, never queued) → this account's pet, record, profile and
  /// cover photos deleted on this phone → sign out with clean-up.
  /// Errors (AuthException): accountGone, needsRecentLogin, needsOnline,
  /// timeout, unknown. Nothing is deleted when the request fails.
  Future<Result<void>> deleteAccount();

  /// Sign out with clean-up: removes this phone from the device list
  /// (BR-06), clears personal prefs and shared-file leftovers, signs out of
  /// Google + Firebase (reminders and "waiting to sync" clear themselves),
  /// and asks for the Firestore cache to be cleared at the next start.
  /// [allDevices] ("Sign out of all devices") first revokes every device;
  /// that needs to be online, and on failure nothing is signed out.
  Future<Result<void>> signOut({bool allDevices = false});
}

class AccountRepositoryImpl implements AccountRepository {
  AccountRepositoryImpl({
    required this._auth,
    required this._users,
    required this._devices,
    required this._pets,
    required this._petPhotos,
    required this._recordPhotos,
    required this._profilePhotos,
    required this._share,
    required this._prefs,
    this.petsWait = const Duration(seconds: 5),
    void Function(String message)? log,
  }) : _log = log ?? debugPrint;

  final AuthRepository _auth;
  final UserRepository _users;
  final DeviceRepository _devices;
  final PetRepository _pets;
  final PetPhotoService _petPhotos;
  final RecordPhotoService _recordPhotos;
  final ProfilePhotoService _profilePhotos;
  final FileShareService _share;
  final LocalPrefsService _prefs;

  /// How long Delete account waits for the pet list (to find the photos).
  final Duration petsWait;

  /// Step names and error codes only (15.7).
  final void Function(String message) _log;

  @override
  Future<Result<void>> deleteAccount() async {
    final String? uid = _auth.currentUser?.uid;
    if (uid == null) {
      return const Result.error(AuthException(AuthError.accountGone));
    }
    if (!await _auth.signedInRecently()) {
      return const Result.error(AuthException(AuthError.needsRecentLogin));
    }
    // Read the pet ids first: after the request the user is signed out.
    final List<String> petIds = await _petIds();
    final Result<void> requested = await _users.requestDeletion(uid);
    if (requested is Error<void>) return requested;

    await _deletePhotos(uid, petIds);
    final Result<void> signedOut = await signOut();
    // The request is saved either way; a failed sign-out is still shown.
    return signedOut;
  }

  Future<List<String>> _petIds() async {
    try {
      final PetsState state = await _pets
          .watchPets()
          .firstWhere((PetsState s) => s is PetsReady)
          .timeout(petsWait);
      return [for (final pet in (state as PetsReady).pets) pet.id];
    } on Object {
      _log('Delete account: pet list not loaded, pet photos kept');
      return const [];
    }
  }

  Future<void> _deletePhotos(String uid, List<String> petIds) async {
    Future<void> quietly(Future<void> Function() step) async {
      try {
        await step();
      } on Object {
        _log('Delete account: a photo could not be deleted');
      }
    }

    for (final String petId in petIds) {
      await quietly(() => _petPhotos.delete(petId));
      await quietly(() => _recordPhotos.deletePetRecordPhotos(petId));
    }
    for (final ProfilePhotoKind kind in ProfilePhotoKind.values) {
      await quietly(() => _profilePhotos.deleteProfilePhoto(uid, kind));
    }
  }

  @override
  Future<Result<void>> signOut({bool allDevices = false}) async {
    final String? uid = _auth.currentUser?.uid;
    if (uid != null) {
      if (allDevices) {
        final Result<void> revoked = await _devices.revokeAll(uid);
        if (revoked is Error<void>) return revoked;
      } else {
        await _devices.forgetThisDevice(uid);
      }
    }
    try {
      await _prefs.setBool(clearFirestoreCacheKey, true);
      for (final String key in personalPrefsKeys) {
        await _prefs.remove(key);
      }
    } on Object {
      _log('Sign-out: local prefs could not be cleared');
    }
    try {
      await _share.clearLeftovers();
    } on Object {
      _log('Sign-out: shared-file leftovers could not be cleared');
    }
    return _auth.signOut();
  }
}
