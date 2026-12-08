import 'dart:io';

import 'package:flutter/painting.dart';

/// Drops [files] from Flutter's image cache (B7). Profile photos are saved
/// over the same path, and decoded images are kept by path, so without
/// this the old photo shows until the app restarts.
Future<void> evictPhotoCache(Iterable<File?> files) async {
  for (final File? f in files) {
    if (f != null) await FileImage(f).evict();
  }
}
