import 'package:shared_preferences/shared_preferences.dart';

/// Small key-value store on this phone (shared_preferences). No logic here.
///
/// Holds app flags only, never personal data.
class LocalPrefsService {
  LocalPrefsService({SharedPreferencesAsync? prefs}) : _injectedPrefs = prefs;

  final SharedPreferencesAsync? _injectedPrefs;

  // Created on first use, so building the service never touches the plugin.
  late final SharedPreferencesAsync _prefs =
      _injectedPrefs ?? SharedPreferencesAsync();

  Future<bool?> getBool(String key) => _prefs.getBool(key);

  Future<void> setBool(String key, bool value) => _prefs.setBool(key, value);

  Future<List<String>?> getStringList(String key) => _prefs.getStringList(key);

  Future<void> setStringList(String key, List<String> value) =>
      _prefs.setStringList(key, value);

  Future<String?> getString(String key) => _prefs.getString(key);

  Future<void> setString(String key, String value) =>
      _prefs.setString(key, value);

  Future<void> remove(String key) => _prefs.remove(key);
}
