import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/repositories/birthday/birthday_repository_local.dart';

import '../../../helpers/fake_local_prefs.dart';

void main() {
  test(
    'seen once per pet per year; other pets and years stay unseen',
    () async {
      final FakeLocalPrefsService prefs = FakeLocalPrefsService();
      final BirthdayRepositoryLocal repo = BirthdayRepositoryLocal(
        prefs: prefs,
      );
      expect(await repo.seen('a', 2033), isFalse);
      await repo.markSeen('a', 2033);
      await repo.markSeen('a', 2033);
      expect(await repo.seen('a', 2033), isTrue);
      expect(await repo.seen('a', 2034), isFalse);
      expect(await repo.seen('b', 2033), isFalse);
      expect(prefs.values[BirthdayRepositoryLocal.seenKey], ['a|2033']);
    },
  );

  test('old years are dropped (ids only, never names)', () async {
    final FakeLocalPrefsService prefs = FakeLocalPrefsService();
    final BirthdayRepositoryLocal repo = BirthdayRepositoryLocal(prefs: prefs);
    await repo.markSeen('a', 2031);
    await repo.markSeen('b', 2032);
    await repo.markSeen('c', 2033);
    expect(prefs.values[BirthdayRepositoryLocal.seenKey], ['b|2032', 'c|2033']);
  });

  test('monthly: once per pet per month, apart from the birthday', () async {
    final FakeLocalPrefsService prefs = FakeLocalPrefsService();
    final BirthdayRepositoryLocal repo = BirthdayRepositoryLocal(prefs: prefs);
    await repo.markSeen('a', 2033, month: 5);
    expect(await repo.seen('a', 2033, month: 5), isTrue);
    expect(await repo.seen('a', 2033, month: 6), isFalse);
    expect(await repo.seen('a', 2034, month: 5), isFalse);
    expect(await repo.seen('a', 2033), isFalse);
    expect(await repo.seen('b', 2033, month: 5), isFalse);
    await repo.markSeen('a', 2034, month: 1);
    await repo.markSeen('a', 2035, month: 1);
    // 2033 is older than last year: dropped.
    expect(prefs.values[BirthdayRepositoryLocal.seenKey], [
      'a|2034|1',
      'a|2035|1',
    ]);
  });

  test('clearing app data resets it', () async {
    final FakeLocalPrefsService prefs = FakeLocalPrefsService();
    await BirthdayRepositoryLocal(prefs: prefs).markSeen('a', 2033);
    prefs.values.clear();
    expect(
      await BirthdayRepositoryLocal(prefs: prefs).seen('a', 2033),
      isFalse,
    );
  });
}
