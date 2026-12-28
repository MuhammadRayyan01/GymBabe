import 'dart:async';

import 'package:flutter/foundation.dart';

import 'connectivity_monitor.dart';
import 'local_store.dart';
import 'supabase_service.dart';

/// Reactive client-side cache & cloud-sync store for GymBabe.
///
/// Implements:
/// - **Stale-While-Revalidate (SWR):** hydrates immediately from IndexedDB so screens render
///   with zero full-screen spinners, then syncs against Supabase Cloud as the source of truth.
/// - **Cloud-confirmed Writes when Online:** awaits Supabase upsert when online so insert/RLS errors
///   surface immediately, while still falling back to `_pendingSyncIds` queue when offline.
/// - **Offline Fallback:** seamlessly serves the latest IndexedDB snapshot whenever
///   `navigator.onLine == false` or cloud requests fail.
class GymStore extends ChangeNotifier {
  GymStore._();
  static final GymStore instance = GymStore._();

  final LocalStore _local = LocalStore.instance;
  final SupabaseSyncService _supabase = SupabaseSyncService();
  ConnectivityMonitor? _connectivity;
  StreamSubscription<bool>? _connectivitySub;

  bool _initialized = false;
  Future<void>? _initFuture;
  bool _isOnline = true;
  bool _isSyncing = false;
  String _gymName = 'GymBabe';
  String? _lastBackupAt;
  String? _lastSyncedAt;
  String? _syncError;
  String _quickSearch = '';

  SupabaseConfig _envConfig = SupabaseConfig.fromEnvironment();
  SupabaseConfig? _savedConfig;

  List<Map<String, dynamic>> _categories = [
    for (final c in LocalStore.defaultCategories) Map<String, dynamic>.from(c),
  ];
  List<Map<String, dynamic>> _entries = [];
  List<InventoryItem> _inventory = const [];
  Set<String> _knownMemberKtps = {};
  Set<String> _pendingSyncIds = {};
  Map<String, dynamic> _monthSummary = _emptySummary();
  Map<String, dynamic> _allTimeSummary = _emptySummary();

  bool get initialized => _initialized;
  bool get isOnline => _isOnline;
  bool get isSyncing => _isSyncing;
  String get gymName => _gymName;
  String get storageEngine => _local.storageEngine;
  String? get lastBackupAt => _lastBackupAt;
  String? get lastSyncedAt => _lastSyncedAt;
  String? get syncError => _syncError;
  String get quickSearch => _quickSearch;

  SupabaseConfig get supabaseConfig {
    if (_savedConfig != null && _savedConfig!.isConfigured) return _savedConfig!;
    return _envConfig;
  }

  bool get isCloudConfigured => supabaseConfig.isConfigured;
  bool get isUsingEnvConfig => (_savedConfig == null || !_savedConfig!.isConfigured) && _envConfig.isConfigured;
  int get pendingSyncCount => _pendingSyncIds.length;

  List<Map<String, dynamic>> get categories => _categories;
  List<Map<String, dynamic>> get entries => _entries;
  List<InventoryItem> get inventory => _inventory;
  Set<String> get knownMemberKtps => _knownMemberKtps;

  InventoryItem? findInventoryItem(String name) {
    final key = LocalStore.normalizeItemKey(name);
    for (final item in _inventory) {
      if (item.key == key) return item;
    }
    return null;
  }
  Map<String, dynamic> get monthSummary => _monthSummary;
  Map<String, dynamic> get allTimeSummary => _allTimeSummary;

  /// Active membership entries (latest per KTP or total posted membership transactions).
  int get activeMembershipCount => _entries
      .where((e) => e['direction'] == 'income' && (e['category'] as Map?)?['name'] == 'Membership')
      .length;

  Future<void> init() {
    if (_initialized) return Future.value();
    return _initFuture ??= _doInit();
  }

  Future<void> _doInit() async {
    _connectivity ??= createConnectivityMonitor();
    _isOnline = _connectivity!.isOnline;
    _connectivitySub ??= _connectivity!.onStatusChanged.listen(_handleConnectivityChange);

    await _hydrateFromLocal();
    _initialized = true;
    notifyListeners();

    // Sync dengan Supabase Cloud sebagai sumber data utama ketika online.
    if (isCloudConfigured && _isOnline) {
      await syncWithCloud(silent: true);
    }
  }

  void _handleConnectivityChange(bool online) {
    if (_isOnline == online) return;
    _isOnline = online;
    if (online) {
      _syncError = null;
      notifyListeners();
      if (isCloudConfigured) {
        unawaited(syncWithCloud(silent: true));
      }
    } else {
      notifyListeners();
    }
  }

  Future<void> _hydrateFromLocal() async {
    final savedCfgJson = await _local.loadSavedSupabaseConfig();
    _savedConfig = savedCfgJson == null ? null : SupabaseConfig.fromJson(savedCfgJson);
    _envConfig = SupabaseConfig.fromEnvironment();

    final results = await Future.wait([
      _local.categories(),
      _local.entries(all: true),
      _local.gymName,
      _local.lastBackupAt,
      _local.lastSyncedAt,
      _local.pendingSyncIds(),
    ]);

    _categories = results[0] as List<Map<String, dynamic>>;
    _entries = results[1] as List<Map<String, dynamic>>;
    _gymName = results[2] as String;
    _lastBackupAt = results[3] as String?;
    _lastSyncedAt = results[4] as String?;
    _pendingSyncIds = results[5] as Set<String>;
    _recomputeDerivedState();
  }

  void _recomputeDerivedState() {
    final ktps = <String>{};
    for (final e in _entries) {
      if (e['direction'] != 'income') continue;
      final catName = '${(e['category'] as Map?)?['name'] ?? ''}'.trim();
      if (catName != 'Membership') continue;
      final ktp = LocalStore.normalizeKtp('${e['member_ktp'] ?? ''}');
      if (ktp.isNotEmpty) ktps.add(ktp);
    }
    _knownMemberKtps = ktps;
    _inventory = LocalStore.computeInventory(_entries);

    final now = DateTime.now();
    _monthSummary = _computeSummary(from: DateTime(now.year, now.month, 1), to: now);
    _allTimeSummary = _computeSummary(from: DateTime(2000), to: now);
  }

  Map<String, dynamic> _computeSummary({required DateTime from, required DateTime to}) {
    final start = DateTime(from.year, from.month, from.day, 0, 0, 0);
    final end = DateTime(to.year, to.month, to.day, 23, 59, 59, 999);

    int income = 0;
    int expenses = 0;
    int incomeWithoutItems = 0;
    double grossProfit = 0;

    for (final e in _entries) {
      final dt = DateTime.tryParse('${e['occurred_at']}')?.toLocal();
      if (dt == null || dt.isBefore(start) || dt.isAfter(end)) continue;

      final amount = int.tryParse('${e['amount']}') ?? 0;
      final direction = '${e['direction'] ?? 'income'}';
      final items = (e['items'] as List?) ?? const [];

      if (direction == 'income') {
        income += amount;
        if (items.isEmpty) {
          incomeWithoutItems += amount;
        } else {
          for (final item in items) {
            if (item is Map) {
              final qty = double.tryParse('${item['quantity']}') ?? 0;
              final rev = double.tryParse('${item['unit_revenue']}') ?? 0;
              final cost = double.tryParse('${item['unit_cost']}') ?? 0;
              grossProfit += qty * (rev - cost);
            }
          }
        }
      } else {
        expenses += amount;
      }
    }

    final roundedGross = grossProfit.round();
    return {
      'total_income': income,
      'total_expenses': expenses,
      'cash_net': income - expenses,
      'product_gross_profit': roundedGross,
      'estimated_profit': incomeWithoutItems + roundedGross - expenses,
    };
  }

  void setQuickSearch(String value) {
    if (_quickSearch == value) return;
    _quickSearch = value;
    notifyListeners();
  }

  bool matchesQuickSearch(Map<String, dynamic> entry, [String? overrideQuery]) {
    final q = (overrideQuery ?? _quickSearch).trim().toLowerCase();
    if (q.isEmpty) return true;

    final catName = '${(entry['category'] as Map?)?['name'] ?? ''}'.toLowerCase();
    final desc = '${entry['description'] ?? ''}'.toLowerCase();
    final ktp = '${entry['member_ktp'] ?? ''}'.toLowerCase();
    final memberType = '${entry['member_type'] ?? ''}'.toLowerCase();
    final method = '${entry['payment_method'] ?? ''}'.toLowerCase();
    final amount = '${entry['amount'] ?? ''}'.toLowerCase();
    final id = '${entry['id'] ?? ''}'.toLowerCase();
    if (catName.contains(q) ||
        desc.contains(q) ||
        ktp.contains(q) ||
        memberType.contains(q) ||
        method.contains(q) ||
        amount.contains(q) ||
        id.contains(q)) {
      return true;
    }

    final items = (entry['items'] as List?) ?? const [];
    for (final item in items) {
      if (item is Map && '${item['item_name'] ?? ''}'.toLowerCase().contains(q)) {
        return true;
      }
    }
    return false;
  }

  /// Creates entry locally first, then awaits cloud push when online & configured
  /// so insert errors (e.g. RLS/HTTP 4xx) are surfaced immediately.
  Future<Map<String, dynamic>> createEntry(Map<String, dynamic> payload) async {
    final created = await _local.createEntry(payload);
    final entryId = '${created['id']}';

    _entries = [created, ..._entries];
    _sortEntries(_entries);
    _recomputeDerivedState();

    if (isCloudConfigured) {
      _pendingSyncIds = {..._pendingSyncIds, entryId};
      await _local.savePendingSyncIds(_pendingSyncIds);
    }
    notifyListeners();

    if (_connectivity != null) {
      _isOnline = _connectivity!.isOnline;
    }
    if (isCloudConfigured && _isOnline) {
      await _pushEntryToCloud(created);
    }
    return created;
  }

  /// Marks void locally first, then awaits cloud void update when online & configured.
  Future<void> voidEntry(String entryId) async {
    await _local.voidEntry(entryId);
    _entries = _entries.where((e) => '${e['id']}' != entryId).toList();
    _recomputeDerivedState();

    if (isCloudConfigured) {
      _pendingSyncIds = {..._pendingSyncIds, entryId};
      await _local.savePendingSyncIds(_pendingSyncIds);
    }
    notifyListeners();

    if (_connectivity != null) {
      _isOnline = _connectivity!.isOnline;
    }
    if (isCloudConfigured && _isOnline) {
      final raw = await _local.allRawEntries();
      final match = raw.where((e) => '${e['id']}' == entryId).toList();
      if (match.isNotEmpty) {
        await _pushEntryToCloud(match.first);
      }
    }
  }

  Future<void> _pushEntryToCloud(Map<String, dynamic> entry) async {
    final cfg = supabaseConfig;
    if (!cfg.isConfigured || !_isOnline) return;
    final id = '${entry['id']}';
    try {
      await _supabase.upsertEntries(cfg, [entry]);
      _pendingSyncIds = {..._pendingSyncIds}..remove(id);
      await _local.savePendingSyncIds(_pendingSyncIds);
      await _local.markSyncedNow();
      _lastSyncedAt = await _local.lastSyncedAt;
      _syncError = null;
      notifyListeners();
    } on SupabaseException catch (e) {
      _syncError = e.message;
      notifyListeners();
    } catch (e) {
      _syncError = 'Gagal kirim ke cloud ($e) — disimpan di antrean offline.';
      notifyListeners();
    }
  }

  Future<void> refreshFromLocal({bool alsoSyncCloud = true}) async {
    await _hydrateFromLocal();
    notifyListeners();
    if (alsoSyncCloud && isCloudConfigured && _isOnline) {
      await syncWithCloud(silent: true);
    }
  }

  /// Marks all local entries for cloud upload (e.g. after import or first-time cloud connect).
  Future<void> queueAllLocalForSync() async {
    if (!isCloudConfigured) return;
    final raw = await _local.allRawEntries();
    final ids = {for (final e in raw) '${e['id']}'};
    _pendingSyncIds = {..._pendingSyncIds, ...ids};
    await _local.savePendingSyncIds(_pendingSyncIds);
    notifyListeners();
  }

  /// Cloud-authoritative sync with Supabase:
  /// 1. Flush any pending offline mutations (`_pendingSyncIds`).
  /// 2. Pull latest categories & entries from Supabase Cloud.
  /// 3. Replace local cache with cloud entries so cloud stays the single source of truth.
  Future<({bool synced, String message})> syncWithCloud({bool silent = false}) async {
    final cfg = supabaseConfig;
    if (!cfg.isConfigured) {
      return (synced: false, message: 'Supabase belum dikonfigurasi (mode lokal aktif).');
    }

    if (_connectivity != null) {
      _isOnline = _connectivity!.isOnline;
    }
    if (!_isOnline) {
      if (!silent) notifyListeners();
      return (synced: false, message: 'Mode Offline — menampilkan data terakhir dari ${_local.storageEngine}.');
    }

    if (_isSyncing) {
      return (synced: false, message: 'Sinkronisasi sedang berjalan...');
    }

    _isSyncing = true;
    _syncError = null;
    notifyListeners();

    try {
      // 1. Flush any locally queued entries/voids first.
      final localRaw = await _local.allRawEntries();
      if (_pendingSyncIds.isNotEmpty) {
        final pushedIds = Set<String>.from(_pendingSyncIds);
        final toPush = localRaw.where((e) => pushedIds.contains('${e['id']}')).toList();
        if (toPush.isNotEmpty) {
          await _supabase.upsertEntries(cfg, toPush);
        }
        _pendingSyncIds = {..._pendingSyncIds}..removeAll(pushedIds);
        await _local.savePendingSyncIds(_pendingSyncIds);
      }

      // 2. Fetch latest categories & entries from Supabase Cloud.
      final cloudCategories = await _supabase.fetchCategories(cfg);
      if (cloudCategories.isNotEmpty) {
        await _local.saveCategories(cloudCategories);
      }
      final cloudEntries = await _supabase.fetchEntries(cfg);

      // 3. Replace local cache directly from Supabase Cloud.
      await _local.replaceAllEntriesRaw(cloudEntries);
      await _local.markSyncedNow();
      await _hydrateFromLocal();

      _syncError = null;
      return (synced: true, message: 'Tersinkron dengan Supabase (${_entries.length} transaksi aktif).');
    } on SupabaseException catch (e) {
      _syncError = e.message;
      return (synced: false, message: e.message);
    } catch (e) {
      _syncError = 'Gagal menyinkronkan ke cloud ($e) — menampilkan data cache lokal.';
      return (synced: false, message: _syncError!);
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  /// Tests and saves runtime Supabase credentials into IndexedDB, then triggers initial sync.
  Future<String> configureSupabase(SupabaseConfig config) async {
    await _supabase.testConnection(config);
    _savedConfig = config;
    await _local.saveSupabaseConfig(config.toJson());
    await queueAllLocalForSync();
    final res = await syncWithCloud();
    return res.message;
  }

  Future<void> disconnectSupabase() async {
    _savedConfig = null;
    await _local.saveSupabaseConfig(null);
    _syncError = null;
    notifyListeners();
  }

  void setOnlineForTest(bool online) {
    _isOnline = online;
    notifyListeners();
  }

  /// Resets in-memory state cleanly for isolated unit/widget tests.
  void resetForTest() {
    _initialized = false;
    _initFuture = null;
    _isOnline = true;
    _isSyncing = false;
    _quickSearch = '';
    _syncError = null;
    _lastBackupAt = null;
    _lastSyncedAt = null;
    _savedConfig = null;
    _pendingSyncIds = {};
    _entries = [];
    _categories = [
      for (final c in LocalStore.defaultCategories) Map<String, dynamic>.from(c),
    ];
    _recomputeDerivedState();
    notifyListeners();
  }

  void _sortEntries(List<Map<String, dynamic>> list) {
    list.sort((a, b) {
      final da = DateTime.tryParse('${a['occurred_at']}') ?? DateTime.fromMillisecondsSinceEpoch(0);
      final db = DateTime.tryParse('${b['occurred_at']}') ?? DateTime.fromMillisecondsSinceEpoch(0);
      final cmp = db.compareTo(da);
      if (cmp != 0) return cmp;
      final ca = DateTime.tryParse('${a['created_at']}') ?? DateTime.fromMillisecondsSinceEpoch(0);
      final cb = DateTime.tryParse('${b['created_at']}') ?? DateTime.fromMillisecondsSinceEpoch(0);
      return cb.compareTo(ca);
    });
  }

  static Map<String, dynamic> _emptySummary() => const {
        'total_income': 0,
        'total_expenses': 0,
        'cash_net': 0,
        'product_gross_profit': 0,
        'estimated_profit': 0,
      };
}