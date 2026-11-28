import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/data/repositories/user/profile_name.dart';
import 'package:furkeeper/data/repositories/user/user_repository.dart';
import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/ui/auth/forgot_password_screen.dart';
import 'package:furkeeper/ui/profile/relogin_viewmodel.dart';
import 'package:furkeeper/utils/command.dart';
import 'package:furkeeper/utils/profile_fields.dart' as fields;
import 'package:furkeeper/utils/result.dart';
import 'package:furkeeper/utils/text_limits.dart';
import 'package:furkeeper/utils/validators.dart';

/// One photo change waiting for Save: a new prepared photo, or removal.
class _PhotoChange {
  const _PhotoChange.replace(PreparedPhoto this.photo) : remove = false;
  const _PhotoChange.remove() : photo = null, remove = true;

  final PreparedPhoto? photo;
  final bool remove;
}

/// What a photo pick asks for.
typedef PhotoPick = ({ProfilePhotoKind kind, PhotoSource source});

/// Edit profile (30). Name, phone and city, the profile and cover photos
/// (all saved together by [save]), and the account actions (change email,
/// change password) that run on their own. Screen 30 builds only from this
/// class (Codex C12).
class EditProfileViewModel extends ChangeNotifier {
  EditProfileViewModel({
    required this._auth,
    required this._users,
    required this._picker,
    required this._photos,
  }) {
    save = Command0<void>(_save)..addListener(notifyListeners);
    pickPhoto = Command1<void, PhotoPick>(_pickPhoto)
      ..addListener(notifyListeners);
    changeEmail = Command1<void, String>(_changeEmail)
      ..addListener(notifyListeners);
    changePassword = Command1<void, String>(_changePassword)
      ..addListener(notifyListeners);
    _start();
  }

  final AuthRepository _auth;
  final UserRepository _users;

  /// Picking uses the pet photo pipeline (≤ 1024 px, EXIF removed, JPG).
  final PetPhotoService _picker;
  final ProfilePhotoService _photos;

  StreamSubscription<ProfileState>? _sub;
  UserProfile? _initial;
  String _name = '';
  String _phone = '';
  String? _city;
  String? _nameError;
  String? _phoneError;
  final Map<ProfilePhotoKind, File?> _saved = {};
  final Map<ProfilePhotoKind, _PhotoChange> _changes = {};
  String? _emailLinkSentTo;
  bool _passwordChanged = false;
  bool _disposed = false;

  // ---------- Commands ----------

  /// "Save changes": name, phone, city and the photo changes.
  late final Command0<void> save;

  /// Take photo / Choose from gallery for the profile or cover photo. The
  /// photo shows at once and is kept on [save].
  late final Command1<void, PhotoPick> pickPhoto;

  /// Sends the verify-and-change link to the new email (15.4 #4: on
  /// `needsRelogin(changeEmail.result)` open the re-login sheet, then run
  /// it again). Not part of [save].
  late final Command1<void, String> changeEmail;

  /// New password (same policy as Sign up). Re-login like [changeEmail].
  late final Command1<void, String> changePassword;

  // ---------- Fields ----------

  /// True until the profile has loaded (fields disabled).
  bool get loading => _initial == null;

  String get name => _name;
  String get phone => _phone;

  /// The chosen city, or null for none.
  String? get city => _city;

  /// Inline errors (shown under the field once [save] was tried).
  String? get nameError => _nameError;
  String? get phoneError => _phoneError;

  /// City picker choices (bundled PH places, no free text).
  List<String> cityOptions([String query = '']) =>
      fields.profileCityOptions(query);

  void changeName(String value) {
    _name = fitUtf16(value, maxProfileNameLength);
    _nameError = null;
    _notify();
  }

  void changePhone(String value) {
    _phone = value;
    _phoneError = null;
    _notify();
  }

  /// Null clears the city.
  void chooseCity(String? value) {
    _city = value;
    _notify();
  }

  // ---------- Photos ----------

  /// The photo to show for [kind]: a new pick, the saved one, or null
  /// (default avatar / plain cover).
  File? photoFor(ProfilePhotoKind kind) {
    final _PhotoChange? change = _changes[kind];
    if (change != null) {
      return change.remove ? null : File(change.photo!.path);
    }
    return _saved[kind];
  }

  bool hasPhoto(ProfilePhotoKind kind) => photoFor(kind) != null;

  /// "Remove photo": the photo goes on [save].
  void removePhoto(ProfilePhotoKind kind) {
    unawaited(_discardPick(kind));
    if (_saved[kind] == null) {
      _changes.remove(kind); // nothing saved: just drop the new pick
    } else {
      _changes[kind] = const _PhotoChange.remove();
    }
    _notify();
  }

  /// The message for a failed pick (camera/gallery denied, unreadable…).
  String? get photoError => switch (pickPhoto.result) {
    Error(error: PhotoException(:final error)) => error.message,
    Error() => 'This photo could not be used. Please try another one.',
    _ => null,
  };

  // ---------- Account ----------

  /// The account email (from sign-in, not editable here).
  String get email => _auth.currentUser?.email ?? _initial?.email ?? '';

  bool get emailVerified => _auth.currentUser?.emailVerified ?? false;

  /// Google-only: email shows "Managed by Google", no change email, no
  /// Change password row.
  bool get googleOnly => _auth.currentUser?.googleOnly ?? false;

  bool get canChangeEmail => !googleOnly;
  bool get canChangePassword => !googleOnly;

  /// After [changeEmail] worked: "We sent a link to {new email}…".
  String? get emailLinkSentTo => _emailLinkSentTo;

  /// After [changePassword] worked.
  bool get passwordChanged => _passwordChanged;

  /// For Forgot password (14), passed as go_router `extra`.
  ForgotPasswordPrefill get forgotPasswordPrefill =>
      ForgotPasswordPrefill(email);

  // ---------- State ----------

  /// Something differs from what is saved (enables Save; Discard dialog).
  bool get dirty {
    final UserProfile? p = _initial;
    if (p == null) return false;
    return _name.trim() != p.name ||
        fields.normalizedPhone(_phone) != p.phone ||
        _city != p.city ||
        _changes.isNotEmpty;
  }

  bool get canSave => dirty && !save.running && !loading;

  /// True once [save] worked (close the screen).
  bool get saved => save.completed;

  /// The last failed action's message, or null.
  String? get error =>
      messageFor(save.result ?? changeEmail.result ?? changePassword.result);

  // ---------- Loading ----------

  void _start() {
    final String? uid = _auth.currentUser?.uid;
    if (uid == null) return;
    _sub = _users.watchProfile(uid).listen((ProfileState state) {
      if (state is! ProfilePresent || _initial != null) return;
      // Only the first value fills the form; later changes don't overwrite
      // what the user is typing.
      _initial = state.profile;
      _name = state.profile.name;
      _phone = state.profile.phone ?? '';
      _city = state.profile.city;
      _notify();
    });
    unawaited(_loadPhotos(uid));
  }

  Future<void> _loadPhotos(String uid) async {
    for (final ProfilePhotoKind kind in ProfilePhotoKind.values) {
      try {
        _saved[kind] = await _photos.profilePhotoFor(uid, kind);
      } on Object {
        _saved[kind] = null;
      }
    }
    _notify();
  }

  // ---------- Actions ----------

  Future<Result<void>> _pickPhoto(PhotoPick pick) async {
    final PreparedPhoto? photo;
    try {
      photo = await _picker.pick(pick.source);
    } on PhotoException catch (error) {
      return Result.error(error);
    }
    if (photo == null) return const Result.ok(null); // closed the picker
    await _discardPick(pick.kind);
    _changes[pick.kind] = _PhotoChange.replace(photo);
    _notify();
    return const Result.ok(null);
  }

  Future<void> _discardPick(ProfilePhotoKind kind) async {
    final PreparedPhoto? old = _changes[kind]?.photo;
    if (old != null) await _picker.discard(old);
  }

  Future<Result<void>> _save() async {
    final String? uid = _auth.currentUser?.uid;
    if (uid == null) {
      return const Result.error(AuthException(AuthError.accountGone));
    }
    _nameError = _name.trim().isEmpty ? 'Please enter your name.' : null;
    _phoneError = fields.phoneError(_phone);
    if (_nameError != null || _phoneError != null) {
      _notify();
      return const Result.error(AuthException(AuthError.invalidProfile));
    }
    final Result<void> result = await _users.updateProfile(
      uid: uid,
      name: _name,
      phone: _phone,
      city: _city,
    );
    if (result is Error<void>) return result;
    for (final MapEntry<ProfilePhotoKind, _PhotoChange> e in [
      ..._changes.entries,
    ]) {
      try {
        if (e.value.remove) {
          await _photos.deleteProfilePhoto(uid, e.key);
        } else {
          await _photos.saveProfilePhoto(uid, e.key, e.value.photo!);
          await _picker.discard(e.value.photo!);
        }
        _changes.remove(e.key);
      } on Object {
        return const Result.error(AuthException(AuthError.unknown));
      }
    }
    return const Result.ok(null);
  }

  Future<Result<void>> _changeEmail(String newEmail) async {
    if (!Validators.looksLikeEmail(newEmail)) {
      return const Result.error(AuthException(AuthError.invalidProfile));
    }
    if (!await _auth.signedInRecently()) {
      return const Result.error(AuthException(AuthError.needsRecentLogin));
    }
    final Result<void> result = await _auth.changeEmail(newEmail);
    if (result is Ok<void>) _emailLinkSentTo = newEmail.trim();
    return result;
  }

  Future<Result<void>> _changePassword(String newPassword) async {
    if (!Validators.meetsPasswordPolicy(newPassword)) {
      return const Result.error(AuthException(AuthError.weakPassword));
    }
    if (!await _auth.signedInRecently()) {
      return const Result.error(AuthException(AuthError.needsRecentLogin));
    }
    final Result<void> result = await _auth.changePassword(newPassword);
    if (result is Ok<void>) _passwordChanged = true;
    return result;
  }

  /// "Discard changes?" → Discard: drops picked photos that were never
  /// saved. Call before closing the screen without saving.
  Future<void> discardChanges() async {
    for (final ProfilePhotoKind kind in ProfilePhotoKind.values) {
      await _discardPick(kind);
    }
    _changes.clear();
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    save.dispose();
    pickPhoto.dispose();
    changeEmail.dispose();
    changePassword.dispose();
    super.dispose();
  }
}
