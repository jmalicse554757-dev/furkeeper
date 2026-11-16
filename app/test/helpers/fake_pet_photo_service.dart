import 'dart:io';

import 'package:furkeeper/data/services/pet_photo_service.dart';

/// In-memory [PetPhotoService]: tracks which pets have a photo and logs
/// every step to [events] (shared with FakePetFirestoreService, so tests
/// can check the order).
class FakePetPhotoService implements PetPhotoService {
  FakePetPhotoService(this.events);

  final List<String> events;

  /// Pet id → the prepared photo saved for it.
  final Map<String, String> saved = {};

  /// Makes [save] throw.
  bool failSave = false;

  /// What [pick] returns.
  PreparedPhoto? next;

  /// Makes [pick] throw this.
  PhotoException? pickError;

  @override
  Future<PreparedPhoto?> pick(PhotoSource source) async {
    events.add('pick');
    final PhotoException? error = pickError;
    if (error != null) throw error;
    return next;
  }

  @override
  Future<void> discard(PreparedPhoto photo) async =>
      events.add('discard ${photo.path}');

  @override
  Future<void> save(String petId, PreparedPhoto photo) async {
    events.add('savePhoto $petId');
    if (failSave) throw const FileSystemException('disk full');
    saved[petId] = photo.path;
  }

  @override
  Future<void> delete(String petId) async {
    events.add('deletePhoto $petId');
    saved.remove(petId);
  }

  @override
  Future<File?> fileFor(String petId) async =>
      saved.containsKey(petId) ? File('pets/$petId.jpg') : null;
}
