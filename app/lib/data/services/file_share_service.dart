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

  /// Deletes what earlier shares left in the app's cache.
  Future<void> clearLeftovers();
}

class SharePlusFileShareService implements FileShareService {
  SharePlusFileShareService({
    Future<Directory> Function()? tempDir,
    SharePlus? share,
  }) : _tempDir = tempDir ?? getTemporaryDirectory,
       _share = share ?? SharePlus.instance;

  final Future<Directory> Function() _tempDir;
  final SharePlus _share;

  @override
  Future<void> shareText({
    required String fileName,
    required String content,
    required String mimeType,
    String? subject,
  }) async {
    final Directory dir = Directory('${(await _tempDir()).path}/export');
    await dir.create(recursive: true);
    final File file = File('${dir.path}/$fileName');
    try {
      await file.writeAsString(content, flush: true);
      await _share.share(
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
