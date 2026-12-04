import 'dart:async';
import 'dart:js_interop';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:web/web.dart' as web;

import 'indexed_db_store.dart';

/// Native Browser IndexedDB storage (`GymBabeDB` / `kv_store`) with automatic
/// one-time migration from SharedPreferences so existing offline data is preserved.
class _WebIndexedDbKvStore implements PersistentKvStore {
  static const _dbName = 'GymBabeDB';
  static const _storeName = 'kv_store';
  static const _dbVersion = 1;

  Completer<web.IDBDatabase?>? _dbCompleter;

  @override
  String get engineName => 'IndexedDB';

  Future<web.IDBDatabase?> _openDb() {
    if (_dbCompleter != null) return _dbCompleter!.future;
    final completer = Completer<web.IDBDatabase?>();
    _dbCompleter = completer;

    try {
      final request = web.window.indexedDB.open(_dbName, _dbVersion);

      request.onupgradeneeded = (web.Event _) {
        final db = request.result as web.IDBDatabase;
        if (!db.objectStoreNames.contains(_storeName)) {
          db.createObjectStore(_storeName);
        }
      }.toJS;

      request.onsuccess = (web.Event _) {
        if (!completer.isCompleted) {
          completer.complete(request.result as web.IDBDatabase);
        }
      }.toJS;

      request.onerror = (web.Event _) {
        if (!completer.isCompleted) {
          completer.complete(null);
        }
      }.toJS;
    } catch (_) {
      if (!completer.isCompleted) {
        completer.complete(null);
      }
    }

    return completer.future;
  }

  @override
  Future<String?> getString(String key) async {
    final db = await _openDb();
    if (db != null) {
      try {
        final value = await _idbGet(db, key);
        if (value != null) return value;
      } catch (_) {
        // Fall through to SharedPreferences fallback.
      }
    }

    // One-time migration from legacy SharedPreferences (localStorage) into IndexedDB.
    final prefs = await SharedPreferences.getInstance();
    final legacy = prefs.getString(key);
    if (legacy != null && db != null) {
      try {
        await _idbPut(db, key, legacy);
      } catch (_) {}
    }
    return legacy;
  }

  @override
  Future<void> setString(String key, String value) async {
    final db = await _openDb();
    var writtenToIdb = false;
    if (db != null) {
      try {
        await _idbPut(db, key, value);
        writtenToIdb = true;
      } catch (_) {}
    }
    // Keep SharedPreferences mirror for lightweight keys or fallback safety when IDB unavailable.
    if (!writtenToIdb || value.length < 32768) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(key, value);
      } catch (_) {}
    }
  }

  @override
  Future<void> remove(String key) async {
    final db = await _openDb();
    if (db != null) {
      try {
        await _idbDelete(db, key);
      } catch (_) {}
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(key);
    } catch (_) {}
  }

  Future<String?> _idbGet(web.IDBDatabase db, String key) {
    final completer = Completer<String?>();
    final tx = db.transaction(_storeName.toJS, 'readonly');
    final store = tx.objectStore(_storeName);
    final req = store.get(key.toJS);

    req.onsuccess = (web.Event _) {
      if (!completer.isCompleted) {
        final res = req.result;
        if (res != null && res.isA<JSString>()) {
          completer.complete((res as JSString).toDart);
        } else {
          completer.complete(null);
        }
      }
    }.toJS;

    req.onerror = (web.Event _) {
      if (!completer.isCompleted) completer.complete(null);
    }.toJS;

    return completer.future;
  }

  Future<void> _idbPut(web.IDBDatabase db, String key, String value) {
    final completer = Completer<void>();
    final tx = db.transaction(_storeName.toJS, 'readwrite');
    final store = tx.objectStore(_storeName);
    final req = store.put(value.toJS, key.toJS);

    req.onsuccess = (web.Event _) {
      if (!completer.isCompleted) completer.complete();
    }.toJS;

    req.onerror = (web.Event _) {
      if (!completer.isCompleted) {
        completer.completeError(StateError('IndexedDB put failed for $key'));
      }
    }.toJS;

    return completer.future;
  }

  Future<void> _idbDelete(web.IDBDatabase db, String key) {
    final completer = Completer<void>();
    final tx = db.transaction(_storeName.toJS, 'readwrite');
    final store = tx.objectStore(_storeName);
    final req = store.delete(key.toJS);

    req.onsuccess = (web.Event _) {
      if (!completer.isCompleted) completer.complete();
    }.toJS;

    req.onerror = (web.Event _) {
      if (!completer.isCompleted) completer.complete();
    }.toJS;

    return completer.future;
  }
}

PersistentKvStore createPlatformKvStore() => _WebIndexedDbKvStore();
