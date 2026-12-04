import 'indexed_db_store_stub.dart'
    if (dart.library.js_interop) 'indexed_db_store_web.dart' as impl;

/// Cross-platform key-value persistence backed by native browser IndexedDB on Web
/// and SharedPreferences on non-Web platforms (mobile / tests).
abstract class PersistentKvStore {
  Future<String?> getString(String key);
  Future<void> setString(String key, String value);
  Future<void> remove(String key);
  String get engineName;
}

PersistentKvStore createPersistentKvStore() => impl.createPlatformKvStore();
