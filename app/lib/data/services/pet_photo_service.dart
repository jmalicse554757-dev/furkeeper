import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

/// Where a new photo comes from.
enum PhotoSource { gallery, camera }

/// A picked photo, already re-encoded (JPG, longest side ≤ 1024 px, no
/// EXIF, ≤ 5 MB) in a temp file. Save it with [PetPhotoService.save] or
/// throw it away with [PetPhotoService.discard].
class PreparedPhoto {
  const PreparedPhoto(this.path);

  /// A temp file path. Its name is a timestamp, never a pet name.
  final String path;
}

enum PhotoError {
  tooLarge,
  unreadable,
  cameraDenied,
  galleryDenied,
  unknown;

  String get message => switch (this) {
    tooLarge => 'This photo is too big. Please choose another one.',
    unreadable => "Couldn't open this photo. Please choose another one.",
    cameraDenied => 'Allow camera access in Settings to take a photo.',
    galleryDenied => 'Allow photo access in Settings to choose a photo.',
    unknown => 'Something went wrong. Please try again.',
  };
}

class PhotoException implements Exception {
  const PhotoException(this.error);

  final PhotoError error;

  @override
  String toString() => 'PhotoException(${error.name})';
}

/// Pet photos on this phone (Phase 1 has no Cloud Storage):
/// `<app documents>/pets/{petId}.jpg`, named after the random pet id.
abstract interface class PetPhotoService {
  /// Picks and prepares a photo. Null = the user cancelled.
  /// Throws [PhotoException].
  Future<PreparedPhoto?> pick(PhotoSource source);

  /// Deletes a prepared photo that won't be saved.
  Future<void> discard(PreparedPhoto photo);

  /// Copies [photo] to the pet's file, replacing any old one. The prepared
  /// temp file stays until [discard] (so a failed save can be retried).
  Future<void> save(String petId, PreparedPhoto photo);

  /// Deletes the pet's photo, if any.
  Future<void> delete(String petId);

  /// The pet's photo file, or null when it has none.
  Future<File?> fileFor(String petId);
}

/// Health record photos on this phone (BR-16, up to 3 per record):
/// `<app documents>/pets/{petId}/records/{recordId}_{n}.jpg`. Pick and
/// discard them with [PetPhotoService].
abstract interface class RecordPhotoService {
  /// The record's photos, oldest first.
  Future<List<File>> recordPhotos(String petId, String recordId);

  /// Copies [photo] in as the record's newest photo. The prepared temp file
  /// stays until [PetPhotoService.discard].
  Future<void> addRecordPhoto(
    String petId,
    String recordId,
    PreparedPhoto photo,
  );

  /// Deletes one of the record's photos (a file from [recordPhotos]).
  Future<void> deleteRecordPhoto(String petId, String recordId, File photo);

  /// Deletes every photo of the record.
  Future<void> deleteRecordPhotos(String petId, String recordId);

  /// Deletes every record photo of the pet (delete pet, BR-09).
  Future<void> deletePetRecordPhotos(String petId);
}

// ---------- Ports to the plugins (fakes in tests) ----------

/// Opens the gallery or camera; returns the picked file's path, or null
/// when cancelled.
/// M10 Edit profile (30): which profile picture.
enum ProfilePhotoKind { profile, cover }

/// M10: profile and cover photos, on the phone only like pet photos
/// (users/{uid} stores no path, logged Nov 28). Picking uses
/// [PetPhotoService.pick] (same ≤ 1024 px, EXIF-free JPG pipeline).
abstract interface class ProfilePhotoService {
  /// Keeps [photo] as the [kind] photo of [uid] (replaces the old one).
  Future<void> saveProfilePhoto(
    String uid,
    ProfilePhotoKind kind,
    PreparedPhoto photo,
  );

  /// The saved file, or null when there is none.
  Future<File?> profilePhotoFor(String uid, ProfilePhotoKind kind);

  Future<void> deleteProfilePhoto(String uid, ProfilePhotoKind kind);
}

abstract interface class PhotoPickerPort {
  Future<String?> pick(PhotoSource source);
}

/// One re-encode request.
class CompressRequest {
  const CompressRequest({
    required this.sourcePath,
    required this.targetPath,
    required this.minSide,
    required this.quality,
  });

  final String sourcePath;
  final String targetPath;

  /// Both minWidth and minHeight (see [targetMinSide]).
  final int minSide;
  final int quality;

  /// Always false: GPS and camera data never leave the original file.
  bool get keepExif => false;
}

/// Writes [CompressRequest.targetPath] as JPG; false when it couldn't.
abstract interface class PhotoCompressorPort {
  Future<bool> compress(CompressRequest request);
}

/// The image's pixel size, or null when it can't be read.
typedef ImageSizeReader = Future<({int width, int height})?> Function(
  String path,
);

/// The longest side a saved photo may have.
const int maxPhotoSide = 1024;

/// The most bytes a saved photo may have.
const int maxPhotoBytes = 5 * 1024 * 1024;

/// The JPG quality of the first try, and of the one retry when the first
/// result is over [maxPhotoBytes].
const int photoQuality = 85;
const int photoRetryQuality = 60;

/// The minWidth/minHeight to give flutter_image_compress so the longest
/// side ends at [maxPhotoSide], whatever the EXIF rotation.
///
/// The plugin scales by `max(1, min(w / minW, h / minH))`; with
/// minW == minH == shortest × 1024 / longest that is longest / 1024. It
/// never scales up, so a small photo keeps its size.
int targetMinSide(int width, int height) {
  final int longest = width > height ? width : height;
  final int shortest = width > height ? height : width;
  if (longest <= maxPhotoSide) return shortest;
  return (shortest * maxPhotoSide / longest).floor().clamp(1, maxPhotoSide);
}

class LocalPetPhotoService
    implements PetPhotoService, RecordPhotoService, ProfilePhotoService {
  LocalPetPhotoService({
    required this._picker,
    required this._compressor,
    required this._readSize,
    required this._documentsDir,
    required this._cacheDir,
    DateTime Function()? now,
    void Function(String message)? log,
  }) : _now = now ?? DateTime.now,
       _log = log ?? _debugLog;

  /// The real plugins.
  factory LocalPetPhotoService.device() => LocalPetPhotoService(
    picker: ImagePickerPort(),
    compressor: FlutterImageCompressPort(),
    readSize: readImageSize,
    documentsDir: getApplicationDocumentsDirectory,
    cacheDir: getTemporaryDirectory,
  );

  static void _debugLog(String message) => debugPrint(message);

  final PhotoPickerPort _picker;
  final PhotoCompressorPort _compressor;
  final ImageSizeReader _readSize;
  final Future<Directory> Function() _documentsDir;

  /// The app's cache folder (image_picker puts its copies here too).
  final Future<Directory> Function() _cacheDir;
  final DateTime Function() _now;

  /// Never logs paths or names (15.7).
  final void Function(String message) _log;

  /// Prepared photos older than this are left over (app closed mid-form).
  static const Duration staleAfter = Duration(hours: 1);

  Future<Directory> _tempDir() async {
    final Directory dir = Directory(
      '${(await _cacheDir()).path}${Platform.pathSeparator}pet_photos',
    );
    return dir.create(recursive: true);
  }

  Future<Directory> _photosDir() async {
    final Directory dir = Directory(
      '${(await _documentsDir()).path}${Platform.pathSeparator}pets',
    );
    return dir.create(recursive: true);
  }

  File _photoFile(Directory dir, String petId) =>
      File('${dir.path}${Platform.pathSeparator}$petId.jpg');

  Future<void> _deleteQuietly(String path) async {
    try {
      final File file = File(path);
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      _log('Could not delete a photo file');
    }
  }

  Future<void> _clearStale(Directory temp) async {
    final DateTime cutoff = _now().subtract(staleAfter);
    await for (final FileSystemEntity entity in temp.list()) {
      if (entity is! File) continue;
      if ((await entity.lastModified()).isBefore(cutoff)) {
        await _deleteQuietly(entity.path);
      }
    }
  }

  @override
  Future<PreparedPhoto?> pick(PhotoSource source) async {
    final Directory temp = await _tempDir();
    await _clearStale(temp);

    final String? picked;
    try {
      picked = await _picker.pick(source);
    } on PlatformException catch (error) {
      _log('Photo pick failed (${error.code})');
      throw PhotoException(switch (error.code) {
        'camera_access_denied' => PhotoError.cameraDenied,
        'photo_access_denied' => PhotoError.galleryDenied,
        _ => PhotoError.unknown,
      });
    }
    if (picked == null) return null;

    final String target =
        '${temp.path}${Platform.pathSeparator}'
        '${_now().microsecondsSinceEpoch}.jpg';
    try {
      final ({int width, int height})? size = await _readSize(picked);
      if (size == null) throw const PhotoException(PhotoError.unreadable);
      final int minSide = targetMinSide(size.width, size.height);

      for (final int quality in [photoQuality, photoRetryQuality]) {
        final bool ok = await _compressor.compress(
          CompressRequest(
            sourcePath: picked,
            targetPath: target,
            minSide: minSide,
            quality: quality,
          ),
        );
        if (!ok || !await File(target).exists()) {
          throw const PhotoException(PhotoError.unreadable);
        }
        if (await File(target).length() <= maxPhotoBytes) {
          return PreparedPhoto(target);
        }
      }
      throw const PhotoException(PhotoError.tooLarge);
    } on PhotoException catch (error) {
      _log('Photo not usable (${error.error.name})');
      await _deleteQuietly(target);
      rethrow;
    } on FileSystemException {
      _log('Photo not usable (file error)');
      await _deleteQuietly(target);
      throw const PhotoException(PhotoError.unknown);
    } finally {
      // image_picker's copy lives in our cache; the original is never
      // touched.
      if (picked.startsWith((await _cacheDir()).path)) {
        await _deleteQuietly(picked);
      }
    }
  }

  @override
  Future<void> discard(PreparedPhoto photo) => _deleteQuietly(photo.path);

  @override
  Future<void> save(String petId, PreparedPhoto photo) async {
    final Directory dir = await _photosDir();
    await File(photo.path).copy(_photoFile(dir, petId).path);
  }

  @override
  Future<void> delete(String petId) async =>
      _deleteQuietly(_photoFile(await _photosDir(), petId).path);

  @override
  Future<File?> fileFor(String petId) async {
    final File file = _photoFile(await _photosDir(), petId);
    return await file.exists() ? file : null;
  }

  // ---------- Profile and cover photos (M10) ----------

  Future<Directory> _profileDir() async {
    final Directory dir = Directory(
      '${(await _documentsDir()).path}${Platform.pathSeparator}profile',
    );
    return dir.create(recursive: true);
  }

  File _profileFile(Directory dir, String uid, ProfilePhotoKind kind) => File(
    '${dir.path}${Platform.pathSeparator}$uid'
    '${kind == ProfilePhotoKind.cover ? '_cover' : ''}.jpg',
  );

  @override
  Future<void> saveProfilePhoto(
    String uid,
    ProfilePhotoKind kind,
    PreparedPhoto photo,
  ) async {
    final Directory dir = await _profileDir();
    await File(photo.path).copy(_profileFile(dir, uid, kind).path);
  }

  @override
  Future<File?> profilePhotoFor(String uid, ProfilePhotoKind kind) async {
    final File file = _profileFile(await _profileDir(), uid, kind);
    return await file.exists() ? file : null;
  }

  @override
  Future<void> deleteProfilePhoto(String uid, ProfilePhotoKind kind) async =>
      _deleteQuietly(_profileFile(await _profileDir(), uid, kind).path);

  // ---------- Record photos ----------

  Future<Directory> _petRecordsDir(String petId) async => Directory(
    '${(await _photosDir()).path}${Platform.pathSeparator}$petId'
    '${Platform.pathSeparator}records',
  );

  @override
  Future<List<File>> recordPhotos(String petId, String recordId) async {
    final Directory dir = await _petRecordsDir(petId);
    if (!await dir.exists()) return const [];
    final List<File> files = [
      await for (final FileSystemEntity entity in dir.list())
        if (entity is File &&
            _baseName(entity.path).startsWith('${recordId}_') &&
            entity.path.endsWith('.jpg'))
          entity,
    ];
    files.sort((a, b) => _baseName(a.path).compareTo(_baseName(b.path)));
    return files;
  }

  static String _baseName(String path) =>
      path.substring(path.lastIndexOf(Platform.pathSeparator) + 1);

  @override
  Future<void> addRecordPhoto(
    String petId,
    String recordId,
    PreparedPhoto photo,
  ) async {
    final Directory dir = await (await _petRecordsDir(petId))
        .create(recursive: true);
    // A sortable time stamp, so the order stays oldest → newest.
    final String n = _now().microsecondsSinceEpoch.toString().padLeft(17, '0');
    await File(photo.path)
        .copy('${dir.path}${Platform.pathSeparator}${recordId}_$n.jpg');
  }

  @override
  Future<void> deleteRecordPhoto(
    String petId,
    String recordId,
    File photo,
  ) async {
    // Only a file of this record, never any other path.
    for (final File file in await recordPhotos(petId, recordId)) {
      if (file.path == photo.path) await _deleteQuietly(file.path);
    }
  }

  @override
  Future<void> deleteRecordPhotos(String petId, String recordId) async {
    for (final File file in await recordPhotos(petId, recordId)) {
      await _deleteQuietly(file.path);
    }
  }

  @override
  Future<void> deletePetRecordPhotos(String petId) async {
    final Directory dir = Directory(
      '${(await _photosDir()).path}${Platform.pathSeparator}$petId',
    );
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } on FileSystemException {
      _log('Could not delete record photos');
    }
  }
}

// ---------- Real plugin adapters ----------

class ImagePickerPort implements PhotoPickerPort {
  final ImagePicker _picker = ImagePicker();

  @override
  Future<String?> pick(PhotoSource source) async {
    final XFile? file = await _picker.pickImage(
      source: source == PhotoSource.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      requestFullMetadata: false,
    );
    return file?.path;
  }
}

class FlutterImageCompressPort implements PhotoCompressorPort {
  @override
  Future<bool> compress(CompressRequest request) async {
    try {
      final XFile? result = await FlutterImageCompress.compressAndGetFile(
        request.sourcePath,
        request.targetPath,
        minWidth: request.minSide,
        minHeight: request.minSide,
        quality: request.quality,
        format: CompressFormat.jpeg,
        keepExif: request.keepExif,
      );
      return result != null;
    } on Object {
      return false; // unsupported or broken image
    }
  }
}

/// Reads only the image header (no full decode).
Future<({int width, int height})?> readImageSize(String path) async {
  try {
    final ui.ImmutableBuffer buffer = await ui.ImmutableBuffer.fromFilePath(
      path,
    );
    final ui.ImageDescriptor descriptor = await ui.ImageDescriptor.encoded(
      buffer,
    );
    final ({int width, int height}) size = (
      width: descriptor.width,
      height: descriptor.height,
    );
    descriptor.dispose();
    buffer.dispose();
    return size;
  } on Object {
    return null;
  }
}
