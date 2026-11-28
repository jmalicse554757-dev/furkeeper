import 'dart:io';

import 'package:furkeeper/data/services/pet_photo_service.dart';

/// In-memory [ProfilePhotoService]: "uid/kind" → saved photo path.
class FakeProfilePhotoService implements ProfilePhotoService {
  FakeProfilePhotoService([Map<String, String>? saved]) : saved = {...?saved};

  final Map<String, String> saved;

  /// Makes the next save throw (disk full).
  bool failSave = false;

  static String key(String uid, ProfilePhotoKind kind) => '$uid/${kind.name}';

  @override
  Future<void> saveProfilePhoto(
    String uid,
    ProfilePhotoKind kind,
    PreparedPhoto photo,
  ) async {
    if (failSave) {
      failSave = false;
      throw const FileSystemException('disk full');
    }
    saved[key(uid, kind)] = photo.path;
  }

  @override
  Future<File?> profilePhotoFor(String uid, ProfilePhotoKind kind) async {
    final String? path = saved[key(uid, kind)];
    return path == null ? null : File(path);
  }

  @override
  Future<void> deleteProfilePhoto(String uid, ProfilePhotoKind kind) async =>
      saved.remove(key(uid, kind));
}
