import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/data/repositories/offline_write.dart';
import 'package:furkeeper/data/repositories/sync/pending_writes.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_firestore_mapping.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/services/pet_firestore_service.dart';
import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/data/services/service_exception.dart';
import 'package:furkeeper/utils/streams.dart';
import 'package:furkeeper/utils/deadline.dart';
import 'package:furkeeper/utils/result.dart';

class PetRepositoryFirestore implements PetRepository {
  PetRepositoryFirestore({
    required this._service,
    required this._photos,
    required this._auth,
    this._recordPhotos,
    this.pendingAfter = const Duration(seconds: 3),
    this.readLimit = accountActionLimit,
    this._pending,
    this._wake,
    void Function(String message)? log,
  }) : _log = log ?? _debugLog;

  /// M11: "waiting to sync" and sync errors (null in some tests).
  final PendingWrites? _pending;

  /// M11: fires when the phone is back online (failed streams retry).
  final Stream<void>? _wake;

  static void _debugLog(String message) => debugPrint(message);

  final PetFirestoreService _service;
  final PetPhotoService _photos;

  /// The pet's record photos go with it on delete (BR-09).
  final RecordPhotoService? _recordPhotos;

  /// Who is signed in (Decisions Log: repo-to-repo dependency).
  final AuthRepository _auth;

  /// Offline-first writes: when a write isn't confirmed after this long but
  /// the phone's cache has it, the action returns `pendingSync: true` and
  /// the write keeps going in the background.
  final Duration pendingAfter;

  /// Time budget for the records read before a delete.
  final Duration readLimit;

  /// Logs action names and error codes only: never names or notes (15.7).
  final void Function(String message) _log;

  /// The latest list per uid, for the 20-pet check (works offline).
  String? _latestUid;
  List<Pet> _latest = const [];

  /// When this phone added a pet, as a createdAt estimate until the server
  /// time arrives (the stream API returns pending server times as null).
  final Map<String, DateTime> _addedAt = {};

  String? get _uid => _auth.currentUser?.uid;

  @override
  Stream<PetsState> watchPets() {
    late final StreamController<PetsState> controller;
    StreamSubscription<AppUser?>? userSub;
    StreamSubscription<PetsSnapshot>? petsSub;
    String? uid;
    bool started = false;

    void follow(String? next) {
      if (started && next == uid) return;
      started = true;
      uid = next;
      // Stop the previous user's stream before anything else is emitted.
      petsSub?.cancel();
      petsSub = null;
      if (next == null) {
        controller.add(const PetsReady([]));
        return;
      }
      controller.add(const PetsLoading());
      // M11: back after an error (backoff, or at once when online again).
      petsSub = resubscribing(() => _service.watchPets(next), wake: _wake)
          .listen(
            (PetsSnapshot snapshot) {
              if (uid == next) controller.add(_ready(next, snapshot));
            },
            onError: (Object error, StackTrace stack) {
              if (uid != next) return;
              _log('Pet list read failed (${_code(error)})');
              controller.add(
                PetsFailed(
                  error is ServiceException
                      ? petExceptionFor(error)
                      : const PetException(PetError.unknown),
                ),
              );
            },
          );
    }

    controller = StreamController<PetsState>(
      onListen: () {
        userSub = _auth.watchUser().listen(
          (AppUser? user) => follow(user?.uid),
          onError: (Object error, StackTrace stack) => follow(null),
        );
      },
      onCancel: () async {
        await petsSub?.cancel();
        await userSub?.cancel();
      },
    );
    return controller.stream;
  }

  PetsReady _ready(String uid, PetsSnapshot snapshot) {
    final List<Pet> pets = [];
    for (final PetDoc doc in snapshot.docs) {
      Pet? pet = petFromMap(doc.id, doc.data);
      if (pet == null) {
        _log('Skipped an unreadable pet doc (${doc.id})');
        continue;
      }
      if (pet.createdAt == null) {
        final DateTime? estimate = _addedAt[doc.id];
        if (estimate != null) pet = pet.copyWith(createdAt: estimate);
      } else {
        _addedAt.remove(doc.id);
      }
      pets.add(pet);
    }
    pets.sort(comparePets);
    _latestUid = uid;
    _latest = List.unmodifiable(pets);
    return PetsReady(_latest, fromCache: snapshot.fromCache);
  }

  static String _code(Object error) => errorCode(error);

  /// See [offlineFirstWrite].
  Future<Result<PetWrite>> _write(
    String action,
    String petId,
    Future<void> commit,
    Future<bool> Function() pendingLocally, {
    Future<void> Function()? onFailure,
    required String display,
  }) => offlineFirstWrite(
    label: 'Pet $action',
    pendingWrites: _pending,
    display: display,
    commit: commit,
    pendingLocally: pendingLocally,
    value: (bool pending) => PetWrite(petId: petId, pendingSync: pending),
    pendingAfter: pendingAfter,
    log: _log,
    onFailure: onFailure,
  );

  /// Deletes the pet's photo file; a failure is only logged.
  Future<void> _deletePhoto(String petId) async {
    try {
      await _photos.delete(petId);
    } on Object {
      _log('Pet photo delete failed');
    }
  }

  @override
  Future<File?> photoFor(String petId) => _photos.fileFor(petId);

  @override
  Future<Result<PetWrite>> addPet(
    PetDraft draft, {
    PreparedPhoto? photo,
  }) async {
    final String? uid = _uid;
    if (uid == null) {
      return const Result.error(PetException(PetError.notSignedIn));
    }
    if (_latestUid == uid && _latest.length >= maxPets) {
      return const Result.error(PetException(PetError.limitReached));
    }
    // Order: new id → photo file → write (the file is named after the id).
    final String petId = _service.newPetId(uid);
    if (photo != null) {
      try {
        await _photos.save(petId, photo);
      } on Object {
        _log('Pet photo save failed');
        await _deletePhoto(petId);
        return const Result.error(PetException(PetError.photoFailed));
      }
    }
    _addedAt[petId] = DateTime.now();
    return _write(
      display: '${draft.name.trim()} · new pet',
      'add',
      petId,
      _service.addPet(uid: uid, petId: petId, pet: newPetToMap(draft)),
      () => _service.petPendingLocally(uid: uid, petId: petId),
      onFailure: () async {
        _addedAt.remove(petId);
        if (photo != null) await _deletePhoto(petId);
      },
    );
  }

  /// Applies Edit pet's photo change (after the write succeeded or is
  /// pending, or when only the photo changed).
  Future<Result<PetWrite>> _applyPhoto(
    PetWrite write,
    PhotoChange change,
  ) async {
    try {
      switch (change) {
        case PhotoKeep():
          break;
        case PhotoReplace(:final PreparedPhoto photo):
          await _photos.save(write.petId, photo);
        case PhotoRemove():
          await _photos.delete(write.petId);
      }
      return Result.ok(write);
    } on Object {
      _log('Pet photo change failed');
      return const Result.error(PetException(PetError.photoFailed));
    }
  }

  @override
  Future<Result<PetWrite>> updatePet(
    Pet pet,
    PetDraft draft, {
    PhotoChange photo = const PhotoKeep(),
  }) async {
    final String? uid = _uid;
    if (uid == null) {
      return const Result.error(PetException(PetError.notSignedIn));
    }
    if (pet.passedAway) {
      return const Result.error(PetException(PetError.passedAway));
    }
    final changes = petChangesToMap(pet, draft);
    if (changes.set.isEmpty && changes.remove.isEmpty) {
      // Only the photo (or nothing) changed: no Firestore write.
      return _applyPhoto(PetWrite(petId: pet.id), photo);
    }
    final Result<PetWrite> result = await _write(
      display: '${pet.name} · pet details',
      'update',
      pet.id,
      _service.updatePet(
        uid: uid,
        petId: pet.id,
        set: changes.set,
        remove: changes.remove,
      ),
      () => _service.petPendingLocally(uid: uid, petId: pet.id),
    );
    return switch (result) {
      Ok(:final PetWrite value) => _applyPhoto(value, photo),
      Error() => result,
    };
  }

  Future<Result<PetWrite>> _setPassedAway(Pet pet, bool passedAway) async {
    final String? uid = _uid;
    if (uid == null) {
      return const Result.error(PetException(PetError.notSignedIn));
    }
    if (pet.passedAway == passedAway) {
      return Result.ok(PetWrite(petId: pet.id));
    }
    return _write(
      display:
          '${pet.name} · ${passedAway ? 'moved to memorial' : 'back from memorial'}',
      passedAway ? 'markPassedAway' : 'undoPassedAway',
      pet.id,
      _service.setPassedAway(uid: uid, petId: pet.id, passedAway: passedAway),
      () => _service.petPendingLocally(uid: uid, petId: pet.id),
    );
  }

  @override
  Future<Result<PetWrite>> markPassedAway(Pet pet) => _setPassedAway(pet, true);

  @override
  Future<Result<PetWrite>> undoPassedAway(Pet pet) =>
      _setPassedAway(pet, false);

  @override
  Future<Result<PetWrite>> deletePet(Pet pet) async {
    final String? uid = _uid;
    if (uid == null) {
      return const Result.error(PetException(PetError.notSignedIn));
    }
    final List<String> recordIds;
    final Deadline readDeadline = Deadline(readLimit);
    try {
      recordIds = await readDeadline.run(
        _service.recordIds(uid: uid, petId: pet.id),
      );
    } on TimeoutException {
      _log('Pet delete timed out reading records');
      return const Result.error(PetException(PetError.timeout));
    } on ServiceException catch (error) {
      _log('Pet delete failed reading records (${error.code})');
      return Result.error(petExceptionFor(error));
    } finally {
      readDeadline.cancel();
    }
    // Reminders: ReminderRepository re-plans when the pet leaves the
    // stream (BR-19), so nothing to cancel here.
    final Result<PetWrite> result = await _write(
      display: '${pet.name} · delete pet',
      'delete',
      pet.id,
      _service.deletePet(uid: uid, petId: pet.id, recordIds: recordIds),
      () => _service.counterPendingLocally(uid),
    );
    // The photo goes once the pet is gone (or going) from Firestore.
    if (result is Ok<PetWrite>) {
      await _deletePhoto(pet.id);
      try {
        await _recordPhotos?.deletePetRecordPhotos(pet.id);
      } on Object {
        _log('Record photos delete failed');
      }
    }
    return result;
  }
}
