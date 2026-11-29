import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class ApiService {
  ApiService._();
  static final ApiService instance = ApiService._();

  static const _baseKey = 'api_base_url';
  static const _tokenKey = 'api_token';
  static const _gymIdKey = 'api_gym_id';
  static const _gymNameKey = 'api_gym_name';
  static const _defaultApiUrl = String.fromEnvironment('API_BASE_URL');
  static const _timeout = Duration(seconds: 45);

  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  Future<String> get baseUrl async {
    if (_defaultApiUrl.isNotEmpty) {
      return _defaultApiUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    }
    final prefs = await _prefs;
    final fallback = kIsWeb ? 'http://127.0.0.1:8000/api' : 'http://10.0.2.2:8000/api';
    return (prefs.getString(_baseKey) ?? fallback)
        .replaceFirst(RegExp(r'/+$'), '');
  }

  Future<String?> get gymId async => (await _prefs).getString(_gymIdKey);
  Future<String?> get gymName async => (await _prefs).getString(_gymNameKey);
  Future<bool> get isSignedIn async => (await _prefs).getString(_tokenKey) != null;

  Future<void> setBaseUrl(String value) async {
    final uri = Uri.tryParse(value.trim());
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      throw const ApiException('Masukkan alamat server yang valid, contoh http://192.168.1.5:8000/api');
    }
    await (await _prefs).setString(_baseKey, value.trim().replaceFirst(RegExp(r'/+$'), ''));
  }

  Future<void> ensureSession() async {
    if (await isSignedIn) return;
    await _authenticate('/auth/auto', {'device_name': 'GymBabe PWA'});
  }

  Future<void> logout() async {
    try {
      await _request('POST', '/auth/logout');
    } finally {
      final prefs = await _prefs;
      await prefs.remove(_tokenKey);
      await prefs.remove(_gymIdKey);
      await prefs.remove(_gymNameKey);
    }
  }

  Future<void> login({required String email, required String password}) =>
      _authenticate('/auth/login', {
        'email': email,
        'password': password,
        'device_name': 'GymBabe Flutter',
      });

  Future<void> register({
    required String name,
    required String email,
    required String password,
    required String gymName,
  }) =>
      _authenticate('/auth/register', {
        'name': name,
        'email': email,
        'password': password,
        'gym_name': gymName,
        'device_name': 'GymBabe Flutter',
      });

  Future<void> _authenticate(String path, Map<String, dynamic> body) async {
    final response = await _request('POST', path, body: body, authenticated: false);
    final prefs = await _prefs;
    await prefs.setString(_tokenKey, response['token'] as String);
    await prefs.setString(_gymIdKey, response['gym']['id'].toString());
    await prefs.setString(_gymNameKey, response['gym']['name'] as String);
  }

  Future<List<Map<String, dynamic>>> categories() async {
    final id = await _requiredGymId();
    final data = await _request('GET', '/gyms/$id/categories');
    return (data as List).cast<Map<String, dynamic>>();
  }

  // all = false: 100 transaksi terbaru saja; all = true: ikuti semua halaman paginasi
  Future<List<Map<String, dynamic>>> entries({bool all = false}) async {
    final id = await _requiredGymId();
    final result = <Map<String, dynamic>>[];
    for (var page = 1, last = 1; page <= last; page++) {
      final data = await _request('GET', '/gyms/$id/entries?per_page=100&page=$page');
      result.addAll((data['data'] as List).cast<Map<String, dynamic>>());
      if (all) last = data['last_page'] as int;
    }
    return result;
  }

  Future<Map<String, dynamic>> summary({DateTime? from, DateTime? to}) async {
    final id = await _requiredGymId();
    final now = DateTime.now();
    final start = from ?? DateTime(now.year, now.month);
    final end = to ?? now;
    final query = Uri(queryParameters: {
      'from': _date(start),
      'to': _date(end),
    }).query;
    return (await _request('GET', '/gyms/$id/summary?$query')) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> createEntry(Map<String, dynamic> entry) async {
    final id = await _requiredGymId();
    return (await _request('POST', '/gyms/$id/entries', body: entry)) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> updateEntry(String entryId, Map<String, dynamic> entry) async {
    final id = await _requiredGymId();
    return (await _request('PUT', '/gyms/$id/entries/$entryId', body: entry)) as Map<String, dynamic>;
  }

  Future<void> voidEntry(String entryId) async {
    final id = await _requiredGymId();
    await _request('DELETE', '/gyms/$id/entries/$entryId');
  }

  Future<String> _requiredGymId() async {
    final id = await gymId;
    if (id == null) throw const ApiException('Sesi login tidak ditemukan. Silakan masuk kembali.');
    return id;
  }

  Future<dynamic> _request(String method, String path,
      {Map<String, dynamic>? body, bool authenticated = true, bool retrying = false}) async {
    final prefs = await _prefs;
    final headers = <String, String>{'Accept': 'application/json'};
    if (body != null) headers['Content-Type'] = 'application/json';
    final token = prefs.getString(_tokenKey);
    if (authenticated && token != null) headers['Authorization'] = 'Bearer $token';
    final uri = Uri.parse('${await baseUrl}$path');
    late http.Response response;
    try {
      switch (method) {
        case 'GET':
          response = await http.get(uri, headers: headers).timeout(_timeout);
          break;
        case 'POST':
          response = await http.post(uri, headers: headers, body: jsonEncode(body ?? {})).timeout(_timeout);
          break;
        case 'DELETE':
          response = await http.delete(uri, headers: headers).timeout(_timeout);
          break;
        case 'PUT':
          response = await http.put(uri, headers: headers, body: jsonEncode(body ?? {})).timeout(_timeout);
          break;
        default:
          throw const ApiException('Metode API tidak didukung.');
      }
    } catch (e) {
      if (e is ApiException) rethrow;
      throw ApiException('Tidak dapat terhubung ke server: $e');
    }

    dynamic decoded;
    try {
      decoded = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
    } catch (_) {
      throw ApiException('Server mengembalikan respons yang tidak valid (${response.statusCode}).');
    }
    if (response.statusCode == 401 && authenticated) {
      await prefs.remove(_tokenKey);
      await prefs.remove(_gymIdKey);
      await prefs.remove(_gymNameKey);
      if (!retrying) {
        await _authenticate('/auth/auto', {'device_name': 'GymBabe PWA'});
        return _request(method, path, body: body, authenticated: authenticated, retrying: true);
      }
      throw const ApiException('Tidak dapat terhubung ke sesi aplikasi. Silakan coba lagi.');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      dynamic message = decoded is Map<String, dynamic> ? decoded['message'] : null;
      final errors = decoded is Map<String, dynamic> ? decoded['errors'] : null;
      if (message == null && errors is Map && errors.isNotEmpty) {
        final firstErrors = errors.values.first;
        if (firstErrors is List && firstErrors.isNotEmpty) message = firstErrors.first;
      }
      throw ApiException(message?.toString() ?? 'Server mengembalikan status ${response.statusCode}.');
    }
    return decoded;
  }
}

String _date(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

class ApiException implements Exception {
  final String message;
  const ApiException(this.message);
  @override
  String toString() => message;
}