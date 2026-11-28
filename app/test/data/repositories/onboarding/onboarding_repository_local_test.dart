import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/repositories/onboarding/onboarding_repository_local.dart';
import 'package:furkeeper/data/services/local_prefs_service.dart';
import 'package:furkeeper/utils/result.dart';

/// In-memory stand-in for shared_preferences.
class _InMemoryPrefsService implements LocalPrefsService {
  final Map<String, bool> values = {};

  @override
  Future<bool?> getBool(String key) async => values[key];

  @override
  Future<void> setBool(String key, bool value) async => values[key] = value;

  @override
  Future<List<String>?> getStringList(String key) async => null;

  @override
  Future<void> setStringList(String key, List<String> value) async {}

  @override
  Future<String?> getString(String key) async => null;

  @override
  Future<void> setString(String key, String value) async {}

  @override
  Future<void> remove(String key) async => values.remove(key);
}

class _BrokenPrefsService implements LocalPrefsService {
  @override
  Future<bool?> getBool(String key) =>
      Future.error(PlatformException(code: 'read-failed'));

  @override
  Future<void> setBool(String key, bool value) =>
      Future.error(PlatformException(code: 'write-failed'));

  @override
  Future<List<String>?> getStringList(String key) =>
      Future.error(PlatformException(code: 'read-failed'));

  @override
  Future<void> setStringList(String key, List<String> value) =>
      Future.error(PlatformException(code: 'write-failed'));

  @override
  Future<String?> getString(String key) =>
      Future.error(PlatformException(code: 'read-failed'));

  @override
  Future<void> setString(String key, String value) =>
      Future.error(PlatformException(code: 'write-failed'));

  @override
  Future<void> remove(String key) =>
      Future.error(PlatformException(code: 'write-failed'));
}

void main() {
  test('onboarding is not seen on first launch', () async {
    final repository = OnboardingRepositoryLocal(
      prefs: _InMemoryPrefsService(),
    );

    final Result<bool> result = await repository.isOnboardingSeen();

    expect(result, isA<Ok<bool>>().having((r) => r.value, 'value', isFalse));
  });

  test('the flag sticks once it is set', () async {
    final prefs = _InMemoryPrefsService();
    final repository = OnboardingRepositoryLocal(prefs: prefs);

    expect(await repository.markOnboardingSeen(), isA<Ok<void>>());
    final Result<bool> result = await repository.isOnboardingSeen();

    expect(result, isA<Ok<bool>>().having((r) => r.value, 'value', isTrue));
    expect(prefs.values, {OnboardingRepositoryLocal.onboardingSeenKey: true});
  });

  test('a prefs failure comes back as Result.error', () async {
    final repository = OnboardingRepositoryLocal(prefs: _BrokenPrefsService());

    expect(await repository.isOnboardingSeen(), isA<Error<bool>>());
    expect(await repository.markOnboardingSeen(), isA<Error<void>>());
  });
}
