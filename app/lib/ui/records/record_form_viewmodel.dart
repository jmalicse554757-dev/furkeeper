import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_firestore_mapping.dart';
import 'package:furkeeper/data/repositories/record/record_repository.dart';
import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/utils/care_schedule.dart';
import 'package:furkeeper/utils/command.dart';
import 'package:furkeeper/utils/pet_validators.dart';
import 'package:furkeeper/utils/record_validators.dart';
import 'package:furkeeper/utils/result.dart';
import 'package:furkeeper/utils/text_limits.dart';

/// Save was tapped with missing or wrong fields (the field errors show).
class RecordFormInvalid implements Exception {
  const RecordFormInvalid();
}

/// One photo on the form: a saved file, or a newly picked one.
class RecordFormPhoto {
  const RecordFormPhoto.saved(File this.file) : picked = null;
  const RecordFormPhoto.picked(PreparedPhoto this.picked) : file = null;

  final File? file;
  final PreparedPhoto? picked;

  File get image => file ?? File(picked!.path);
}

/// Add / Edit record (prototype v2 page 10; M4, BR-11–16).
class RecordFormViewModel extends ChangeNotifier {
  RecordFormViewModel({
    required this._records,
    required this._photos,
    required this.pet,
    this.record,
    RecordType? initialType,
    String? initialTitle,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    final PetRecord? editing = record;
    if (editing != null) {
      _type = editing.type;
      _title = editing.title;
      _product = editing.product ?? '';
      _dateGiven = editing.dateGiven;
      _nextDue = editing.nextDue;
      _nextDueTouched = true;
      _weight = _weightText(editing.weightKg);
      _clinic = editing.clinicName ?? '';
      _vet = editing.vetName ?? '';
      _lotNo = editing.lotNo ?? '';
      _notes = editing.notes ?? '';
      _moreOpen = _hasMoreDetails;
      unawaited(_loadPhotos(editing.id));
    } else {
      _type = initialType ?? RecordType.vaccine;
      // Only a preset label (e.g. "Anti-rabies" from the BR-15 row) is
      // taken from the link, never free text.
      if (initialTitle != null && titleSuggestions.contains(initialTitle)) {
        _title = initialTitle;
      }
      _dateGiven = _today;
      _autoNextDue();
    }
    _initial = _snapshot();
    save = Command0<RecordWrite>(_save);
    pickPhoto = Command1<void, PhotoSource>(_pickPhoto);
  }

  final RecordRepository _records;
  final PetPhotoService _photos;
  final DateTime Function() _now;

  final Pet pet;

  /// The record being edited (null = a new one).
  final PetRecord? record;

  bool get isEdit => record != null;

  late final Command0<RecordWrite> save;
  late final Command1<void, PhotoSource> pickPhoto;

  late RecordType _type;
  String _title = '';
  String _product = '';
  late DateTime _dateGiven;
  DateTime? _nextDue;

  /// The owner picked or cleared Next due: stop filling in the suggestion.
  bool _nextDueTouched = false;
  String _weight = '';
  String _clinic = '';
  String _vet = '';
  String _lotNo = '';
  String _notes = '';
  bool _moreOpen = false;

  List<File> _savedPhotos = const [];
  final List<RecordFormPhoto> _photoItems = [];

  bool _showErrors = false;
  bool _saved = false;
  bool _disposed = false;
  late final List<Object?> _initial;

  static String _weightText(double? kg) {
    if (kg == null) return '';
    return kg == kg.roundToDouble() ? kg.toStringAsFixed(0) : kg.toString();
  }

  DateTime get _today => dateOnly(_now());

  /// Today (date only), for "Today, Oct 26".
  DateTime get today => _today;

  Future<void> _loadPhotos(String recordId) async {
    final List<File> files = await _records.photosFor(pet.id, recordId);
    if (_disposed) return;
    _savedPhotos = files;
    _photoItems.insertAll(0, [
      for (final File f in files) RecordFormPhoto.saved(f),
    ]);
    notifyListeners();
  }

  // ---------- Field values ----------

  RecordType get type => _type;
  String get title => _title;
  String get product => _product;
  DateTime get dateGiven => _dateGiven;
  DateTime? get nextDue => _nextDue;
  String get weight => _weight;
  String get clinic => _clinic;
  String get vet => _vet;
  String get lotNo => _lotNo;
  String get notes => _notes;
  bool get moreOpen => _moreOpen;

  void _set(VoidCallback change) {
    change();
    notifyListeners();
  }

  void setType(RecordType value) => _set(() {
    _type = value;
    _autoNextDue();
  });
  void setTitle(String value) => _set(() {
    _title = value;
    _autoNextDue(); // core shots vs other vaccines
  });
  void setProduct(String value) => _set(() => _product = value);
  void setDateGiven(DateTime value) => _set(() {
    _dateGiven = dateOnly(value);
    _autoNextDue();
  });
  void setNextDue(DateTime? value) => _set(() {
    _nextDue = value == null ? null : dateOnly(value);
    _nextDueTouched = true;
  });
  void setWeight(String value) => _set(() => _weight = value);
  void setClinic(String value) => _set(() => _clinic = value);
  void setVet(String value) => _set(() => _vet = value);
  void setLotNo(String value) => _set(() => _lotNo = value);
  void setNotes(String value) => _set(() => _notes = value);
  void toggleMore() => _set(() => _moreOpen = !_moreOpen);

  bool get _hasMoreDetails =>
      _clinic.isNotEmpty ||
      _vet.isNotEmpty ||
      _lotNo.isNotEmpty ||
      _notes.isNotEmpty ||
      (_type != RecordType.weight && _weight.isNotEmpty);

  // ---------- What the form shows per type ----------

  /// Vaccine, medication and vet visit need a name; the rest use the type.
  bool get showsTitle => switch (_type) {
    RecordType.vaccine || RecordType.medication || RecordType.vetVisit => true,
    _ => false,
  };

  String get titleLabel => switch (_type) {
    RecordType.vaccine => 'Vaccine',
    RecordType.medication => 'Medicine name',
    _ => 'Reason for visit',
  };

  String get titleHint => switch (_type) {
    RecordType.vaccine => 'e.g. Anti-rabies',
    RecordType.medication => 'As written on the label',
    _ => 'e.g. Checkup',
  };

  /// Quick picks that fill the title.
  List<String> get titleSuggestions => switch (_type) {
    RecordType.vaccine => const ['Anti-rabies', '5-in-1', '4-in-1'],
    RecordType.vetVisit => const ['Checkup', 'Sick visit', 'Grooming'],
    _ => const [],
  };

  bool get showsProduct => switch (_type) {
    RecordType.vaccine ||
    RecordType.deworming ||
    RecordType.fleaTick ||
    RecordType.heartworm => true,
    _ => false,
  };

  /// A weight record is the weight itself; it has no next due date.
  bool get isWeight => _type == RecordType.weight;

  bool get showsNextDue => !isWeight;

  /// "Suggested: every 3 months · ask your vet", or null.
  ScheduleSuggestion? get suggestion => showsNextDue
      ? CareSchedule.suggest(
          type: _type,
          species: pet.species,
          birthday: pet.birthday,
          dateGiven: _dateGiven,
          title: showsTitle ? _title.trim() : _type.label,
        )
      : null;

  void _autoNextDue() {
    if (_nextDueTouched) return;
    final ScheduleSuggestion? s = suggestion;
    _nextDue = s?.nextDue(_dateGiven);
  }

  /// Date pickers: given = 40 years ago … today; next due = the day after
  /// given … 5 years after today.
  DateTime get dateGivenFirst {
    final DateTime t = _today;
    return DateTime(t.year - 40, t.month, t.day);
  }

  DateTime get dateGivenLast => _today;

  DateTime get nextDueFirst =>
      DateTime(_dateGiven.year, _dateGiven.month, _dateGiven.day + 1);

  DateTime get nextDueLast {
    final DateTime t = _today;
    final DateTime last = DateTime(t.year + 5, t.month, t.day);
    return last.isBefore(nextDueFirst) ? nextDueFirst : last;
  }

  // ---------- Photos (BR-16) ----------

  List<RecordFormPhoto> get photos => List.unmodifiable(_photoItems);

  bool get canAddPhoto => _photoItems.length < RecordLimits.photos;

  Future<Result<void>> _pickPhoto(PhotoSource source) async {
    if (!canAddPhoto) return const Result.ok(null);
    try {
      final PreparedPhoto? photo = await _photos.pick(source);
      if (photo == null) return const Result.ok(null);
      if (_disposed || !canAddPhoto) {
        await _photos.discard(photo);
        return const Result.ok(null);
      }
      _photoItems.add(RecordFormPhoto.picked(photo));
      notifyListeners();
      return const Result.ok(null);
    } on PhotoException catch (error) {
      return Result.error(error);
    }
  }

  void removePhoto(RecordFormPhoto photo) {
    _photoItems.remove(photo);
    final PreparedPhoto? picked = photo.picked;
    if (picked != null) unawaited(_photos.discard(picked));
    notifyListeners();
  }

  String? get photoError => switch (pickPhoto.result) {
    Error(error: final PhotoException e) => e.error.message,
    Error() => PhotoError.unknown.message,
    _ => null,
  };

  List<PreparedPhoto> get _newPhotos => [
    for (final RecordFormPhoto p in _photoItems)
      if (p.picked != null) p.picked!,
  ];

  bool get _photosChanged =>
      _newPhotos.isNotEmpty ||
      _photoItems.where((p) => p.file != null).length != _savedPhotos.length;

  // ---------- Validation ----------

  String? _titleCheck() => showsTitle ? RecordValidators.title(_title) : null;

  String? _dateGivenCheck() => RecordValidators.dateGiven(_dateGiven, _today);

  String? _nextDueCheck() =>
      showsNextDue ? RecordValidators.nextDue(_nextDue, _dateGiven) : null;

  String? _weightCheck() =>
      RecordValidators.weight(_weight, required: isWeight);

  String? get titleError => _showErrors ? _titleCheck() : null;
  String? get dateGivenError => _showErrors ? _dateGivenCheck() : null;
  String? get nextDueError => _showErrors ? _nextDueCheck() : null;
  String? get weightError => _showErrors ? _weightCheck() : null;

  bool get _valid =>
      _titleCheck() == null &&
      _dateGivenCheck() == null &&
      _nextDueCheck() == null &&
      _weightCheck() == null;

  bool get canSave => !save.running;

  // ---------- Dirty check ----------

  List<Object?> _snapshot() => [
    _type,
    _title.trim(),
    _product.trim(),
    _dateGiven,
    _nextDue,
    _weight.trim(),
    _clinic.trim(),
    _vet.trim(),
    _lotNo.trim(),
    _notes.trim(),
  ];

  bool get isDirty {
    if (_saved) return false;
    if (_photosChanged) return true;
    return !listEquals(_snapshot(), _initial);
  }

  /// "Discard" in the dialog: drops the picked temp photos.
  Future<void> discardChanges() async {
    for (final PreparedPhoto p in _newPhotos) {
      await _photos.discard(p);
    }
  }

  // ---------- Save ----------

  RecordDraft _draft() {
    String? text(String value, int limit) =>
        PetValidators.optionalText(value, limit);
    return RecordDraft(
      type: _type,
      title: showsTitle
          ? fitUtf16(_title.trim(), RecordLimits.title)
          : _type.label,
      dateGiven: _dateGiven,
      nextDue: showsNextDue ? _nextDue : null,
      product: showsProduct ? text(_product, RecordLimits.product) : null,
      lotNo: text(_lotNo, RecordLimits.lotNo),
      clinicName: text(_clinic, RecordLimits.clinicName),
      vetName: text(_vet, RecordLimits.vetName),
      notes: text(_notes, RecordLimits.notes),
      weightKg: PetValidators.parseWeight(_weight),
      remindD3: record?.remindD3 ?? true,
      remindD1: record?.remindD1 ?? true,
      remindD0: record?.remindD0 ?? true,
    );
  }

  Future<Result<RecordWrite>> _save() async {
    _showErrors = true;
    // Show the field with the error.
    if (!_moreOpen && _weightCheck() != null && !isWeight) _moreOpen = true;
    notifyListeners();
    if (!_valid) return const Result.error(RecordFormInvalid());

    final PetRecord? editing = record;
    final Result<RecordWrite> result = editing == null
        ? await _records.addRecord(pet, _draft(), photos: _newPhotos)
        : await _records.updateRecord(
            pet,
            editing,
            _draft(),
            photos: _photosChanged
                ? RecordPhotoEdit(
                    keep: [
                      for (final RecordFormPhoto p in _photoItems)
                        if (p.file != null) p.file!,
                    ],
                    add: _newPhotos,
                  )
                : null,
          );
    if (result is Ok<RecordWrite>) _saved = true;
    return result;
  }

  String? get saveError => switch (save.result) {
    Error(error: RecordFormInvalid()) => null,
    Error(error: final PetException e) => e.error.message,
    Error() => PetError.unknown.message,
    _ => null,
  };

  static const String pendingSyncMessage =
      "Saved on this phone. It will sync when you're back online.";

  /// After a successful online save (add or edit); offline shows
  /// [pendingSyncMessage] instead, never both.
  static const String savedMessage = 'Record saved.';

  @override
  void dispose() {
    _disposed = true;
    // Saved copies are already in pets/; temp files can always go.
    for (final PreparedPhoto p in _newPhotos) {
      unawaited(_photos.discard(p));
    }
    save.dispose();
    pickPhoto.dispose();
    super.dispose();
  }
}
