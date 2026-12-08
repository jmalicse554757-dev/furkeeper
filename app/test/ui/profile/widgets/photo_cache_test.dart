import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/ui/profile/widgets/photo_cache.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> prime(File f) async {
    final ImageInfo info = ImageInfo(image: await createTestImage());
    imageCache.putIfAbsent(
      FileImage(f),
      () => OneFrameImageStreamCompleter(Future.value(info)),
    );
  }

  testWidgets('drops the cached images for those paths only', (tester) async {
    final File a = File('a.jpg');
    final File b = File('b.jpg');
    final File other = File('other.jpg');
    await tester.runAsync(() async {
      for (final File f in [a, b, other]) {
        await prime(f);
      }
    });
    expect(imageCache.containsKey(FileImage(a)), isTrue);
    await evictPhotoCache([a, null, b]);
    expect(imageCache.containsKey(FileImage(a)), isFalse);
    expect(imageCache.containsKey(FileImage(b)), isFalse);
    expect(imageCache.containsKey(FileImage(other)), isTrue);
    imageCache.clear();
  });

  test('nothing to drop is fine', () async {
    await evictPhotoCache(const []);
    await evictPhotoCache([null]);
  });
}
