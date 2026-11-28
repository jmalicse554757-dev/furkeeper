import 'package:furkeeper/data/services/local_prefs_service.dart';

/// In-memory [LocalPrefsService].
class FakeLocalPrefsService implements LocalPrefsService {
  final Map<String, Object> values = {};

  @override
  Future<bool?> getBool(String key) async => values[key] as bool?;

  @override
  Future<void> setBool(String key, bool value) async => values[key] = value;

  @override
  Future<List<String>?> getStringList(String key) async =>
      (values[key] as List<String>?)?.toList();

  @override
  Future<void> setStringList(String key, List<String> value) async =>
      values[key] = List.of(value);

  @override
  Future<String?> getString(String key) async => values[key] as String?;

  @override
  Future<void> setString(String key, String value) async => values[key] = value;

  @override
  Future<void> remove(String key) async => values.remove(key);
}
