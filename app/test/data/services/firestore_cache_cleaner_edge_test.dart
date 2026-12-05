import 'package:flutter_test/flutter_test.dart';
import 'package:furkeeper/data/repositories/account/account_repository.dart';
import 'package:furkeeper/data/services/firestore_cache_cleaner.dart';

import '../../helpers/fake_local_prefs.dart';

void main() {
  test('requested sign-out cache clear removes cached private data', () async {
    final FakeLocalPrefsService prefs = FakeLocalPrefsService()
      ..values[clearFirestoreCacheKey] = true;
    final Map<String, Object?> cache = {
      'users/old-user': {'email': 'old@example.test'},
      'users/old-user/pets/pet-1': {'name': 'Mochi'},
      'users/old-user/pets/pet-1/records/record-1': {'notes': 'private'},
    };
    int clearCalls = 0;

    await clearFirestoreCacheIfAsked(
      prefs: prefs,
      clearPersistence: () async {
        clearCalls++;
        cache.clear();
      },
    );

    expect(clearCalls, 1);
    expect(cache, isEmpty);
    expect(await prefs.getBool(clearFirestoreCacheKey), isNull);
  });

  test(
    'failed clear preserves the request and retries before sign-in',
    () async {
      final FakeLocalPrefsService prefs = FakeLocalPrefsService()
        ..values[clearFirestoreCacheKey] = true;
      final Map<String, String> privateCache = {
        'users/old-user/pets/pet-1': 'Mochi',
      };
      bool fail = true;

      await clearFirestoreCacheIfAsked(
        prefs: prefs,
        clearPersistence: () async {
          if (fail) throw StateError('clear did not complete');
          privateCache.clear();
        },
      );
      expect(privateCache, isNotEmpty);
      expect(await prefs.getBool(clearFirestoreCacheKey), isTrue);

      fail = false;
      await clearFirestoreCacheBeforeSignIn(
        prefs: prefs,
        terminateAndClear: () async => privateCache.clear(),
      );
      expect(privateCache, isEmpty);
      expect(await prefs.getBool(clearFirestoreCacheKey), isNull);
    },
  );

  test(
    'no pending clear request leaves cache and callback untouched',
    () async {
      final FakeLocalPrefsService prefs = FakeLocalPrefsService();
      bool called = false;

      await clearFirestoreCacheBeforeSignIn(
        prefs: prefs,
        terminateAndClear: () async => called = true,
      );

      expect(called, isFalse);
    },
  );
}
