import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Shares a file built on the phone through the Android share sheet
/// (BR-26, BR-35). No logic here. FurKeeper keeps no copy: its own temp
/// file is deleted as soon as the sheet closes, and the share plugin's
/// copy (cache/share_plus, needed while the other app reads it) is removed
/// by [clearLeftovers] on the next start and on sign-out.
abstract interface class FileShareService {
  Future<void> shareText({
    required String fileName,
    required String content,
    required String mimeType,
    String? subject,
  });

  /// Same as [shareText] for a binary file (Share with vet PDF, BR-26).
  Future<void> shareBytes({
    required String fileName,
    required List<int> bytes,
    required String mimeType,
    String? subject,
  });

  /// Shares a short text (no file), e.g. a clinic's name and map link.
  Future<void> shareMessage({required String text, String? subject});

  /// Deletes what earlier shares left in the app's cache.
  Future<void> clearLeftovers();
}

class SharePlusFileShareService implements FileShareService {
  SharePlusFileShareService({
    Future<Directory> Function()? tempDir,
    Future<Object?> Function(ShareParams params)? send,
  }) : _tempDir = tempDir ?? getTemporaryDirectory,
       _send = send ?? SharePlus.instance.share;

  final Future<Directory> Function() _tempDir;

  /// Opens the share sheet (tests pass a stand-in).
  final Future<Object?> Function(ShareParams params) _send;

  @override
  Future<void> shareText({
    required String fileName,
    required String content,
    required String mimeType,
    String? subject,
  }) => _shareFile(
    fileName: fileName,
    write: (File f) => f.writeAsString(content, flush: true),
    mimeType: mimeType,
    subject: subject,
  );

  @override
  Future<void> shareBytes({
    required String fileName,
    required List<int> bytes,
    required String mimeType,
    String? subject,
  }) => _shareFile(
    fileName: fileName,
    write: (File f) => f.writeAsBytes(bytes, flush: true),
    mimeType: mimeType,
    subject: subject,
  );

  @override
  Future<void> shareMessage({required String text, String? subject}) =>
      _send(ShareParams(text: text, subject: subject));

  Future<void> _shareFile({
    required String fileName,
    required Future<File> Function(File file) write,
    required String mimeType,
    String? subject,
  }) async {
    final Directory dir = Directory('${(await _tempDir()).path}/export');
    await dir.create(recursive: true);
    final File file = File('${dir.path}/$fileName');
    try {
      await write(file);
      await _send(
        ShareParams(
          files: [XFile(file.path, mimeType: mimeType, name: fileName)],
          subject: subject,
        ),
      );
    } finally {
      if (await file.exists()) await file.delete();
    }
  }

  @override
  Future<void> clearLeftovers() async {
    final String cache = (await _tempDir()).path;
    for (final String name in ['export', 'share_plus']) {
      final Directory dir = Directory('$cache/$name');
      try {
        if (await dir.exists()) await dir.delete(recursive: true);
      } on FileSystemException {
        // In use or already gone: tried again next time.
      }
    }
  }
}
