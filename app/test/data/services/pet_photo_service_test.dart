import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/services/pet_photo_service.dart';

/// Picks a file the test made, or nothing (cancel), or throws.
class _FakePicker implements PhotoPickerPort {
  String? next;
  PlatformException? error;

  @override
  Future<String?> pick(PhotoSource source) async {
    final PlatformException? e = error;
    if (e != null) throw e;
    return next;
  }
}

/// Writes [bytesPerQuality] bytes for each quality and records requests.
class _FakeCompressor implements PhotoCompressorPort {
  final List<CompressRequest> requests = [];
  Map<int, int> bytesPerQuality = {photoQuality: 1000, photoRetryQuality: 900};
  bool ok = true;

  @override
  Future<bool> compress(CompressRequest request) async {
    requests.add(request);
    if (!ok) return false;
    await File(request.targetPath)
        .writeAsBytes(List<int>.filled(bytesPerQuality[request.quality]!, 0));
    return true;
  }
}

void main() {
  late Directory root;
  late Directory cache;
  late Directory documents;
  late _FakePicker picker;
  late _FakeCompressor compressor;
  late List<String> logs;
  ({int width, int height})? size;
  DateTime now = DateTime(2026, 11, 16, 9);

  LocalPetPhotoService service() => LocalPetPhotoService(
    picker: picker,
    compressor: compressor,
    readSize: (_) async => size,
    documentsDir: () async => documents,
    cacheDir: () async => cache,
    now: () => now,
    log: logs.add,
  );

  /// A picked file in the cache, like image_picker's copy.
  Future<String> pickedInCache() async {
    final File file = File('${cache.path}/image_picker_123.jpg');
    await file.writeAsBytes([1, 2, 3]);
    return file.path;
  }

  Directory tempDir() =>
      Directory('${cache.path}${Platform.pathSeparator}pet_photos');

  setUp(() async {
    root = await Directory.systemTemp.createTemp('fk_photos_');
    cache = await Directory('${root.path}/cache').create();
    documents = await Directory('${root.path}/documents').create();
    picker = _FakePicker();
    compressor = _FakeCompressor();
    logs = [];
    size = (width: 4000, height: 3000);
    now = DateTime(2026, 11, 16, 9);
  });

  tearDown(() => root.delete(recursive: true));

  group('targetMinSide (longest side 1024, never upscaled)', () {
    test('landscape and portrait give the same value', () {
      expect(targetMinSide(4000, 3000), 768);
      expect(targetMinSide(3000, 4000), 768);
    });

    test('a square photo', () {
      expect(targetMinSide(2048, 2048), 1024);
    });

    test('a small photo keeps its size', () {
      expect(targetMinSide(800, 600), 600);
      expect(targetMinSide(1024, 500), 500);
    });
  });

  group('pick', () {
    test('cancel → null, nothing left behind', () async {
      expect(await service().pick(PhotoSource.gallery), isNull);
      expect(compressor.requests, isEmpty);
      expect(tempDir().listSync(), isEmpty);
    });

    test(
      're-encodes to a temp JPG without EXIF and deletes the picked copy',
      () async {
        final String picked = await pickedInCache();
        picker.next = picked;

        final PreparedPhoto? photo = await service().pick(PhotoSource.camera);

        final CompressRequest request = compressor.requests.single;
        expect(request.sourcePath, picked);
        expect(request.minSide, 768);
        expect(request.quality, photoQuality);
        expect(request.keepExif, isFalse);
        expect(photo!.path, request.targetPath);
        expect(photo.path, startsWith(tempDir().path));
        expect(photo.path, endsWith('.jpg'));
        expect(File(photo.path).existsSync(), isTrue);
        expect(File(picked).existsSync(), isFalse);
      },
    );

    test('a picked file outside the cache is never deleted', () async {
      final File outside = File('${root.path}/original.jpg')
        ..writeAsBytesSync([1]);
      picker.next = outside.path;

      await service().pick(PhotoSource.gallery);

      expect(outside.existsSync(), isTrue);
    });

    test('over 5 MB → one retry at lower quality', () async {
      picker.next = await pickedInCache();
      compressor.bytesPerQuality = {
        photoQuality: maxPhotoBytes + 1,
        photoRetryQuality: maxPhotoBytes,
      };

      final PreparedPhoto? photo = await service().pick(PhotoSource.gallery);

      expect(compressor.requests.map((r) => r.quality), [
        photoQuality,
        photoRetryQuality,
      ]);
      expect(File(photo!.path).lengthSync(), maxPhotoBytes);
    });

    test('still over 5 MB → tooLarge, temp file removed', () async {
      picker.next = await pickedInCache();
      compressor.bytesPerQuality = {
        photoQuality: maxPhotoBytes + 2,
        photoRetryQuality: maxPhotoBytes + 1,
      };

      await expectLater(
        service().pick(PhotoSource.gallery),
        throwsA(
          isA<PhotoException>().having(
            (e) => e.error,
            'error',
            PhotoError.tooLarge,
          ),
        ),
      );
      expect(tempDir().listSync(), isEmpty);
      expect(logs.single, 'Photo not usable (tooLarge)');
    });

    test('unreadable size or failed re-encode → unreadable', () async {
      picker.next = await pickedInCache();
      size = null;
      await expectLater(
        service().pick(PhotoSource.gallery),
        throwsA(
          isA<PhotoException>().having(
            (e) => e.error,
            'error',
            PhotoError.unreadable,
          ),
        ),
      );

      size = (width: 10, height: 10);
      compressor.ok = false;
      picker.next = await pickedInCache();
      await expectLater(
        service().pick(PhotoSource.gallery),
        throwsA(
          isA<PhotoException>().having(
            (e) => e.error,
            'error',
            PhotoError.unreadable,
          ),
        ),
      );
      expect(tempDir().listSync(), isEmpty);
    });

    test('camera or photo access denied → a friendly error', () async {
      picker.error = PlatformException(code: 'camera_access_denied');
      await expectLater(
        service().pick(PhotoSource.camera),
        throwsA(
          isA<PhotoException>().having(
            (e) => e.error,
            'error',
            PhotoError.cameraDenied,
          ),
        ),
      );
      picker.error = PlatformException(code: 'photo_access_denied');
      await expectLater(
        service().pick(PhotoSource.gallery),
        throwsA(
          isA<PhotoException>().having(
            (e) => e.error,
            'error',
            PhotoError.galleryDenied,
          ),
        ),
      );
    });

    test('left-over temp photos older than 1 hour are cleaned up', () async {
      await tempDir().create(recursive: true);
      final File old = File('${tempDir().path}/old.jpg')..writeAsBytesSync([1]);
      final File fresh = File('${tempDir().path}/fresh.jpg')
        ..writeAsBytesSync([1]);
      old.setLastModifiedSync(DateTime(2026, 11, 16, 7));
      fresh.setLastModifiedSync(DateTime(2026, 11, 16, 8, 30));

      await service().pick(PhotoSource.gallery); // cancelled

      expect(old.existsSync(), isFalse);
      expect(fresh.existsSync(), isTrue);
    });

    test('logs never hold paths', () async {
      picker.next = await pickedInCache();
      size = null;
      await expectLater(service().pick(PhotoSource.gallery), throwsA(anything));
      for (final String line in logs) {
        expect(line, isNot(contains(root.path)));
        expect(line, isNot(contains('.jpg')));
      }
    });
  });

  group('files', () {
    Future<PreparedPhoto> prepared() async {
      picker.next = await pickedInCache();
      return (await service().pick(PhotoSource.gallery))!;
    }

    test('save copies to pets/{petId}.jpg; the temp file stays', () async {
      final PreparedPhoto photo = await prepared();
      await service().save('Pet1aaaaaaaaaaaaaaaa', photo);

      final File? file = await service().fileFor('Pet1aaaaaaaaaaaaaaaa');
      expect(
        file!.path,
        endsWith('pets${Platform.pathSeparator}Pet1aaaaaaaaaaaaaaaa.jpg'),
      );
      expect(file.path, startsWith(documents.path));
      expect(File(photo.path).existsSync(), isTrue);
    });

    test('save replaces an old photo', () async {
      final PreparedPhoto first = await prepared();
      await service().save('p1', first);
      compressor.bytesPerQuality = {photoQuality: 42, photoRetryQuality: 1};
      final PreparedPhoto second = await prepared();
      await service().save('p1', second);

      expect((await service().fileFor('p1'))!.lengthSync(), 42);
    });

    test('delete removes it; fileFor is null without a photo', () async {
      await service().save('p1', await prepared());
      await service().delete('p1');
      expect(await service().fileFor('p1'), isNull);
      await service().delete('p1'); // no file: no error
    });

    test('discard removes the temp file', () async {
      final PreparedPhoto photo = await prepared();
      await service().discard(photo);
      expect(File(photo.path).existsSync(), isFalse);
    });
  });

  group('profile and cover photos (M10, phone only)', () {
    Future<PreparedPhoto> prepared() async {
      picker.next = await pickedInCache();
      return (await service().pick(PhotoSource.gallery))!;
    }

    test('saved as profile/{uid}.jpg and profile/{uid}_cover.jpg', () async {
      await service().saveProfilePhoto(
        'u1',
        ProfilePhotoKind.profile,
        await prepared(),
      );
      await service().saveProfilePhoto(
        'u1',
        ProfilePhotoKind.cover,
        await prepared(),
      );
      final String sep = Platform.pathSeparator;
      expect(
        (await service().profilePhotoFor('u1', ProfilePhotoKind.profile))!.path,
        endsWith('profile${sep}u1.jpg'),
      );
      final File cover = (await service().profilePhotoFor(
        'u1',
        ProfilePhotoKind.cover,
      ))!;
      expect(cover.path, endsWith('profile${sep}u1_cover.jpg'));
      expect(cover.path, startsWith(documents.path));
    });

    test('one user\'s photos never show for another', () async {
      await service().saveProfilePhoto(
        'u1',
        ProfilePhotoKind.profile,
        await prepared(),
      );
      expect(
        await service().profilePhotoFor('u2', ProfilePhotoKind.profile),
        isNull,
      );
    });

    test('delete removes only that photo; deleting twice is fine', () async {
      await service().saveProfilePhoto(
        'u1',
        ProfilePhotoKind.profile,
        await prepared(),
      );
      await service().saveProfilePhoto(
        'u1',
        ProfilePhotoKind.cover,
        await prepared(),
      );
      await service().deleteProfilePhoto('u1', ProfilePhotoKind.profile);
      await service().deleteProfilePhoto('u1', ProfilePhotoKind.profile);
      expect(
        await service().profilePhotoFor('u1', ProfilePhotoKind.profile),
        isNull,
      );
      expect(
        await service().profilePhotoFor('u1', ProfilePhotoKind.cover),
        isNotNull,
      );
    });
  });

  group('record photos (BR-16)', () {
    Future<PreparedPhoto> prepared(String name) async {
      final File file = File('${root.path}/$name')..writeAsBytesSync([7]);
      return PreparedPhoto(file.path);
    }

    test('saved under pets/{petId}/records, oldest first', () async {
      final LocalPetPhotoService s = service();
      await s.addRecordPhoto('p1', 'r1', await prepared('a.jpg'));
      now = now.add(const Duration(seconds: 1));
      await s.addRecordPhoto('p1', 'r1', await prepared('b.jpg'));
      await s.addRecordPhoto('p1', 'r2', await prepared('c.jpg'));
      final List<File> files = await s.recordPhotos('p1', 'r1');
      expect(files, hasLength(2));
      expect(
        files.first.path,
        contains(
          'pets${Platform.pathSeparator}p1${Platform.pathSeparator}records',
        ),
      );
      expect(files.first.path, contains('r1_'));
      expect(await s.recordPhotos('p1', 'r9'), isEmpty);
      expect(await s.recordPhotos('p9', 'r1'), isEmpty);
    });

    test('delete one, all of a record, or all of a pet', () async {
      final LocalPetPhotoService s = service();
      await s.addRecordPhoto('p1', 'r1', await prepared('a.jpg'));
      now = now.add(const Duration(seconds: 1));
      await s.addRecordPhoto('p1', 'r1', await prepared('b.jpg'));
      await s.addRecordPhoto('p1', 'r2', await prepared('c.jpg'));

      final File first = (await s.recordPhotos('p1', 'r1')).first;
      await s.deleteRecordPhoto('p1', 'r1', first);
      expect(await s.recordPhotos('p1', 'r1'), hasLength(1));

      await s.deleteRecordPhotos('p1', 'r1');
      expect(await s.recordPhotos('p1', 'r1'), isEmpty);
      expect(await s.recordPhotos('p1', 'r2'), hasLength(1));

      await s.deletePetRecordPhotos('p1');
      expect(await s.recordPhotos('p1', 'r2'), isEmpty);
    });

    test('deleteRecordPhoto never deletes a file of another record', () async {
      final LocalPetPhotoService s = service();
      await s.addRecordPhoto('p1', 'r2', await prepared('c.jpg'));
      final File other = (await s.recordPhotos('p1', 'r2')).single;
      await s.deleteRecordPhoto('p1', 'r1', other);
      expect(other.existsSync(), isTrue);
    });

    test('the pet photo stays when its record photos go', () async {
      final LocalPetPhotoService s = service();
      await s.save('p1', await prepared('pet.jpg'));
      await s.addRecordPhoto('p1', 'r1', await prepared('a.jpg'));
      await s.deletePetRecordPhotos('p1');
      expect(await s.fileFor('p1'), isNotNull);
    });
  });
}
