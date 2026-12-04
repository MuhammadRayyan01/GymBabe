import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:flutter_gym_babe/services/supabase_service.dart';

void main() {
  test('SupabaseConfig normalizes trailing slash and /rest/v1 suffix', () {
    final cfg = SupabaseConfig.fromJson({
      'url': 'https://example.supabase.co/rest/v1/',
      'anon_key': 'sb_publishable_abc123',
      'gym_code': 'cabang-1',
    });

    expect(cfg.url, 'https://example.supabase.co');
    expect(cfg.anonKey, 'sb_publishable_abc123');
    expect(cfg.gymCode, 'cabang-1');
    expect(cfg.isConfigured, isTrue);
  });

  test('SupabaseSyncService omits Authorization Bearer header for sb_publishable_ keys', () async {
    late http.Request captured;
    final mockClient = MockClient((request) async {
      captured = request;
      return http.Response('[{"id":1}]', 200);
    });

    final service = SupabaseSyncService(client: mockClient);
    final cfg = SupabaseConfig.fromJson({
      'url': 'https://example.supabase.co/rest/v1/',
      'anon_key': 'sb_publishable_abc123',
    });

    await service.testConnection(cfg);

    expect(captured.url.toString(), 'https://example.supabase.co/rest/v1/gymbabe_categories?select=id&limit=1');
    expect(captured.headers['apikey'], 'sb_publishable_abc123');
    expect(captured.headers.containsKey('Authorization'), isFalse);
  });

  test('SupabaseSyncService includes Authorization Bearer header for legacy JWT anon keys', () async {
    late http.Request captured;
    final mockClient = MockClient((request) async {
      captured = request;
      return http.Response('[{"id":1}]', 200);
    });

    final service = SupabaseSyncService(client: mockClient);
    const jwtKey = 'eyJhbGciOiJIUzI1NiJ9.eyJyb2xlIjoiYW5vbiJ9.signature';
    const cfg = SupabaseConfig(
      url: 'https://example.supabase.co',
      anonKey: jwtKey,
    );

    await service.testConnection(cfg);

    expect(captured.headers['apikey'], jwtKey);
    expect(captured.headers['Authorization'], 'Bearer $jwtKey');
  });
}
