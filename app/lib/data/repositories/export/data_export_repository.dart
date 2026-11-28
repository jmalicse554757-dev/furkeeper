import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/data/services/export_firestore_service.dart';
import 'package:furkeeper/data/services/file_share_service.dart';
import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/data/services/service_exception.dart';
import 'package:furkeeper/utils/data_export.dart';
import 'package:furkeeper/utils/deadline.dart';
import 'package:furkeeper/utils/manila_day.dart';
import 'package:furkeeper/utils/result.dart';

/// Download my data (Privacy and your data 28, BR-35).
abstract class DataExportRepository {
  /// Verified email (BR-04) → sign-in in the last 5 minutes (15.4 #4) →
  /// once a day (counter `exports`) → one JSON built on the phone →
  /// Android share sheet; FurKeeper keeps no copy. The file is built before
  /// the day's export is used up, so a failed build costs nothing.
  /// Errors (AuthException): notSignedIn → accountGone, emailNotVerified,
  /// needsRecentLogin, exportLimit, needsOnline, timeout, unknown.
  Future<Result<void>> downloadMyData();
}

class DataExportRepositoryFirestore implements DataExportRepository {
  DataExportRepositoryFirestore({
    required this._auth,
    required this._service,
    required this._petPhotos,
    required this._recordPhotos,
    required this._share,
    this.actionLimit = accountActionLimit,
    DateTime Function()? now,
    void Function(String message)? log,
  }) : _now = now ?? DateTime.now,
       _log = log ?? debugPrint;

  final AuthRepository _auth;
  final ExportFirestoreService _service;
  final PetPhotoService _petPhotos;
  final RecordPhotoService _recordPhotos;
  final FileShareService _share;
  final Duration actionLimit;
  final DateTime Function() _now;

  /// Step names and error codes only, never data (15.7).
  final void Function(String message) _log;

  static String _name(String path) => path.split(RegExp(r'[\\/]')).last;

  Future<ExportPhotos> _photoNames(ExportSnapshot data) async {
    final Map<String, String> pets = {};
    final Map<String, List<String>> records = {};
    for (final ExportPet p in data.pets) {
      try {
        final File? photo = await _petPhotos.fileFor(p.pet.id);
        if (photo != null) pets[p.pet.id] = _name(photo.path);
        for (final ExportDoc r in p.records) {
          final List<File> files = await _recordPhotos.recordPhotos(
            p.pet.id,
            r.id,
          );
          if (files.isNotEmpty) {
            records['${p.pet.id}/${r.id}'] = [
              for (final File f in files) _name(f.path),
            ];
          }
        }
      } on Object {
        // A photo that can't be read is just left out of the list.
      }
    }
    return ExportPhotos(pets: pets, records: records);
  }

  @override
  Future<Result<void>> downloadMyData() async {
    // BR-04: a fresh look at emailVerified (the link may have just been
    // opened), then a new token so the Rules see it too.
    final Result<AppUser?> reloaded = await _auth.reloadUser();
    final AppUser? user = switch (reloaded) {
      Ok(:final value) => value,
      Error() => _auth.currentUser,
    };
    if (user == null) {
      return const Result.error(AuthException(AuthError.accountGone));
    }
    if (!user.emailVerified) {
      return const Result.error(AuthException(AuthError.emailNotVerified));
    }
    if (!await _auth.signedInRecently()) {
      return const Result.error(AuthException(AuthError.needsRecentLogin));
    }

    final Result<String> built = await timedAccountAction(
      'exportBuild',
      actionLimit,
      (Deadline deadline) async {
        try {
          await deadline.run(_auth.refreshToken());
          final String counterId = dailyCounterId(user.uid, _now());
          if (await deadline.run(_service.exportsToday(counterId)) >= 1) {
            return const Result.error(AuthException(AuthError.exportLimit));
          }
          final ExportSnapshot data = await deadline.run(
            _service.read(user.uid),
          );
          final String json = buildDataExport(
            exportedAt: _now(),
            data: data,
            photos: await _photoNames(data),
          );
          await deadline.run(_service.bumpExports(counterId));
          return Result.ok(json);
        } on ServiceException catch (error) {
          _log('Data export failed (${error.code})');
          return Result.error(
            AuthException(switch (error.code) {
              'unavailable' => AuthError.needsOnline,
              // Checked above, so a refusal now is the 5-minute window.
              'permission-denied' => AuthError.needsRecentLogin,
              _ => AuthError.unknown,
            }),
          );
        }
      },
    );
    switch (built) {
      case Error(:final error):
        return Result.error(error);
      case Ok(:final value):
        try {
          await _share.shareText(
            fileName: exportFileName(_now()),
            content: value,
            mimeType: 'application/json',
            subject: 'My FurKeeper data',
          );
          return const Result.ok(null);
        } on Object catch (error) {
          _log('Data export share failed (${error.runtimeType})');
          return const Result.error(AuthException(AuthError.unknown));
        }
    }
  }
}
