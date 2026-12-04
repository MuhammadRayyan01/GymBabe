import 'package:shared_preferences/shared_preferences.dart';

import 'indexed_db_store.dart';

class _PrefsKvStore implements PersistentKvStore {
  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  @override
  String get engineName => 'LocalStorage';

  @override
  Future<String?> getString(String key) async => (await _prefs).getString(key);

  @override
  Future<void> setString(String key, String value) async {
    await (await _prefs).setString(key, value);
  }

  @override
  Future<void> remove(String key) async {
    await (await _prefs).remove(key);
  }
}

PersistentKvStore createPlatformKvStore() => _PrefsKvStore();
