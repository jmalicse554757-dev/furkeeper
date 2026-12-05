import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/repositories/account/account_repository.dart';
import 'package:furkeeper/main.dart';

import 'helpers/fake_local_prefs.dart';

void main() {
  group('startFirebase (F10, 15.7)', () {
    test('Firebase starts first, then the asked-for cache clear', () async {
      final List<String> calls = [];
      final FakeLocalPrefsService prefs = FakeLocalPrefsService()
        ..values[clearFirestoreCacheKey] = true;

      await startFirebase(
        initializeApp: () async => calls.add('init'),
        prefs: prefs,
        clearPersistence: () async => calls.add('clear'),
      );

      expect(calls, ['init', 'clear']);
      expect(prefs.values.containsKey(clearFirestoreCacheKey), isFalse);
    });

    test('no sign-out flag: nothing is cleared', () async {
      final List<String> calls = [];

      await startFirebase(
        initializeApp: () async => calls.add('init'),
        prefs: FakeLocalPrefsService(),
        clearPersistence: () async => calls.add('clear'),
      );

      expect(calls, ['init']);
    });

    test('a failed clear keeps the flag for the next start', () async {
      final FakeLocalPrefsService prefs = FakeLocalPrefsService()
        ..values[clearFirestoreCacheKey] = true;

      await startFirebase(
        initializeApp: () async {},
        prefs: prefs,
        clearPersistence: () async => throw StateError('busy'),
      );

      expect(prefs.values[clearFirestoreCacheKey], isTrue);
    });
  });
}
