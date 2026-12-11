import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppLifecycleState;

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/data/repositories/buddy/buddy_voice_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/record/record_repository.dart';
import 'package:furkeeper/utils/care_schedule.dart';
import 'package:furkeeper/utils/care_status.dart';
import 'package:furkeeper/utils/command.dart';
import 'package:furkeeper/utils/result.dart';

/// Which "Remind me" chip (3 days / 1 day before / on the day).
enum RemindWhen { d3, d1, d0 }

/// Record details (prototype v2 page 25): one record of one pet, live.
class RecordDetailsViewModel extends ChangeNotifier {
  RecordDetailsViewModel({
    required this.petId,
    required this.recordId,
    required this._pets,
    required this._records,
    DateTime Function()? now,
    this.fromReminder = false,
    this._voice,
    this._settings,
    bool appInFront = true,
  }) : _now = now ?? DateTime.now,
       _inFront = appInFront {
    _petSub = _pets.watchPets().listen((PetsState state) {
      _petsState = state;
      notifyListeners();
    });
    _recordSub = _records.watchRecords({petId}).listen((RecordsState state) {
      _recordsState = state;
      _reloadPhotosIfChanged();
      notifyListeners();
    });
    toggleRemind = Command1<RecordWrite, RemindWhen>(_toggleRemind);
    delete = Command0<RecordWrite>(_delete);
    markDone = Command0<RecordWrite>(_markDone);
    undoDone = Command1<RecordWrite, String>(_undoDone);
    speak = Command0<VoiceOutcome>(_speak)..addListener(notifyListeners);
    if (fromReminder && _voice != null) {
      _autoPending = true;
      unawaited(_startVoice());
    }
  }

  // ---------- P1d: Buddy speaks my reminders ----------

  /// Opened by tapping a reminder notification.
  final bool fromReminder;
  final BuddyVoiceRepository? _voice;
  final UserSettings? Function()? _settings;
  bool _voiceOn = false;
  bool _voiceLoaded = false;

  /// The app is resumed (in front). Speech never starts otherwise.
  bool _inFront;

  /// The one automatic read-out on open is still to come.
  bool _autoPending = false;

  /// Bumped when the app leaves the front: any lookup or speech started
  /// before is cancelled.
  int _voiceTurn = 0;

  /// From the screen's AppLifecycleListener. Leaving the front (inactive,
  /// hidden, paused, detached) stops the voice, cancels a pending lookup and
  /// drops the automatic read-out (🔊 still works later); coming back to the
  /// front does the read-out only if it never got its chance.
  void appLifecycleChanged(AppLifecycleState state) {
    final bool front = state == AppLifecycleState.resumed;
    if (front == _inFront) return;
    _inFront = front;
    if (!front) {
      _voiceTurn++;
      _autoPending = false;
      if (fromReminder) unawaited(_voice?.stop());
      return;
    }
    _maybeAutoSpeak();
  }

  /// The 🔊 button: only when opened from a reminder with the switch on.
  bool get showSpeakButton => fromReminder && _voiceOn && _voice != null;

  /// Speaks the generic reminder text (the repository checks quiet hours,
  /// mute, Do Not Disturb and the offline voice).
  late final Command0<VoiceOutcome> speak;

  Future<void> _startVoice() async {
    _voiceOn = await _voice!.voiceOn();
    _voiceLoaded = true;
    if (_disposed) return;
    notifyListeners();
    _maybeAutoSpeak();
  }

  /// Once, as the app opens from the reminder, and only in front.
  void _maybeAutoSpeak() {
    if (!_autoPending || !_voiceLoaded || !_inFront || _disposed) return;
    _autoPending = false;
    if (_voiceOn) unawaited(speak.execute());
  }

  Future<Result<VoiceOutcome>> _speak() async {
    final BuddyVoiceRepository? voice = _voice;
    if (voice == null || !fromReminder || !_inFront) {
      return const Result.ok(VoiceOutcome.cancelled);
    }
    final int turn = _voiceTurn;
    return Result.ok(
      await voice.speakReminder(
        now: _now(),
        settings: _settings?.call(),
        stillWanted: () => _inFront && turn == _voiceTurn && !_disposed,
      ),
    );
  }

  /// Why the Buddy stayed quiet, after the 🔊 button; null when it spoke.
  String? get voiceNote {
    final Result<VoiceOutcome>? r = speak.result;
    if (r is! Ok<VoiceOutcome>) return null;
    return switch (r.value) {
      VoiceOutcome.quietHours => 'Quiet hours: your Buddy stays quiet.',
      VoiceOutcome.silenced =>
        'Your phone is on silent or Do Not Disturb, so your Buddy stays quiet.',
      VoiceOutcome.noVoice =>
        "This phone has no offline voice, so your Buddy can't speak.",
      VoiceOutcome.failed => "Your Buddy couldn't speak. Try again.",
      _ => null,
    };
  }

  final String petId;
  final String recordId;
  final PetRepository _pets;
  final RecordRepository _records;
  final DateTime Function() _now;

  late final StreamSubscription<PetsState> _petSub;
  late final StreamSubscription<RecordsState> _recordSub;
  PetsState _petsState = const PetsLoading();
  RecordsState _recordsState = const RecordsLoading();

  late final Command1<RecordWrite, RemindWhen> toggleRemind;
  late final Command0<RecordWrite> delete;

  /// BR-14: marks this record done (adds the next one). The 5 s Undo passes
  /// the new record's id to [undoDone].
  late final Command0<RecordWrite> markDone;
  late final Command1<RecordWrite, String> undoDone;

  List<File> _photos = const [];
  DateTime? _photosFor;
  bool _photosLoaded = false;
  bool _disposed = false;

  Pet? get pet => switch (_petsState) {
    PetsReady(:final pets) => pets.where((p) => p.id == petId).firstOrNull,
    _ => null,
  };

  /// All of the pet's records, newest first.
  List<PetRecord> get _all => switch (_recordsState) {
    RecordsReady r => r.of(petId),
    _ => const [],
  };

  PetRecord? get record => _all.where((r) => r.id == recordId).firstOrNull;

  bool get loading {
    if (_petsState is PetsFailed || _recordsState is RecordsFailed) {
      return false;
    }
    final bool petsWaiting = switch (_petsState) {
      PetsLoading() => true,
      PetsReady(:final fromCache) => pet == null && fromCache,
      PetsFailed() => false,
    };
    final bool recordsWaiting = switch (_recordsState) {
      RecordsLoading() => true,
      RecordsReady(:final fromCache) => record == null && fromCache,
      RecordsFailed() => false,
    };
    return petsWaiting || recordsWaiting;
  }

  PetException? get error => switch ((_petsState, _recordsState)) {
    (PetsFailed(:final error), _) => error,
    (_, RecordsFailed(:final error)) => error,
    _ => null,
  };

  /// Deleted or unknown: "This record is no longer here."
  bool get gone => !loading && error == null && (pet == null || record == null);

  /// BR-10: a pet in the memorial: no Edit, Delete or reminder changes.
  bool get readOnly => pet?.passedAway ?? true;

  DateTime get today => todayDate(_now());

  /// BR-13 status, or null for a one-off record.
  CareStatus? get status {
    final PetRecord? r = record;
    if (r == null) return null;
    return statusOf(r, latest: latestIds(_all).contains(r.id), today: today);
  }

  /// "Remind me" shows for an open item of a living pet.
  bool get showsReminders {
    final CareStatus? s = status;
    return s != null && s != CareStatus.done && !readOnly;
  }

  /// BR-14: "Mark as done" shows for the same open item (a one-off record,
  /// a done one or the memorial has no next due to repeat, so no button).
  bool get canMarkDone => showsReminders;

  /// The new record's id after a successful [markDone], for [undoDone].
  String? get doneNextId => switch (markDone.result) {
    Ok<RecordWrite>(:final RecordWrite value) => value.recordId,
    _ => null,
  };

  bool remindOn(RemindWhen when) {
    final PetRecord? r = record;
    if (r == null) return false;
    return switch (when) {
      RemindWhen.d3 => r.remindD3,
      RemindWhen.d1 => r.remindD1,
      RemindWhen.d0 => r.remindD0,
    };
  }

  // ---------- Photos ----------

  List<File> get photos => _photos;
  bool get photosLoaded => _photosLoaded;

  /// Photos change only through Edit, which also changes updatedAt.
  void _reloadPhotosIfChanged() {
    final PetRecord? r = record;
    if (r == null) return;
    final DateTime? stamp = r.updatedAt ?? r.createdAt;
    if (_photosLoaded && stamp == _photosFor) return;
    _photosFor = stamp;
    unawaited(_loadPhotos());
  }

  /// Reloads after returning from Edit (a pending edit keeps updatedAt).
  Future<void> refreshPhotos() => _loadPhotos();

  Future<void> _loadPhotos() async {
    final List<File> files = await _records.photosFor(petId, recordId);
    if (_disposed) return;
    _photos = files;
    _photosLoaded = true;
    notifyListeners();
  }

  // ---------- Actions ----------

  Future<Result<RecordWrite>> _toggleRemind(RemindWhen when) async {
    final Pet? p = pet;
    final PetRecord? r = record;
    if (p == null || r == null) {
      return const Result.error(PetException(PetError.unknown));
    }
    final RecordDraft draft = RecordDraft.fromRecord(r);
    return _records.updateRecord(p, r, switch (when) {
      RemindWhen.d3 => draft.copyWith(remindD3: !r.remindD3),
      RemindWhen.d1 => draft.copyWith(remindD1: !r.remindD1),
      RemindWhen.d0 => draft.copyWith(remindD0: !r.remindD0),
    });
  }

  Future<Result<RecordWrite>> _delete() async {
    final Pet? p = pet;
    final PetRecord? r = record;
    if (p == null || r == null) {
      return const Result.error(PetException(PetError.unknown));
    }
    return _records.deleteRecord(p, r);
  }

  Future<Result<RecordWrite>> _markDone() async {
    final Pet? p = pet;
    final PetRecord? r = record;
    final RecordDraft? next = (p == null || r == null)
        ? null
        : CareSchedule.nextAfterDone(p, r, today);
    if (p == null || r == null || next == null) {
      return const Result.error(PetException(PetError.unknown));
    }
    return _records.markDone(p, r, next);
  }

  Future<Result<RecordWrite>> _undoDone(String nextId) async {
    final Pet? p = pet;
    final PetRecord? r = record;
    if (p == null || r == null) {
      return const Result.error(PetException(PetError.unknown));
    }
    return _records.undoMarkDone(p, r, nextId);
  }

  /// The last failed action's text, or null.
  String? get actionError {
    for (final Result<RecordWrite>? result in [
      toggleRemind.result,
      delete.result,
      markDone.result,
      undoDone.result,
    ]) {
      if (result case Error(error: final PetException e)) {
        return e.error.message;
      }
      if (result is Error) return PetError.unknown.message;
    }
    return null;
  }

  @override
  void dispose() {
    _disposed = true;
    _petSub.cancel();
    _recordSub.cancel();
    toggleRemind.dispose();
    delete.dispose();
    markDone.dispose();
    undoDone.dispose();
    speak
      ..removeListener(notifyListeners)
      ..dispose();
    // Never keeps talking after the screen closes.
    if (fromReminder) unawaited(_voice?.stop());
    super.dispose();
  }
}
