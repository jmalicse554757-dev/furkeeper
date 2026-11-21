import 'dart:io';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/utils/result.dart';

/// Health records of some pets, as a stream of states.
sealed class RecordsState {
  const RecordsState();
}

/// Not every pet's records are known yet.
class RecordsLoading extends RecordsState {
  const RecordsLoading();
}

/// The records of every watched pet, newest first (signed out = none).
class RecordsReady extends RecordsState {
  const RecordsReady(this.byPet, {this.fromCache = false});

  final Map<String, List<PetRecord>> byPet;

  /// True when any list came from the phone's cache, not the server.
  final bool fromCache;

  List<PetRecord> of(String petId) => byPet[petId] ?? const [];
}

/// A read failed (the stream ends; M11 resubscribes).
class RecordsFailed extends RecordsState {
  const RecordsFailed(this.error);

  final PetException error;
}

/// The outcome of a record write.
class RecordWrite {
  const RecordWrite({required this.recordId, this.pendingSync = false});

  final String recordId;

  /// Saved on this phone, not confirmed by the server yet (BR-38).
  final bool pendingSync;
}

/// What Edit record does with the photos: [keep] of the old ones, plus
/// [add] new ones (BR-16: keep + add ≤ 3).
class RecordPhotoEdit {
  const RecordPhotoEdit({this.keep = const [], this.add = const []});

  final List<File> keep;
  final List<PreparedPhoto> add;
}

/// The single source of truth for health records (M4, BR-11–16). Errors
/// come back as `Result.error(PetException(...))`; BR-10: a pet in the
/// memorial is read-only ([PetError.passedAway]).
///
/// Photos live on this phone (RecordPhotoService). [PreparedPhoto]s stay
/// the caller's to discard.
abstract class RecordRepository {
  /// The records of [petIds]; follows the signed-in user.
  Stream<RecordsState> watchRecords(Set<String> petIds);

  /// Order: new id → photo files → write; a failed write deletes the files.
  Future<Result<RecordWrite>> addRecord(
    Pet pet,
    RecordDraft draft, {
    List<PreparedPhoto> photos = const [],
  });

  /// Saves only what changed; a cleared field is removed. Photos change
  /// after the write succeeds or is pending.
  Future<Result<RecordWrite>> updateRecord(
    Pet pet,
    PetRecord record,
    RecordDraft draft, {
    RecordPhotoEdit? photos,
  });

  /// Deletes the record, then its photo files.
  Future<Result<RecordWrite>> deleteRecord(Pet pet, PetRecord record);

  /// BR-14: [record] gets doneAt and [next] is added, in one batch. The
  /// result's id is the new record's.
  Future<Result<RecordWrite>> markDone(
    Pet pet,
    PetRecord record,
    RecordDraft next,
  );

  /// Undo of [markDone] (5 s snackbar): [record] loses doneAt and the
  /// record [nextId] it added is deleted, in one batch.
  Future<Result<RecordWrite>> undoMarkDone(
    Pet pet,
    PetRecord record,
    String nextId,
  );

  /// The record's photos on this phone, oldest first.
  Future<List<File>> photosFor(String petId, String recordId);
}
