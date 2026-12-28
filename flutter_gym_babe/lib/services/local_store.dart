import 'dart:convert';

import 'indexed_db_store.dart';

class LocalStore {
  LocalStore._();
  static final LocalStore instance = LocalStore._();

  static const _categoriesKey = 'gymbabe_v1_categories';
  static const _entriesKey = 'gymbabe_v1_entries';
  static const _gymNameKey = 'gymbabe_v1_gym_name';
  static const _lastBackupKey = 'gymbabe_v1_last_backup_at';
  static const _pendingSyncIdsKey = 'gymbabe_v1_pending_sync_ids';
  static const _lastSyncedAtKey = 'gymbabe_v1_last_synced_at';
  static const _supabaseConfigKey = 'gymbabe_v1_supabase_config';

  final PersistentKvStore _kv = createPersistentKvStore();
  int _seq = 0;

  String get storageEngine => _kv.engineName;

  static const List<Map<String, dynamic>> defaultCategories = [
    {'id': 1, 'direction': 'income', 'name': 'Membership', 'tracks_margin': false},
    {'id': 2, 'direction': 'income', 'name': 'Penjualan Barang', 'tracks_margin': true},
    {'id': 3, 'direction': 'income', 'name': 'Pemasukan Lain', 'tracks_margin': false},
    {'id': 7, 'direction': 'expense', 'name': 'Peralatan', 'tracks_margin': false},
    {'id': 8, 'direction': 'expense', 'name': 'Persediaan', 'tracks_margin': false},
    {'id': 10, 'direction': 'expense', 'name': 'Pengeluaran Lain', 'tracks_margin': false},
  ];

  static const Set<String> _removedExpenseCategories = {
    'Sewa',
    'Gaji',
    'Utilitas',
    'Pemasaran',
  };

  static String normalizeKtp(String raw) =>
      raw.replaceAll(RegExp(r'[^0-9]'), '').trim();

  Future<String> get gymName async => (await _kv.getString(_gymNameKey)) ?? 'GymBabe';

  Future<String?> get lastBackupAt async => _kv.getString(_lastBackupKey);

  Future<String?> get lastSyncedAt async => _kv.getString(_lastSyncedAtKey);

  Future<void> markBackupNow() async {
    await _kv.setString(_lastBackupKey, DateTime.now().toIso8601String());
  }

  Future<void> markSyncedNow() async {
    await _kv.setString(_lastSyncedAtKey, DateTime.now().toIso8601String());
  }

  Future<Map<String, dynamic>?> loadSavedSupabaseConfig() async {
    final raw = await _kv.getString(_supabaseConfigKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return null;
  }

  Future<void> saveSupabaseConfig(Map<String, dynamic>? config) async {
    if (config == null) {
      await _kv.remove(_supabaseConfigKey);
    } else {
      await _kv.setString(_supabaseConfigKey, jsonEncode(config));
    }
  }

  Future<Set<String>> pendingSyncIds() async {
    final raw = await _kv.getString(_pendingSyncIdsKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) return decoded.map((e) => '$e').toSet();
    } catch (_) {}
    return {};
  }

  Future<void> savePendingSyncIds(Set<String> ids) async {
    await _kv.setString(_pendingSyncIdsKey, jsonEncode(ids.toList()));
  }

  Future<void> addPendingSyncId(String id) async {
    final ids = await pendingSyncIds();
    ids.add(id);
    await savePendingSyncIds(ids);
  }

  Future<void> saveCategories(List<Map<String, dynamic>> cats) async {
    await _kv.setString(_categoriesKey, jsonEncode(cats));
  }

  Future<void> replaceAllEntriesRaw(List<Map<String, dynamic>> entries) async {
    await _saveEntries(entries);
  }

  Future<List<Map<String, dynamic>>> allRawEntries() => _rawEntries();

  Future<List<Map<String, dynamic>>> categories() async {
    final raw = await _kv.getString(_categoriesKey);
    if (raw == null || raw.isEmpty) {
      final seeded = [for (final c in defaultCategories) Map<String, dynamic>.from(c)];
      await _kv.setString(_categoriesKey, jsonEncode(seeded));
      return seeded;
    }
    try {
      final decoded = jsonDecode(raw) as List;
      final list = decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      final filtered = list
          .where((c) => !(c['direction'] == 'expense' && _removedExpenseCategories.contains('${c['name']}')))
          .toList();
      if (filtered.isEmpty) {
        final seeded = [for (final c in defaultCategories) Map<String, dynamic>.from(c)];
        await _kv.setString(_categoriesKey, jsonEncode(seeded));
        return seeded;
      }
      if (filtered.length != list.length) {
        await _kv.setString(_categoriesKey, jsonEncode(filtered));
      }
      return filtered;
    } catch (_) {
      final seeded = [for (final c in defaultCategories) Map<String, dynamic>.from(c)];
      await _kv.setString(_categoriesKey, jsonEncode(seeded));
      return seeded;
    }
  }

  Future<List<Map<String, dynamic>>> _rawEntries() async {
    final raw = await _kv.getString(_entriesKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw) as List;
      return decoded.map((e) => _deepCopyEntry(Map<String, dynamic>.from(e as Map))).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveEntries(List<Map<String, dynamic>> entries) async {
    await _kv.setString(_entriesKey, jsonEncode(entries));
  }

  Future<List<Map<String, dynamic>>> entries({bool all = false, bool includeVoid = false}) async {
    final cats = await categories();
    final catById = {for (final c in cats) c['id']: c};
    final raw = await _rawEntries();

    final list = <Map<String, dynamic>>[];
    for (final e in raw) {
      final status = (e['status'] ?? 'posted').toString();
      if (!includeVoid && status != 'posted') continue;
      final copy = _deepCopyEntry(e);
      final cat = catById[copy['category_id']];
      if (cat != null) {
        copy['category'] = Map<String, dynamic>.from(cat);
      } else if (copy['category'] is! Map) {
        copy['category'] = {
          'id': copy['category_id'],
          'direction': copy['direction'],
          'name': 'Lainnya',
          'tracks_margin': false,
        };
      }
      copy['created_at'] ??= copy['occurred_at'];
      list.add(copy);
    }

    list.sort((a, b) {
      final da = DateTime.tryParse('${a['occurred_at']}') ?? DateTime.fromMillisecondsSinceEpoch(0);
      final db = DateTime.tryParse('${b['occurred_at']}') ?? DateTime.fromMillisecondsSinceEpoch(0);
      final cmp = db.compareTo(da);
      if (cmp != 0) return cmp;
      final ca = DateTime.tryParse('${a['created_at']}') ?? DateTime.fromMillisecondsSinceEpoch(0);
      final cb = DateTime.tryParse('${b['created_at']}') ?? DateTime.fromMillisecondsSinceEpoch(0);
      return cb.compareTo(ca);
    });

    if (!all && list.length > 100) {
      return list.sublist(0, 100);
    }
    return list;
  }

  Future<Set<String>> knownMemberKtps() async {
    final allPosted = await entries(all: true);
    final ktps = <String>{};
    for (final e in allPosted) {
      if (e['direction'] != 'income') continue;
      final catName = '${(e['category'] as Map?)?['name'] ?? ''}'.trim();
      if (catName != 'Membership') continue;
      final ktp = normalizeKtp('${e['member_ktp'] ?? ''}');
      if (ktp.isNotEmpty) ktps.add(ktp);
    }
    return ktps;
  }

  Future<Map<String, dynamic>> summary({DateTime? from, DateTime? to}) async {
    final now = DateTime.now();
    final startDate = from ?? DateTime(now.year, now.month, 1);
    final endDate = to ?? now;
    final start = DateTime(startDate.year, startDate.month, startDate.day, 0, 0, 0);
    final end = DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59, 999);

    final allPosted = await entries(all: true);
    int income = 0;
    int expenses = 0;
    int incomeWithoutItems = 0;
    double grossProfit = 0;

    for (final e in allPosted) {
      final dt = DateTime.tryParse('${e['occurred_at']}')?.toLocal();
      if (dt == null || dt.isBefore(start) || dt.isAfter(end)) continue;

      final amount = _toInt(e['amount']);
      final direction = e['direction']?.toString() ?? 'income';
      final items = (e['items'] as List?) ?? const [];

      if (direction == 'income') {
        income += amount;
        if (items.isEmpty) {
          incomeWithoutItems += amount;
        } else {
          for (final item in items) {
            if (item is Map) {
              final qty = _toDouble(item['quantity']);
              final rev = _toDouble(item['unit_revenue']);
              final cost = _toDouble(item['unit_cost']);
              grossProfit += qty * (rev - cost);
            }
          }
        }
      } else {
        expenses += amount;
      }
    }

    final roundedGrossProfit = grossProfit.round();
    return {
      'period': {'from': _dateOnly(start), 'to': _dateOnly(end)},
      'total_income': income,
      'total_expenses': expenses,
      'cash_net': income - expenses,
      'product_gross_profit': roundedGrossProfit,
      'estimated_profit': incomeWithoutItems + roundedGrossProfit - expenses,
    };
  }

  static String normalizeItemKey(String raw) => raw.trim().toLowerCase();

  /// Computes aggregated inventory stock from posted `Persediaan` (in) and `Penjualan Barang` (out) entries.
  /// - Stock is merged case-insensitively by item name.
  /// - Selling price uses the latest `Persediaan` entry (by `occurred_at`, then `created_at`).
  /// - Unit cost uses weighted average cost across all `Persediaan` batches.
  /// - Legacy `Persediaan` entries without a selling price (`unit_revenue <= 0`) are excluded.
  static List<InventoryItem> computeInventory(List<Map<String, dynamic>> postedEntries) {
    final sorted = [
      for (final e in postedEntries)
        if ((e['status'] ?? 'posted').toString() == 'posted') e,
    ]..sort((a, b) {
        final da = DateTime.tryParse('${a['occurred_at']}') ?? DateTime.fromMillisecondsSinceEpoch(0);
        final db = DateTime.tryParse('${b['occurred_at']}') ?? DateTime.fromMillisecondsSinceEpoch(0);
        final cmp = da.compareTo(db);
        if (cmp != 0) return cmp;
        final ca = DateTime.tryParse('${a['created_at']}') ?? DateTime.fromMillisecondsSinceEpoch(0);
        final cb = DateTime.tryParse('${b['created_at']}') ?? DateTime.fromMillisecondsSinceEpoch(0);
        return ca.compareTo(cb);
      });

    final accMap = <String, _InventoryAcc>{};

    // Pass 1: Persediaan (stock in), oldest -> newest so latest selling price wins.
    for (final e in sorted) {
      if ('${e['direction'] ?? ''}' != 'expense') continue;
      final cat = e['category'] is Map ? e['category'] as Map : const {};
      final catName = '${cat['name'] ?? e['category_name'] ?? ''}'.trim().toLowerCase();
      if (catName != 'persediaan') continue;

      final items = (e['items'] as List?) ?? const [];
      if (items.isEmpty) continue;
      final entryAmount = _toIntStatic(e['amount']);

      for (final raw in items) {
        if (raw is! Map) continue;
        final name = '${raw['item_name'] ?? ''}'.trim();
        final qty = _toDoubleStatic(raw['quantity']);
        final sellingPrice = _toIntStatic(raw['unit_revenue']);
        if (name.isEmpty || qty <= 0 || sellingPrice <= 0) continue;

        final wholesale = _toIntStatic(raw['wholesale_price']);
        final unitCostRaw = _toIntStatic(raw['unit_cost']);
        final batchCost = wholesale > 0
            ? wholesale
            : unitCostRaw > 0
                ? (unitCostRaw * qty).round()
                : items.length == 1
                    ? entryAmount
                    : 0;

        final key = normalizeItemKey(name);
        final acc = accMap.putIfAbsent(key, () => _InventoryAcc(key: key, name: name));
        acc.name = name;
        acc.totalIn += qty;
        acc.totalCostValue += batchCost;
        acc.sellingPrice = sellingPrice;
      }
    }

    // Pass 2: Penjualan Barang (stock out).
    for (final e in sorted) {
      if ('${e['direction'] ?? ''}' != 'income') continue;
      final cat = e['category'] is Map ? e['category'] as Map : const {};
      final catName = '${cat['name'] ?? e['category_name'] ?? ''}'.trim().toLowerCase();
      final tracksMargin = cat['tracks_margin'] == true || e['tracks_margin'] == true;
      if (!tracksMargin && catName != 'penjualan barang') continue;

      final items = (e['items'] as List?) ?? const [];
      for (final raw in items) {
        if (raw is! Map) continue;
        final key = normalizeItemKey('${raw['item_name'] ?? ''}');
        final qty = _toDoubleStatic(raw['quantity']);
        if (key.isEmpty || qty <= 0) continue;
        final acc = accMap[key];
        if (acc != null) {
          acc.totalOut += qty;
        }
      }
    }

    final result = [
      for (final acc in accMap.values)
        InventoryItem(
          key: acc.key,
          name: acc.name,
          totalIn: _roundQty(acc.totalIn),
          totalOut: _roundQty(acc.totalOut),
          stock: _roundQty(acc.totalIn - acc.totalOut),
          sellingPrice: acc.sellingPrice,
          unitCost: acc.totalIn > 0 ? (acc.totalCostValue / acc.totalIn).round() : 0,
          totalCostValue: acc.totalCostValue,
        ),
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    return result;
  }

  static double _roundQty(double v) => (v * 1000).round() / 1000.0;

  static int _toIntStatic(Object? v) {
    if (v is int) return v;
    if (v is num) return v.round();
    final cleaned = '${v ?? ''}'.replaceAll(RegExp(r'[^0-9\-]'), '');
    return int.tryParse(cleaned) ?? 0;
  }

  static double _toDoubleStatic(Object? v) {
    if (v is num) return v.toDouble();
    final s = '${v ?? ''}'.replaceAll(',', '.').trim();
    return double.tryParse(s) ?? 0;
  }

  static String _formatQtyStatic(double v) {
    final rounded = _roundQty(v);
    if (rounded == rounded.roundToDouble()) return '${rounded.round()}';
    return rounded.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
  }

  Future<Map<String, dynamic>> createEntry(Map<String, dynamic> payload, {DateTime? nowOverride}) async {
    final now = nowOverride ?? DateTime.now();
    final cats = await categories();
    final catById = {for (final c in cats) c['id']: c};
    final catId = _toInt(payload['category_id']);
    final cat = cats.firstWhere(
      (c) => _toInt(c['id']) == catId,
      orElse: () => throw const StoreException('Kategori tidak ditemukan.'),
    );

    final amount = _toInt(payload['amount']);
    if (amount < 1) {
      throw const StoreException('Jumlah transaksi harus lebih dari 0.');
    }

    final occurredAt = (payload['occurred_at'] ?? now.toIso8601String()).toString();
    final createdAt = now.toIso8601String();
    final direction = (payload['direction'] ?? cat['direction']).toString();
    final catNameLower = '${cat['name'] ?? ''}'.trim().toLowerCase();
    final isProductSale = direction == 'income' && (cat['tracks_margin'] == true || catNameLower == 'penjualan barang');
    final isInventoryExpense = direction == 'expense' && catNameLower == 'persediaan';

    final rawDescription = (payload['description'] ?? '').toString().trim();
    if (rawDescription.isEmpty && !isProductSale && !isInventoryExpense) {
      throw const StoreException('Keterangan transaksi wajib diisi.');
    }
    final description = rawDescription.isEmpty ? '-' : rawDescription;

    final paymentMethod = (payload['payment_method'] ?? 'cash').toString();
    final memberType = (payload['member_type'] ?? '').toString().trim();
    final rawKtp = (payload['member_ktp'] ?? '').toString().trim();
    if (direction == 'income' && cat['name'] == 'Membership') {
      if (!RegExp(r'^[0-9]{16}$').hasMatch(rawKtp)) {
        throw const StoreException('Nomor KTP harus 16 digit angka dan tidak boleh berisi huruf.');
      }
    }
    final memberKtp = normalizeKtp(rawKtp);

    final itemsRaw = (payload['items'] as List?) ?? const [];
    final items = <Map<String, dynamic>>[
      for (final item in itemsRaw)
        if (item is Map)
          {
            'item_name': (item['item_name'] ?? '').toString().trim(),
            'quantity': _roundQty(_toDouble(item['quantity'])),
            'unit_revenue': _toInt(item['unit_revenue']),
            'unit_cost': _toInt(item['unit_cost']),
            if (_toInt(item['wholesale_price']) > 0) 'wholesale_price': _toInt(item['wholesale_price']),
          },
    ];
    for (final item in items) {
      if ((item['quantity'] as double) <= 0) {
        throw const StoreException('Kuantitas barang harus lebih dari 0 dan tidak boleh negatif.');
      }
    }

    final all = await _rawEntries();

    // Enforce inventory stock validation for product sales so stock never goes negative.
    if (isProductSale) {
      if (items.isEmpty) {
        throw const StoreException('Pilih minimal 1 barang dari persediaan untuk dijual.');
      }
      final postedWithCats = <Map<String, dynamic>>[];
      for (final e in all) {
        if ((e['status'] ?? 'posted').toString() != 'posted') continue;
        final copy = _deepCopyEntry(e);
        final resolvedCat = catById[copy['category_id']];
        if (resolvedCat != null) {
          copy['category'] = Map<String, dynamic>.from(resolvedCat);
        }
        postedWithCats.add(copy);
      }
      final inventory = computeInventory(postedWithCats);
      final invByKey = {for (final i in inventory) i.key: i};

      final requestedByKey = <String, double>{};
      final displayNameByKey = <String, String>{};
      for (final item in items) {
        final name = '${item['item_name'] ?? ''}'.trim();
        final key = normalizeItemKey(name);
        if (key.isEmpty) {
          throw const StoreException('Nama barang tidak boleh kosong.');
        }
        requestedByKey[key] = (requestedByKey[key] ?? 0) + (item['quantity'] as double);
        displayNameByKey.putIfAbsent(key, () => name);
      }

      for (final entry in requestedByKey.entries) {
        final invItem = invByKey[entry.key];
        if (invItem == null) {
          throw StoreException('Barang "${displayNameByKey[entry.key]}" tidak ditemukan di data persediaan.');
        }
        if (entry.value > invItem.stock + 0.0001) {
          throw StoreException(
            'Stok "${invItem.name}" tidak mencukupi (tersedia: ${_formatQtyStatic(invItem.stock)}, diminta: ${_formatQtyStatic(entry.value)}).',
          );
        }
      }
    }

    _seq++;
    final entry = <String, dynamic>{
      'id': 'E-${now.microsecondsSinceEpoch}-$_seq',
      'direction': direction,
      'category_id': cat['id'],
      'category': Map<String, dynamic>.from(cat),
      'amount': amount,
      'occurred_at': occurredAt,
      'created_at': createdAt,
      'payment_method': paymentMethod,
      if (memberType.isNotEmpty) 'member_type': memberType,
      if (memberKtp.isNotEmpty) 'member_ktp': memberKtp,
      'description': description,
      'reference': payload['reference'],
      'status': 'posted',
      'items': items,
    };

    all.insert(0, entry);
    await _saveEntries(all);
    return _deepCopyEntry(entry);
  }

  Future<void> voidEntry(String entryId) async {
    final all = await _rawEntries();
    var found = false;
    final nowIso = DateTime.now().toIso8601String();
    for (final e in all) {
      if ('${e['id']}' == entryId) {
        e['status'] = 'void';
        e['voided_at'] = nowIso;
        found = true;
        break;
      }
    }
    if (!found) throw const StoreException('Transaksi tidak ditemukan.');
    await _saveEntries(all);
  }

  Future<({int added, int skipped, int total})> importData({
    required List<Map<String, dynamic>> incomingEntries,
    List<Map<String, dynamic>>? incomingCategories,
    required bool replace,
  }) async {
    List<Map<String, dynamic>> cats;

    if (replace && incomingCategories != null && incomingCategories.isNotEmpty) {
      cats = [
        for (final c in incomingCategories)
          if (!(c['direction'] == 'expense' && _removedExpenseCategories.contains('${c['name']}')))
            Map<String, dynamic>.from(c),
      ];
      if (cats.isEmpty) {
        cats = [for (final c in defaultCategories) Map<String, dynamic>.from(c)];
      }
      await _kv.setString(_categoriesKey, jsonEncode(cats));
    } else {
      cats = await categories();
      if (incomingCategories != null) {
        var maxId = cats.fold<int>(0, (m, c) => _toInt(c['id']) > m ? _toInt(c['id']) : m);
        for (final ic in incomingCategories) {
          final name = (ic['name'] ?? '').toString().trim();
          final dir = (ic['direction'] ?? 'income').toString().trim();
          if (name.isEmpty) continue;
          if (dir == 'expense' && _removedExpenseCategories.contains(name)) continue;
          final exists = cats.any((c) =>
              c['direction'] == dir &&
              c['name'].toString().toLowerCase() == name.toLowerCase());
          if (!exists) {
            maxId++;
            cats.add({
              'id': maxId,
              'direction': dir,
              'name': name,
              'tracks_margin': ic['tracks_margin'] == true,
            });
          }
        }
        await _kv.setString(_categoriesKey, jsonEncode(cats));
      }
    }

    final existing = replace ? <Map<String, dynamic>>[] : await _rawEntries();
    final existingIds = {for (final e in existing) '${e['id']}'};

    var added = 0;
    var skipped = 0;
    final nowIso = DateTime.now().toIso8601String();

    for (final raw in incomingEntries) {
      final rawId = (raw['id'] ?? '').toString().trim();
      final id = rawId.isNotEmpty ? rawId : 'IMP-${DateTime.now().microsecondsSinceEpoch}-${++_seq}';
      if (!replace && existingIds.contains(id)) {
        skipped++;
        continue;
      }

      final direction = (raw['direction'] ?? 'income').toString() == 'expense' ? 'expense' : 'income';
      final cat = _resolveCategory(cats, raw, direction);
      final amount = _toInt(raw['amount']);
      if (amount < 1) {
        skipped++;
        continue;
      }

      final occurredAt = _validIso(raw['occurred_at']) ?? nowIso;
      final createdAt = _validIso(raw['created_at']) ?? occurredAt;
      final method = _validMethod(raw['payment_method']);
      final memberType = (raw['member_type'] ?? '').toString().trim();
      final memberKtp = normalizeKtp('${raw['member_ktp'] ?? ''}');
      final description = (raw['description'] ?? '-').toString().trim();
      final status = (raw['status'] ?? 'posted').toString() == 'void' ? 'void' : 'posted';

      final items = <Map<String, dynamic>>[];
      if (raw['items'] is List) {
        for (final item in (raw['items'] as List)) {
          if (item is Map) {
            final itemName = (item['item_name'] ?? '').toString().trim();
            final qty = _toDouble(item['quantity']);
            if (itemName.isNotEmpty && qty > 0) {
              items.add({
                'item_name': itemName,
                'quantity': _roundQty(qty),
                'unit_revenue': _toInt(item['unit_revenue']),
                'unit_cost': _toInt(item['unit_cost']),
                if (_toInt(item['wholesale_price']) > 0) 'wholesale_price': _toInt(item['wholesale_price']),
              });
            }
          }
        }
      }

      existing.add({
        'id': id,
        'direction': direction,
        'category_id': cat['id'],
        'category': Map<String, dynamic>.from(cat),
        'amount': amount,
        'occurred_at': occurredAt,
        'created_at': createdAt,
        'payment_method': method,
        if (memberType.isNotEmpty) 'member_type': memberType,
        if (memberKtp.isNotEmpty) 'member_ktp': memberKtp,
        'description': description.isEmpty ? '-' : description,
        'reference': raw['reference'],
        'status': status,
        'items': items,
      });
      existingIds.add(id);
      added++;
    }

    await _saveEntries(existing);
    final activeCount = existing.where((e) => (e['status'] ?? 'posted') == 'posted').length;
    return (added: added, skipped: skipped, total: activeCount);
  }

  Map<String, dynamic> _resolveCategory(
    List<Map<String, dynamic>> cats,
    Map<String, dynamic> raw,
    String direction,
  ) {
    final catName = (raw['category_name'] ??
            (raw['category'] is Map ? (raw['category'] as Map)['name'] : null) ??
            '')
        .toString()
        .trim();
    if (catName.isNotEmpty) {
      for (final c in cats) {
        if (c['direction'] == direction &&
            c['name'].toString().toLowerCase() == catName.toLowerCase()) {
          return c;
        }
      }
    }
    final catId = _toInt(raw['category_id']);
    if (catId > 0) {
      for (final c in cats) {
        if (_toInt(c['id']) == catId && c['direction'] == direction) {
          return c;
        }
      }
    }
    return cats.firstWhere(
      (c) => c['direction'] == direction,
      orElse: () => cats.first,
    );
  }

  Map<String, dynamic> _deepCopyEntry(Map<String, dynamic> e) {
    final copy = Map<String, dynamic>.from(e);
    if (copy['category'] is Map) {
      copy['category'] = Map<String, dynamic>.from(copy['category'] as Map);
    }
    if (copy['items'] is List) {
      copy['items'] = [
        for (final i in (copy['items'] as List))
          if (i is Map) Map<String, dynamic>.from(i),
      ];
    } else {
      copy['items'] = <Map<String, dynamic>>[];
    }
    return copy;
  }

  String? _validIso(Object? value) {
    if (value == null) return null;
    final s = value.toString().trim();
    if (s.isEmpty) return null;
    final parsed = DateTime.tryParse(s);
    return parsed?.toIso8601String();
  }

  String _validMethod(Object? value) {
    final s = (value ?? 'cash').toString().trim().toLowerCase();
    return switch (s) {
      'cash' || 'tunai' => 'cash',
      'transfer' => 'transfer',
      'card' || 'kartu' => 'card',
      _ => 'other',
    };
  }

  int _toInt(Object? v) {
    if (v is int) return v;
    if (v is num) return v.round();
    final cleaned = '${v ?? ''}'.replaceAll(RegExp(r'[^0-9\-]'), '');
    return int.tryParse(cleaned) ?? 0;
  }

  double _toDouble(Object? v) {
    if (v is num) return v.toDouble();
    final s = '${v ?? ''}'.replaceAll(',', '.').trim();
    return double.tryParse(s) ?? 0;
  }

  String _dateOnly(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}

class InventoryItem {
  final String key;
  final String name;
  final double totalIn;
  final double totalOut;
  final double stock;
  final int sellingPrice;
  final int unitCost;
  final int totalCostValue;

  const InventoryItem({
    required this.key,
    required this.name,
    required this.totalIn,
    required this.totalOut,
    required this.stock,
    required this.sellingPrice,
    required this.unitCost,
    required this.totalCostValue,
  });

  bool get isOutOfStock => stock <= 0.0001;
}

class _InventoryAcc {
  final String key;
  String name;
  double totalIn = 0;
  double totalOut = 0;
  int totalCostValue = 0;
  int sellingPrice = 0;

  _InventoryAcc({required this.key, required this.name});
}

class StoreException implements Exception {
  final String message;
  const StoreException(this.message);
  @override
  String toString() => message;
}