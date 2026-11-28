import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/data/repositories/offline_write.dart';
import 'package:furkeeper/data/repositories/sync/pending_writes.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/record/record_firestore_mapping.dart';
import 'package:furkeeper/data/repositories/record/record_repository.dart';
import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/data/services/record_firestore_service.dart';
import 'package:furkeeper/data/services/service_exception.dart';
import 'package:furkeeper/utils/streams.dart';
import 'package:furkeeper/utils/result.dart';

class RecordRepositoryFirestore implements RecordRepository {
  RecordRepositoryFirestore({
    required this._service,
    required this._photos,
    required this._auth,
    this.pendingAfter = const Duration(seconds: 3),
    this._pending,
    this._wake,
    void Function(String message)? log,
  }) : _log = log ?? _debugLog;

  /// M11: "waiting to sync" and sync errors (null in some tests).
  final PendingWrites? _pending;

  /// M11: fires when the phone is back online (failed streams retry).
  final Stream<void>? _wake;

  static void _debugLog(String message) => debugPrint(message);

  final RecordFirestoreService _service;
  final RecordPhotoService _photos;
  final AuthRepository _auth;

  /// See [offlineFirstWrite].
  final Duration pendingAfter;

  /// Logs action names and error codes only: never titles or notes (15.7).
  final void Function(String message) _log;

  String? get _uid => _auth.currentUser?.uid;

  @override
  Stream<RecordsState> watchRecords(Set<String> petIds) {
    final Set<String> ids = Set.unmodifiable(petIds);
    late final StreamController<RecordsState> controller;
    StreamSubscription<AppUser?>? userSub;
    final Map<String, StreamSubscription<RecordsSnapshot>> subs = {};
    final Map<String, RecordsSnapshot> latest = {};
    String? uid;
    bool started = false;
    bool failed = false;

    void stopPets() {
      for (final StreamSubscription<RecordsSnapshot> sub in subs.values) {
        sub.cancel();
      }
      subs.clear();
      latest.clear();
    }

    void follow(String? next) {
      if (started && next == uid) return;
      started = true;
      uid = next;
      failed = false;
      stopPets();
      if (next == null || ids.isEmpty) {
        controller.add(const RecordsReady({}));
        return;
      }
      controller.add(const RecordsLoading());
      for (final String petId in ids) {
        // M11: back after an error (backoff, or at once when online again).
        subs[petId] =
            resubscribing(
              () => _service.watchRecords(next, petId),
              wake: _wake,
            ).listen(
              (RecordsSnapshot snapshot) {
                if (uid != next || failed) return;
                latest[petId] = snapshot;
                if (latest.length == ids.length) {
                  controller.add(_ready(latest));
                }
              },
              onError: (Object error, StackTrace stack) {
                if (uid != next || failed) return;
                failed = true;
                _log('Record list read failed (${errorCode(error)})');
                stopPets();
                controller.add(
                  RecordsFailed(
                    error is ServiceException
                        ? petExceptionFor(error)
                        : const PetException(PetError.unknown),
                  ),
                );
              },
            );
      }
    }

    controller = StreamController<RecordsState>(
      onListen: () {
        userSub = _auth.watchUser().listen(
          (AppUser? user) => follow(user?.uid),
          onError: (Object error, StackTrace stack) => follow(null),
        );
      },
      onCancel: () async {
        stopPets();
        await userSub?.cancel();
      },
    );
    return controller.stream;
  }

  RecordsReady _ready(Map<String, RecordsSnapshot> latest) {
    final Map<String, List<PetRecord>> byPet = {};
    bool fromCache = false;
    for (final MapEntry<String, RecordsSnapshot> e in latest.entries) {
      fromCache = fromCache || e.value.fromCache;
      final List<PetRecord> records = [];
      for (final RecordDoc doc in e.value.docs) {
        final PetRecord? record = recordFromMap(doc.id, e.key, doc.data);
        if (record == null) {
          _log('Skipped an unreadable record doc (${doc.id})');
          continue;
        }
        records.add(record);
      }
      records.sort(compareRecords);
      byPet[e.key] = List.unmodifiable(records);
    }
    return RecordsReady(Map.unmodifiable(byPet), fromCache: fromCache);
  }

  Future<Result<RecordWrite>> _write(
    String action,
    String recordId,
    Future<void> commit,
    Future<bool> Function() pendingLocally, {
    Future<void> Function()? onFailure,
    required String display,
  }) => offlineFirstWrite(
    label: 'Record $action',
    pendingWrites: _pending,
    display: display,
    commit: commit,
    pendingLocally: pendingLocally,
    value: (bool pending) =>
        RecordWrite(recordId: recordId, pendingSync: pending),
    pendingAfter: pendingAfter,
    log: _log,
    onFailure: onFailure,
  );

  /// Null when the action may go ahead, else the error to return.
  Result<RecordWrite>? _blocked(String? uid, Pet pet) {
    if (uid == null) {
      return const Result.error(PetException(PetError.notSignedIn));
    }
    if (pet.passedAway) {
      return const Result.error(PetException(PetError.passedAway));
    }
    return null;
  }

  Future<void> _deletePhotosQuietly(String petId, String recordId) async {
    try {
      await _photos.deleteRecordPhotos(petId, recordId);
    } on Object {
      _log('Record photo delete failed');
    }
  }

  @override
  Future<List<File>> photosFor(String petId, String recordId) async {
    try {
      return await _photos.recordPhotos(petId, recordId);
    } on Object {
      _log('Record photo read failed');
      return const [];
    }
  }

  @override
  Future<Result<RecordWrite>> addRecord(
    Pet pet,
    RecordDraft draft, {
    List<PreparedPhoto> photos = const [],
  }) async {
    final String? uid = _uid;
    final Result<RecordWrite>? blocked = _blocked(uid, pet);
    if (blocked != null) return blocked;
    final String recordId = _service.newRecordId(uid!, pet.id);
    try {
      for (final PreparedPhoto photo in photos) {
        await _photos.addRecordPhoto(pet.id, recordId, photo);
      }
    } on Object {
      _log('Record photo save failed');
      await _deletePhotosQuietly(pet.id, recordId);
      return const Result.error(PetException(PetError.photoFailed));
    }
    return _write(
      display: '${pet.name} · ${draft.title.trim()} record',
      'add',
      recordId,
      _service.addRecord(
        uid: uid,
        petId: pet.id,
        recordId: recordId,
        record: newRecordToMap(draft),
      ),
      () => _service.recordPendingLocally(
        uid: uid,
        petId: pet.id,
        recordId: recordId,
      ),
      onFailure: photos.isEmpty
          ? null
          : () => _deletePhotosQuietly(pet.id, recordId),
    );
  }

  Future<Result<RecordWrite>> _applyPhotos(
    Pet pet,
    RecordWrite write,
    RecordPhotoEdit? edit,
  ) async {
    if (edit == null) return Result.ok(write);
    try {
      final Set<String> keep = {for (final File f in edit.keep) f.path};
      for (final File old in await _photos.recordPhotos(
        pet.id,
        write.recordId,
      )) {
        if (!keep.contains(old.path)) {
          await _photos.deleteRecordPhoto(pet.id, write.recordId, old);
        }
      }
      for (final PreparedPhoto photo in edit.add) {
        await _photos.addRecordPhoto(pet.id, write.recordId, photo);
      }
      return Result.ok(write);
    } on Object {
      _log('Record photo change failed');
      return const Result.error(PetException(PetError.photoFailed));
    }
  }

  @override
  Future<Result<RecordWrite>> updateRecord(
    Pet pet,
    PetRecord record,
    RecordDraft draft, {
    RecordPhotoEdit? photos,
  }) async {
    final String? uid = _uid;
    final Result<RecordWrite>? blocked = _blocked(uid, pet);
    if (blocked != null) return blocked;
    final changes = recordChangesToMap(record, draft);
    if (changes.set.isEmpty && changes.remove.isEmpty) {
      return _applyPhotos(pet, RecordWrite(recordId: record.id), photos);
    }
    final Result<RecordWrite> result = await _write(
      display: '${pet.name} · ${record.title} changes',
      'update',
      record.id,
      _service.updateRecord(
        uid: uid!,
        petId: pet.id,
        recordId: record.id,
        set: changes.set,
        remove: changes.remove,
      ),
      () => _service.recordPendingLocally(
        uid: uid,
        petId: pet.id,
        recordId: record.id,
      ),
    );
    return switch (result) {
      Ok(:final RecordWrite value) => _applyPhotos(pet, value, photos),
      Error() => result,
    };
  }

  @override
  Future<Result<RecordWrite>> deleteRecord(Pet pet, PetRecord record) async {
    final String? uid = _uid;
    final Result<RecordWrite>? blocked = _blocked(uid, pet);
    if (blocked != null) return blocked;
    // Reminders: ReminderRepository re-plans when the record leaves the
    // stream (BR-19).
    final Result<RecordWrite> result = await _write(
      display: '${pet.name} · delete ${record.title}',
      'delete',
      record.id,
      _service.deleteRecord(uid: uid!, petId: pet.id, recordId: record.id),
      // A deleted doc isn't in the cache: pending = the delete is queued.
      () async => !await _service.recordPendingLocally(
        uid: uid,
        petId: pet.id,
        recordId: record.id,
      ),
    );
    if (result is Ok<RecordWrite>) {
      await _deletePhotosQuietly(pet.id, record.id);
    }
    return result;
  }

  @override
  Future<Result<RecordWrite>> undoMarkDone(
    Pet pet,
    PetRecord record,
    String nextId,
  ) async {
    final String? uid = _uid;
    final Result<RecordWrite>? blocked = _blocked(uid, pet);
    if (blocked != null) return blocked;
    return _write(
      display: '${pet.name} · undo ${record.title} done',
      'undoMarkDone',
      record.id,
      _service.undoMarkDone(
        uid: uid!,
        petId: pet.id,
        recordId: record.id,
        nextId: nextId,
      ),
      () => _service.recordPendingLocally(
        uid: uid,
        petId: pet.id,
        recordId: record.id,
      ),
    );
  }

  @override
  Future<Result<RecordWrite>> markDone(
    Pet pet,
    PetRecord record,
    RecordDraft next,
  ) async {
    final String? uid = _uid;
    final Result<RecordWrite>? blocked = _blocked(uid, pet);
    if (blocked != null) return blocked;
    if (record.isDone) return Result.ok(RecordWrite(recordId: record.id));
    final String nextId = _service.newRecordId(uid!, pet.id);
    return _write(
      display: '${pet.name} · ${record.title} done',
      'markDone',
      nextId,
      _service.markDone(
        uid: uid,
        petId: pet.id,
        recordId: record.id,
        nextId: nextId,
        next: newRecordToMap(next),
      ),
      () => _service.recordPendingLocally(
        uid: uid,
        petId: pet.id,
        recordId: nextId,
      ),
    );
  }
}
