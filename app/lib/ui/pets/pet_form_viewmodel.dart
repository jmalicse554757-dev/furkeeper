import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/sex.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/reminder/reminder_repository.dart';
import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/utils/command.dart';
import 'package:furkeeper/utils/pet_validators.dart';
import 'package:furkeeper/utils/result.dart';

/// Which form this is (prototype 5 + Edit pet).
enum PetFormMode {
  /// Right after sign-up: Mochi bubble, Skip, "Add your first pet".
  addFirstTime,

  /// From Home or My pets: Back, "Add a pet".
  add,

  /// Back, "Edit pet", allergies, Remove photo, "Save changes".
  edit;

  bool get isAdd => this != edit;
}

/// Save was tapped with missing or wrong fields (the field errors show).
class PetFormInvalid implements Exception {
  const PetFormInvalid();
}

/// The Add pet / Edit pet form. Text fields report every change here; Save
/// builds a [PetDraft] with the BR-08 limits and calls the repository.
class PetFormViewModel extends ChangeNotifier {
  PetFormViewModel({
    required this._petRepository,
    required this._photos,
    required this.mode,
    this.pet,
    this._reminders,
    DateTime Function()? now,
  }) : assert(mode != PetFormMode.edit || pet != null),
       _now = now ?? DateTime.now {
    final Pet? editing = pet;
    if (editing != null) {
      _name = editing.name;
      _species = editing.species;
      _otherSpecies = editing.otherSpecies ?? '';
      _breed = editing.breed ?? '';
      _birthday = editing.birthday;
      _sex = editing.sex;
      _weight = _weightText(editing.weightKg);
      _parentsNotSure = editing.parentsUnknown;
      _motherBreed = editing.motherBreed ?? '';
      _fatherBreed = editing.fatherBreed ?? '';
      _allergies = editing.allergies ?? '';
      unawaited(_loadExistingPhoto(editing.id));
    }
    _initial = _snapshot();
    save = Command0<PetWrite>(_save);
    pickPhoto = Command1<void, PhotoSource>(_pickPhoto);
  }

  final PetRepository _petRepository;
  final PetPhotoService _photos;
  final DateTime Function() _now;
  final PetFormMode mode;

  /// M5: asks once for reminders after a pet is added (screen 15).
  final ReminderRepository? _reminders;

  /// The pet being edited (edit mode only).
  final Pet? pet;

  late final Command0<PetWrite> save;
  late final Command1<void, PhotoSource> pickPhoto;

  String _name = '';
  Species? _species;
  String _otherSpecies = '';
  String _breed = '';
  DateTime? _birthday;
  Sex? _sex;
  String _weight = '';
  bool _parentsNotSure = false;
  String _motherBreed = '';
  String _fatherBreed = '';
  String _allergies = '';

  /// A newly picked photo (temp file), not saved yet.
  PreparedPhoto? _newPhoto;

  /// Edit: the pet's current photo file, if any.
  File? _existingPhoto;
  bool _removePhoto = false;

  bool _showErrors = false;
  bool _saved = false;
  bool _disposed = false;
  late final List<Object?> _initial;

  static String _weightText(double? kg) {
    if (kg == null) return '';
    return kg == kg.roundToDouble() ? kg.toStringAsFixed(0) : kg.toString();
  }

  Future<void> _loadExistingPhoto(String petId) async {
    final File? file = await _petRepository.photoFor(petId);
    if (_disposed) return;
    _existingPhoto = file;
    notifyListeners();
  }

  // ---------- Field values ----------

  String get name => _name;
  Species? get species => _species;
  String get otherSpecies => _otherSpecies;
  String get breed => _breed;
  DateTime? get birthday => _birthday;
  Sex? get sex => _sex;
  String get weight => _weight;
  bool get parentsNotSure => _parentsNotSure;
  String get motherBreed => _motherBreed;
  String get fatherBreed => _fatherBreed;
  String get allergies => _allergies;

  void _set(VoidCallback change) {
    change();
    notifyListeners();
  }

  void setName(String value) => _set(() => _name = value);

  /// Changing away from "Other" hides and clears the typed-in kind.
  void setSpecies(Species value) => _set(() {
    _species = value;
    if (value != Species.other) _otherSpecies = '';
  });
  void setOtherSpecies(String value) => _set(() => _otherSpecies = value);
  void setBreed(String value) => _set(() => _breed = value);
  void setBirthday(DateTime? value) => _set(() => _birthday = value);
  void setSex(Sex? value) => _set(() => _sex = value);
  void setWeight(String value) => _set(() => _weight = value);
  void setParentsNotSure(bool value) => _set(() => _parentsNotSure = value);
  void setMotherBreed(String value) => _set(() => _motherBreed = value);
  void setFatherBreed(String value) => _set(() => _fatherBreed = value);
  void setAllergies(String value) => _set(() => _allergies = value);

  /// Birthday picker range: today back to 40 years ago.
  DateTime get birthdayFirstDate {
    final DateTime today = _today;
    return DateTime(today.year - 40, today.month, today.day);
  }

  DateTime get birthdayLastDate => _today;

  /// Where the picker opens: the current value, or ~2 years before today
  /// (the picker opens year-first, so a sensible year is already in view).
  DateTime get birthdayInitialDate {
    final DateTime? value = _birthday;
    if (value != null) return value;
    final DateTime today = _today;
    return DateTime(today.year - 2, today.month, today.day);
  }

  DateTime get _today {
    final DateTime now = _now();
    return DateTime(now.year, now.month, now.day);
  }

  // ---------- Photo ----------

  /// What the photo circle shows: the new photo, else the current one
  /// (unless removed), else nothing.
  File? get photoFile {
    final PreparedPhoto? picked = _newPhoto;
    if (picked != null) return File(picked.path);
    if (_removePhoto) return null;
    return _existingPhoto;
  }

  bool get hasPhoto => photoFile != null;

  /// Edit only: the sheet offers "Remove photo" when there is one.
  bool get canRemovePhoto => hasPhoto;

  Future<Result<void>> _pickPhoto(PhotoSource source) async {
    try {
      final PreparedPhoto? photo = await _photos.pick(source);
      if (photo == null) return const Result.ok(null); // cancelled
      if (_disposed) {
        await _photos.discard(photo);
        return const Result.ok(null);
      }
      await _dropNewPhoto();
      _newPhoto = photo;
      _removePhoto = false;
      notifyListeners();
      return const Result.ok(null);
    } on PhotoException catch (error) {
      return Result.error(error);
    }
  }

  void removePhoto() {
    unawaited(_dropNewPhoto());
    _removePhoto = true;
    notifyListeners();
  }

  Future<void> _dropNewPhoto() async {
    final PreparedPhoto? old = _newPhoto;
    _newPhoto = null;
    if (old != null) await _photos.discard(old);
  }

  /// The text of the last photo error, or null.
  String? get photoError => switch (pickPhoto.result) {
    Error(error: final PhotoException e) => e.error.message,
    Error() => PhotoError.unknown.message,
    _ => null,
  };

  // ---------- Validation ----------

  /// Save is enabled once there's a name and a species (spec 5).
  bool get canSave =>
      _name.trim().isNotEmpty &&
      _species != null &&
      (_species != Species.other || _otherSpecies.trim().isNotEmpty) &&
      !save.running;

  String? get nameError => _showErrors ? PetValidators.name(_name) : null;

  String? get otherSpeciesError => _showErrors
      ? PetValidators.otherSpecies(_species, _otherSpecies)
      : null;

  String? get weightError => _showErrors ? PetValidators.weight(_weight) : null;

  String? get birthdayError =>
      _showErrors ? PetValidators.birthday(_birthday, _now()) : null;

  bool get _valid =>
      PetValidators.name(_name) == null &&
      _species != null &&
      PetValidators.otherSpecies(_species, _otherSpecies) == null &&
      PetValidators.weight(_weight) == null &&
      PetValidators.birthday(_birthday, _now()) == null;

  // ---------- Dirty check ----------

  List<Object?> _snapshot() => [
    _name.trim(),
    _species,
    _otherSpecies.trim(),
    _breed.trim(),
    _birthday,
    _sex,
    _weight.trim(),
    _parentsNotSure,
    _motherBreed.trim(),
    _fatherBreed.trim(),
    _allergies.trim(),
  ];

  /// True when Back / Skip should ask "Discard changes?".
  bool get isDirty {
    if (_saved) return false;
    if (_newPhoto != null || _removePhoto) return true;
    return !listEquals(_snapshot(), _initial);
  }

  /// "Discard" in the dialog: drops the temp photo.
  Future<void> discardChanges() => _dropNewPhoto();

  // ---------- Save ----------

  PetDraft _draft() => PetDraft(
    name: PetValidators.nameValue(_name),
    species: _species!,
    // Only "Other" keeps the typed-in kind.
    otherSpecies: _species == Species.other
        ? PetValidators.optionalText(_otherSpecies, PetLimits.otherSpecies)
        : null,
    breed: PetValidators.optionalText(_breed, PetLimits.breed),
    motherBreed: _parentsNotSure
        ? null
        : PetValidators.optionalText(_motherBreed, PetLimits.breed),
    fatherBreed: _parentsNotSure
        ? null
        : PetValidators.optionalText(_fatherBreed, PetLimits.breed),
    sex: _sex,
    birthday: _birthday,
    weightKg: PetValidators.parseWeight(_weight),
    // Allergies are on Edit pet only; Add keeps none.
    allergies: mode == PetFormMode.edit
        ? PetValidators.optionalText(_allergies, PetLimits.allergies)
        : null,
  );

  PhotoChange get _photoChange {
    final PreparedPhoto? picked = _newPhoto;
    if (picked != null) return PhotoReplace(picked);
    if (_removePhoto && _existingPhoto != null) return const PhotoRemove();
    return const PhotoKeep();
  }

  Future<Result<PetWrite>> _save() async {
    _showErrors = true;
    notifyListeners();
    if (!_valid) return const Result.error(PetFormInvalid());

    final Result<PetWrite> result = switch (mode) {
      PetFormMode.edit => await _petRepository.updatePet(
        pet!,
        _draft(),
        photo: _photoChange,
      ),
      _ => await _petRepository.addPet(_draft(), photo: _newPhoto),
    };
    if (result is Ok<PetWrite>) {
      _saved = true;
      // The pet's photo file keeps its name (pets/{id}.jpg), so a cached
      // image of it is now out of date.
      if (_photoChange is! PhotoKeep) _staleImage = _existingPhoto;
    }
    return result;
  }

  /// After a successful add: open Allow notifications (15) first, once
  /// (the explainer comes before the Android 13+ system dialog).
  Future<bool> askForReminders() async {
    final ReminderRepository? reminders = _reminders;
    if (!mode.isAdd || reminders == null) return false;
    try {
      return !await reminders.explainerShown();
    } on Object {
      return false;
    }
  }

  /// The text to show above the Save button after a failed save, or null.
  String? get saveError => switch (save.result) {
    Error(error: PetFormInvalid()) => null,
    Error(error: final PetException e) => e.error.message,
    Error() => PetError.unknown.message,
    _ => null,
  };

  File? _staleImage;

  /// After a save that replaced or removed the photo: the old file, whose
  /// cached image the screen must drop (same path, new content).
  File? get staleImage => _staleImage;

  /// The snackbar after a save that is waiting for the network (BR-38).
  static const String pendingSyncMessage =
      "Saved on this phone. It will sync when you're back online.";

  /// After a successful online save: `<Name> added.` when adding, else
  /// "Changes saved." ([pendingSyncMessage] shows instead when offline).
  String get savedMessage =>
      mode == PetFormMode.edit ? 'Changes saved.' : '${_name.trim()} added.';

  @override
  void dispose() {
    _disposed = true;
    // The saved copy is already in pets/; the temp file can always go.
    unawaited(_dropNewPhoto());
    save.dispose();
    pickPhoto.dispose();
    super.dispose();
  }
}
