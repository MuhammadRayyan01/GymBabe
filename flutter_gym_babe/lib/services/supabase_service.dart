import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

const String _envSupabaseUrl = String.fromEnvironment('SUPABASE_URL', defaultValue: '');
const String _envSupabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: '');
const String _envSupabaseGymCode = String.fromEnvironment('SUPABASE_GYM_CODE', defaultValue: 'default');

class SupabaseConfig {
  final String url;
  final String anonKey;
  final String gymCode;

  const SupabaseConfig({
    required this.url,
    required this.anonKey,
    this.gymCode = 'default',
  });

  factory SupabaseConfig.fromEnvironment() => SupabaseConfig(
        url: normalizeUrl(_envSupabaseUrl),
        anonKey: _envSupabaseAnonKey.trim(),
        gymCode: _envSupabaseGymCode.trim().isEmpty ? 'default' : _envSupabaseGymCode.trim(),
      );

  factory SupabaseConfig.fromJson(Map<String, dynamic> json) => SupabaseConfig(
        url: normalizeUrl('${json['url'] ?? ''}'),
        anonKey: '${json['anon_key'] ?? ''}'.trim(),
        gymCode: '${json['gym_code'] ?? 'default'}'.trim().isEmpty
            ? 'default'
            : '${json['gym_code']}'.trim(),
      );

  Map<String, dynamic> toJson() => {
        'url': normalizeUrl(url),
        'anon_key': anonKey.trim(),
        'gym_code': gymCode.trim().isEmpty ? 'default' : gymCode.trim(),
      };

  bool get isConfigured => normalizeUrl(url).isNotEmpty && anonKey.trim().isNotEmpty;

  static String normalizeUrl(String raw) {
    var normalized = raw.trim();
    if (normalized.isEmpty) return '';
    while (normalized.endsWith('/')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    if (normalized.toLowerCase().endsWith('/rest/v1')) {
      normalized = normalized.substring(0, normalized.length - '/rest/v1'.length);
    }
    return normalized;
  }
}

class SupabaseException implements Exception {
  final String message;
  final bool isNetworkError;

  const SupabaseException(this.message, {this.isNetworkError = false});

  @override
  String toString() => message;
}

/// Lightweight Supabase PostgREST client for multi-device GymBabe cloud sync.
class SupabaseSyncService {
  final http.Client _client;
  static const _timeout = Duration(seconds: 12);

  SupabaseSyncService({http.Client? client}) : _client = client ?? http.Client();

  static bool _isJwtKey(String key) => key.split('.').length == 3;

  Map<String, String> _headers(SupabaseConfig cfg, {String? prefer}) => {
        'apikey': cfg.anonKey,
        if (_isJwtKey(cfg.anonKey)) 'Authorization': 'Bearer ${cfg.anonKey}',
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'Prefer': ?prefer,
      };

  Uri _restUri(SupabaseConfig cfg, String table, [Map<String, String>? query]) {
    final base = Uri.parse('${SupabaseConfig.normalizeUrl(cfg.url)}/rest/v1/$table');
    return query == null ? base : base.replace(queryParameters: query);
  }

  /// Verifies that the Supabase URL, API key, and `gymbabe_entries` table are reachable.
  Future<void> testConnection(SupabaseConfig cfg) async {
    if (!cfg.isConfigured) {
      throw const SupabaseException('Project URL dan Anon Key wajib diisi.');
    }
    try {
      final res = await _client
          .get(
            _restUri(cfg, 'gymbabe_categories', {'select': 'id', 'limit': '1'}),
            headers: _headers(cfg),
          )
          .timeout(_timeout);
      if (res.statusCode >= 200 && res.statusCode < 300) return;
      throw SupabaseException(
        'Gagal terhubung ke Supabase (HTTP ${res.statusCode}). Pastikan SQL schema sudah dijalankan dan URL/Anon Key benar.',
      );
    } on SupabaseException {
      rethrow;
    } on TimeoutException {
      throw const SupabaseException('Koneksi ke Supabase timeout. Periksa jaringan internet.', isNetworkError: true);
    } catch (e) {
      throw SupabaseException('Tidak dapat menjangkau Supabase: $e', isNetworkError: true);
    }
  }

  Future<List<Map<String, dynamic>>> fetchCategories(SupabaseConfig cfg) async {
    try {
      final res = await _client
          .get(
            _restUri(cfg, 'gymbabe_categories', {
              'select': 'id,direction,name,tracks_margin,is_active',
              'is_active': 'eq.true',
              'order': 'id.asc',
            }),
            headers: _headers(cfg),
          )
          .timeout(_timeout);
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw SupabaseException('Gagal mengambil kategori cloud (HTTP ${res.statusCode}).');
      }
      final decoded = jsonDecode(res.body);
      if (decoded is! List) return const [];
      return [
        for (final row in decoded)
          if (row is Map)
            {
              'id': row['id'],
              'direction': '${row['direction'] ?? 'income'}',
              'name': '${row['name'] ?? 'Lainnya'}',
              'tracks_margin': row['tracks_margin'] == true,
            },
      ];
    } on SupabaseException {
      rethrow;
    } catch (e) {
      throw SupabaseException('Gagal memuat kategori dari cloud: $e', isNetworkError: true);
    }
  }

  Future<List<Map<String, dynamic>>> fetchEntries(SupabaseConfig cfg) async {
    try {
      final res = await _client
          .get(
            _restUri(cfg, 'gymbabe_entries', {
              'select':
                  'id,gym_code,direction,category_id,category_name,tracks_margin,amount,occurred_at,created_at,updated_at,voided_at,payment_method,member_type,member_ktp,description,reference,status,items',
              'gym_code': 'eq.${cfg.gymCode}',
              'order': 'occurred_at.desc,created_at.desc',
              'limit': '2000',
            }),
            headers: _headers(cfg),
          )
          .timeout(_timeout);
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw SupabaseException('Gagal mengambil transaksi cloud (HTTP ${res.statusCode}).');
      }
      final decoded = jsonDecode(res.body);
      if (decoded is! List) return const [];
      return [
        for (final row in decoded)
          if (row is Map) _fromCloudRow(Map<String, dynamic>.from(row)),
      ];
    } on SupabaseException {
      rethrow;
    } catch (e) {
      throw SupabaseException('Gagal memuat transaksi dari cloud: $e', isNetworkError: true);
    }
  }

  Future<void> upsertEntries(SupabaseConfig cfg, List<Map<String, dynamic>> entries) async {
    if (entries.isEmpty) return;
    final payload = [for (final e in entries) _toCloudRow(cfg, e)];
    try {
      final res = await _client
          .post(
            _restUri(cfg, 'gymbabe_entries', {'on_conflict': 'id'}),
            headers: _headers(cfg, prefer: 'resolution=merge-duplicates,return=minimal'),
            body: jsonEncode(payload),
          )
          .timeout(_timeout);
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw SupabaseException('Gagal menyimpan ke Supabase (HTTP ${res.statusCode}): ${res.body}');
      }
    } on SupabaseException {
      rethrow;
    } catch (e) {
      throw SupabaseException('Gagal mengirim data ke Supabase: $e', isNetworkError: true);
    }
  }

  Map<String, dynamic> _toCloudRow(SupabaseConfig cfg, Map<String, dynamic> e) {
    final cat = e['category'] is Map ? e['category'] as Map : const {};
    final status = (e['status'] ?? 'posted').toString() == 'void' ? 'void' : 'posted';
    return {
      'id': '${e['id']}',
      'gym_code': cfg.gymCode,
      'direction': '${e['direction'] ?? 'income'}',
      'category_id': int.tryParse('${e['category_id'] ?? cat['id'] ?? 1}') ?? 1,
      'category_name': '${cat['name'] ?? e['category_name'] ?? 'Lainnya'}',
      'tracks_margin': cat['tracks_margin'] == true || e['tracks_margin'] == true,
      'amount': int.tryParse('${e['amount']}') ?? 0,
      'occurred_at': '${e['occurred_at'] ?? DateTime.now().toIso8601String()}',
      'created_at': '${e['created_at'] ?? e['occurred_at'] ?? DateTime.now().toIso8601String()}',
      'voided_at': e['voided_at'],
      'payment_method': '${e['payment_method'] ?? 'cash'}',
      'member_type': e['member_type'],
      'member_ktp': e['member_ktp'],
      'description': '${e['description'] ?? '-'}',
      'reference': e['reference'],
      'status': status,
      'items': e['items'] is List ? e['items'] : const [],
    };
  }

  Map<String, dynamic> _fromCloudRow(Map<String, dynamic> row) {
    final catId = int.tryParse('${row['category_id']}') ?? 1;
    final catName = '${row['category_name'] ?? 'Lainnya'}';
    final tracksMargin = row['tracks_margin'] == true;
    final direction = '${row['direction'] ?? 'income'}';
    final rawItems = row['items'];
    final items = <Map<String, dynamic>>[
      if (rawItems is List)
        for (final item in rawItems)
          if (item is Map) Map<String, dynamic>.from(item),
    ];
    return {
      'id': '${row['id']}',
      'direction': direction,
      'category_id': catId,
      'category': {
        'id': catId,
        'direction': direction,
        'name': catName,
        'tracks_margin': tracksMargin,
      },
      'amount': int.tryParse('${row['amount']}') ?? 0,
      'occurred_at': '${row['occurred_at'] ?? ''}',
      'created_at': '${row['created_at'] ?? row['occurred_at'] ?? ''}',
      if (row['updated_at'] != null) 'updated_at': '${row['updated_at']}',
      if (row['voided_at'] != null) 'voided_at': '${row['voided_at']}',
      'payment_method': '${row['payment_method'] ?? 'cash'}',
      if ('${row['member_type'] ?? ''}'.trim().isNotEmpty) 'member_type': '${row['member_type']}'.trim(),
      if ('${row['member_ktp'] ?? ''}'.trim().isNotEmpty) 'member_ktp': '${row['member_ktp']}'.trim(),
      'description': '${row['description'] ?? '-'}',
      'reference': row['reference'],
      'status': '${row['status'] ?? 'posted'}',
      'items': items,
    };
  }
}
