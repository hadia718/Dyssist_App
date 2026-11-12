import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:dyssist/services/api_monitor.dart';

void main() {
  late List<List<dynamic>> alerts; // rows posted to notifications
  late MonitoredClient client;

  // The "network": answers by path.
  final app = MockClient((req) async {
    switch (req.url.path) {
      case '/rest/v1/children':
        return http.Response('[{"id":1}]', 200, request: req);
      case '/rest/v1/broken':
        return http.Response('{"message":"db down"}', 503, request: req);
      case '/rest/v1/missing':
        return http.Response('[]', 404, request: req);
      case '/writing-helper':
        return http.Response('{"detail":"Could not read any text in that photo."}', 500, request: req);
      case '/transcribe':
        return http.Response('{"detail":"Not Found"}', 404, request: req);
      case '/offline':
        throw http.ClientException('Connection refused');
    }
    return http.Response('ok', 200, request: req);
  });

  setUp(() {
    alerts = [];
    ApiMonitor.resetForTest();
    final raw = MockClient((req) async {
      if (req.url.path == '/rest/v1/profiles') {
        return http.Response('[{"id":"admin-1"},{"id":"admin-2"}]', 200, request: req);
      }
      if (req.url.path == '/rest/v1/notifications') {
        alerts.add(jsonDecode(req.body) as List);
        return http.Response('', 201, request: req);
      }
      return http.Response('', 404, request: req);
    });
    ApiMonitor.install(
      raw: raw,
      supabaseUrl: 'https://db.example',
      anonKey: 'anon',
      apiBaseUrl: () => 'https://api.example',
      accessToken: () => 'token',
      userId: () => 'parent-1',
    );
    client = MonitoredClient(app);
  });

  Future<void> settle() => Future.delayed(const Duration(milliseconds: 20));

  test('a working call is passed through and not reported', () async {
    final r = await client.get(Uri.parse('https://db.example/rest/v1/children'));
    expect(r.body, '[{"id":1}]');
    await settle();
    expect(alerts, isEmpty);
  });

  test('a 5xx is reported to every admin, and the app still gets the answer', () async {
    final r = await client.get(Uri.parse('https://db.example/rest/v1/broken?id=eq.5'));
    expect(r.statusCode, 503);
    expect(r.body, '{"message":"db down"}');
    await settle();
    expect(alerts, hasLength(1));
    final rows = alerts.single;
    expect(rows.map((r) => r['recipient_id']), ['admin-1', 'admin-2']);
    expect(rows.first['type'], 'system_alert');
    expect(rows.first['metadata']['service'], 'Database (Supabase)');
    expect(rows.first['metadata']['endpoint'], '/rest/v1/broken');
    expect(rows.first['metadata']['status'], 503);
    expect(rows.first['metadata']['error'], contains('db down'));
  });

  test('the same failure is reported once, not every time', () async {
    for (var i = 0; i < 5; i++) {
      await client.get(Uri.parse('https://db.example/rest/v1/broken'));
    }
    await settle();
    expect(alerts, hasLength(1));
  });

  test('ids in the path are grouped as one endpoint', () {
    expect(
      ApiMonitor.endpointFor(Uri.parse(
          'https://api.example/teacher/session/1b4e28ba-2fa1-11d2-883f-0016d3cca427/report')),
      '/teacher/session/:id/report',
    );
    expect(ApiMonitor.endpointFor(Uri.parse('https://api.example/assignments/42/complete')),
        '/assignments/:id/complete');
  });

  test('a missing API endpoint (404) is reported; a database 404 is not', () async {
    await client.get(Uri.parse('https://db.example/rest/v1/missing'));
    await client.post(Uri.parse('https://api.example/transcribe'));
    await settle();
    expect(alerts, hasLength(1));
    expect(alerts.single.first['metadata']['service'], 'Dyssist API');
    expect(alerts.single.first['metadata']['endpoint'], '/transcribe');
  });

  test('no connection is reported and the error still reaches the app', () async {
    await expectLater(client.get(Uri.parse('https://api.example/offline')),
        throwsA(isA<http.ClientException>()));
    await settle();
    expect(alerts, hasLength(1));
    expect(alerts.single.first['metadata'].containsKey('status'), isFalse);
    expect(alerts.single.first['body'], contains('no response'));
  });

  test('a photo with no writing is not treated as a system fault', () async {
    final r = await client.post(Uri.parse('https://api.example/writing-helper'));
    expect(r.statusCode, 500);
    await settle();
    expect(alerts, isEmpty);
  });
}
