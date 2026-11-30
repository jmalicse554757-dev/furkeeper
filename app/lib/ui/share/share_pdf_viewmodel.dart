import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/record/record_repository.dart';
import 'package:furkeeper/data/repositories/user/user_repository.dart';
import 'package:furkeeper/data/services/file_share_service.dart';
import 'package:furkeeper/ui/profile/relogin_viewmodel.dart';
import 'package:furkeeper/ui/share/share_pdf_renderer.dart';
import 'package:furkeeper/utils/command.dart';
import 'package:furkeeper/utils/result.dart';
import 'package:furkeeper/utils/share_pdf_content.dart';

/// Share with vet (24), BR-04/25/26. The owner picks the parts (phone off
/// by default), sees a preview, and shares one PDF built on the phone
/// through the Android share sheet; FurKeeper keeps no copy. Guide
/// suggestions are never in it. Screen 24 builds only from this class
/// (Codex C11); the PDF layout is a [SharePdfRenderer].
class SharePdfViewModel extends ChangeNotifier {
  SharePdfViewModel({
    required this.petId,
    required this._auth,
    required this._users,
    required this._pets,
    required this._records,
    required this._renderer,
    required this._share,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    share = Command0<void>(_shareNow)..addListener(notifyListeners);
    resendVerification = Command0<void>(_resend)..addListener(notifyListeners);
    _start();
  }

  /// From the route (`/records/:petId/:recordId/share`).
  final String petId;

  final AuthRepository _auth;
  final UserRepository _users;
  final PetRepository _pets;
  final RecordRepository _records;
  final SharePdfRenderer _renderer;
  final FileShareService _share;
  final DateTime Function() _now;

  StreamSubscription<PetsState>? _petsSub;
  StreamSubscription<RecordsState>? _recordsSub;
  StreamSubscription<ProfileState>? _profileSub;
  Pet? _pet;
  bool _petsKnown = false;
  bool _recordsKnown = false;
  List<PetRecord> _list = const [];
  UserProfile? _profile;
  SharePdfOptions _options = const SharePdfOptions();
  bool _disposed = false;

  // ---------- Commands ----------

  /// "Share PDF": BR-04 verified email (checked fresh) → build → render →
  /// Android share sheet. Errors: emailNotVerified (show the verify
  /// notice + [resendVerification]), invalidProfile (nothing picked),
  /// unknown.
  late final Command0<void> share;

  /// "Resend link" on the BR-04 notice.
  late final Command0<void> resendVerification;

  // ---------- What the screen shows ----------

  /// Until the pet, its records and the profile are known.
  bool get loading => !_petsKnown || !_recordsKnown || _profile == null;

  /// The pet was deleted (or the link is old): show "no longer here".
  bool get missing => _petsKnown && _pet == null;

  String get petName => _pet?.name ?? '';

  /// The switches to show, in order. "My phone number" only when the
  /// profile has a phone.
  List<SharePdfPart> get parts => [
    for (final SharePdfPart p in SharePdfPart.values)
      if (p != SharePdfPart.ownerPhone || hasPhone) p,
  ];

  bool isOn(SharePdfPart part) => _options.includes(part);

  void setPart(SharePdfPart part, bool on) {
    _options = _options.withPart(part, on);
    _notify();
  }

  /// The owner has a phone in Edit profile.
  bool get hasPhone => (_profile?.phone ?? '').isNotEmpty;

  /// Records per section (suggestions not counted), for "Vaccines · 4".
  int countFor(SharePdfPart part) => [
    for (final PetRecord r in _list)
      if (!r.suggested && sectionOf(r.type) == part) r,
  ].length;

  /// Share is possible: loaded, pet there, something picked.
  bool get canShare =>
      !loading && !missing && _options.hasContent && !share.running;

  /// What the PDF will hold (the on-screen preview uses the same).
  SharePdfContent? get preview {
    final Pet? pet = _pet;
    final UserProfile? profile = _profile;
    if (pet == null || profile == null) return null;
    return buildSharePdfContent(
      pet: pet,
      records: _list,
      ownerName: profile.name,
      ownerPhone: profile.phone,
      options: _options,
      now: _now(),
    );
  }

  /// BR-04: false → "Verify your email to share PDFs" + Resend link.
  bool get emailVerified => _auth.currentUser?.emailVerified ?? false;

  /// True after the file went to the share sheet.
  bool get shared => share.completed;

  /// The last failed action's message, or null.
  String? get error => messageFor(share.result ?? resendVerification.result);

  // ---------- Loading ----------

  void _start() {
    _petsSub = _pets.watchPets().listen((PetsState state) {
      if (state is! PetsReady) return;
      _petsKnown = true;
      _pet = [
        for (final Pet p in state.pets)
          if (p.id == petId) p,
      ].firstOrNull;
      _notify();
    });
    _recordsSub = _records.watchRecords({petId}).listen((RecordsState state) {
      if (state is! RecordsReady) return;
      _recordsKnown = true;
      _list = state.byPet[petId] ?? const [];
      _notify();
    });
    final String? uid = _auth.currentUser?.uid;
    if (uid != null) {
      _profileSub = _users.watchProfile(uid).listen((ProfileState state) {
        if (state is ProfilePresent) {
          _profile = state.profile;
          _notify();
        }
      });
    }
  }

  // ---------- Actions ----------

  Future<Result<void>> _shareNow() async {
    // BR-04: the link may have been opened in the browser meanwhile.
    final Result<AppUser?> reloaded = await _auth.reloadUser();
    final AppUser? user = switch (reloaded) {
      Ok(:final value) => value,
      Error() => _auth.currentUser,
    };
    _notify();
    if (user == null) {
      return const Result.error(AuthException(AuthError.accountGone));
    }
    if (!user.emailVerified) {
      return const Result.error(AuthException(AuthError.emailNotVerified));
    }
    final SharePdfContent? content = preview;
    if (content == null || !_options.hasContent) {
      return const Result.error(AuthException(AuthError.invalidProfile));
    }
    try {
      final Uint8List bytes = await _renderer.render(content);
      await _share.shareBytes(
        fileName: sharePdfFileName(_now()),
        bytes: bytes,
        mimeType: 'application/pdf',
        subject: content.title,
      );
      return const Result.ok(null);
    } on Object {
      // Never log the content (15.7).
      debugPrint('Share PDF failed');
      return const Result.error(AuthException(AuthError.unknown));
    }
  }

  Future<Result<void>> _resend() => _auth.resendVerificationEmail();

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _petsSub?.cancel();
    _recordsSub?.cancel();
    _profileSub?.cancel();
    share.dispose();
    resendVerification.dispose();
    super.dispose();
  }
}
