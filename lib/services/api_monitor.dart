// lib/services/api_monitor.dart
//
// Reports failed network calls to the admins, as "system alerts" in the
// admin dashboard (see SystemAlertsPanel).
//
// Every request the app makes goes through [MonitoredClient]: Supabase is
// given it as its http client, and main() runs the app inside
// http.runWithClient so the plain http.get/post/MultipartRequest calls to the
// Dyssist API use it too. A request counts as failed when:
//   * the server answers 5xx (it broke),
//   * the Dyssist API answers 404 (the endpoint isn't deployed),
//   * there is no connection or the request throws, or
//   * no answer has arrived after [_slowAfter].
// Ordinary answers like 401/403/422 are part of normal use and not reported.
//
// Each failure becomes one row per admin in the existing `notifications`
// table (type 'system_alert') — no new table. The same failure is reported
// at most once per [_repeatAfter] from a device, and at most
// [_maxPerHour] alerts an hour in total, so an outage can't flood anything.
// The backend reports its own crashes the same way (ran_api/system_alerts.py).

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class ApiMonitor {
  ApiMonitor._();

  static const type = 'system_alert';

  static http.Client? _raw;
  static String _supabaseUrl = '';
  static String _anonKey = '';
  static String Function() _apiBaseUrl = () => '';
  static String? Function() _accessToken = () => null;
  static String? Function() _userId = () => null;

  static const _repeatAfter = Duration(minutes: 10);
  static const _maxPerHour = 30;
  static const _slowAfter = Duration(seconds: 60);

  static final Map<String, DateTime> _lastSent = {};

  /// Calls that failed on this device and haven't worked since
  /// ("METHOD service endpoint"). The next success sends a "recovered" row
  /// so the admin's alert resolves itself.
  static final Set<String> _failing = {};

  static String targetFor(http.BaseRequest request) =>
      '${request.method} ${serviceFor(request.url)} ${endpointFor(request.url)}';
  static final List<DateTime> _sentThisHour = [];
  static List<String>? _adminIds;
  static DateTime? _adminIdsAt;

  /// Called once from main(). [raw] is an unmonitored client used for the
  /// alerts themselves, so a failing alert can never report itself.
  static void install({
    required http.Client raw,
    required String supabaseUrl,
    required String anonKey,
    required String Function() apiBaseUrl,
    required String? Function() accessToken,
    required String? Function() userId,
  }) {
    _raw = raw;
    _supabaseUrl = supabaseUrl.replaceAll(RegExp(r'/+$'), '');
    _anonKey = anonKey;
    _apiBaseUrl = apiBaseUrl;
    _accessToken = accessToken;
    _userId = userId;
  }

  // ── Classifying requests ───────────────────────────────────────────

  static bool _isApi(Uri url) {
    final base = _apiBaseUrl();
    return base.isNotEmpty && url.toString().startsWith(base);
  }

  static bool isFailure(http.BaseRequest request, int status) =>
      status >= 500 || (status == 404 && _isApi(request.url));

  /// Server errors that describe the user's input rather than a fault.
  static const _notFaults = [
    'Could not read any text', // writing helper: a photo with no writing
  ];

  /// "Database (Supabase)", "Dyssist API", or the host for anything else.
  static String serviceFor(Uri url) {
    if (_supabaseUrl.isNotEmpty && url.toString().startsWith(_supabaseUrl)) {
      final p = url.path;
      if (p.startsWith('/rest/')) return 'Database (Supabase)';
      if (p.startsWith('/auth/')) return 'Sign-in (Supabase Auth)';
      if (p.startsWith('/storage/')) return 'File storage (Supabase)';
      if (p.startsWith('/functions/')) return 'Edge functions (Supabase)';
      return 'Supabase';
    }
    if (_isApi(url)) return 'Dyssist API';
    return url.host;
  }

  /// The path with ids blanked, so one broken endpoint is one alert
  /// whichever child or session it was called for.
  static String endpointFor(Uri url) => url.path
      .replaceAll(RegExp(r'[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'), ':id')
      .replaceAll(RegExp(r'/\d+(?=/|$)'), '/:id');

  // ── Reporting ──────────────────────────────────────────────────────

  /// Records one failure. Never throws and never blocks the caller.
  static void report(http.BaseRequest request, {int? status, String? error}) {
    if (_raw == null) return;
    final service = serviceFor(request.url);
    final endpoint = endpointFor(request.url);
    final key = '${request.method} $service $endpoint ${status ?? 'error'}';
    _failing.add(targetFor(request));

    final now = DateTime.now();
    final last = _lastSent[key];
    if (last != null && now.difference(last) < _repeatAfter) return;
    _sentThisHour.removeWhere((t) => now.difference(t) > const Duration(hours: 1));
    if (_sentThisHour.length >= _maxPerHour) return;
    _lastSent[key] = now;
    _sentThisHour.add(now);

    debugPrint('[ApiMonitor] $key ${error ?? ''}');
    unawaited(_send(
      key: key,
      service: service,
      method: request.method,
      endpoint: endpoint,
      status: status,
      error: error,
      at: now,
    ));
  }

  static Map<String, String> _headers(String token) => {
        'apikey': _anonKey,
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      };

  static Future<void> _send({
    required String key,
    required String service,
    required String method,
    required String endpoint,
    required int? status,
    required String? error,
    required DateTime at,
  }) async {
    final token = _accessToken();
    final raw = _raw;
    if (token == null || raw == null || _supabaseUrl.isEmpty) return; // signed out: nobody to write as
    try {
      final admins = await _admins(raw, token);
      if (admins.isEmpty) return;
      final what = status == null ? 'no response' : 'HTTP $status';
      final detail = (error ?? '').trim();
      final short = detail.length > 300 ? '${detail.substring(0, 300)}…' : detail;
      final rows = [
        for (final id in admins)
          {
            'recipient_id': id,
            'type': type,
            'title': '$service failed',
            'body': '$method $endpoint — $what${short.isEmpty ? '' : ': $short'}',
            'is_read': false,
            'metadata': {
              'key': key,
              'source': 'app',
              'service': service,
              'method': method,
              'endpoint': endpoint,
              'target': '$method $service $endpoint',
              if (status != null) 'status': status,
              if (short.isNotEmpty) 'error': short,
              'platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
              if (_userId() != null) 'user_id': _userId(),
              'occurred_at': at.toUtc().toIso8601String(),
            },
          },
      ];
      final r = await raw.post(
        Uri.parse('$_supabaseUrl/rest/v1/notifications'),
        headers: {..._headers(token), 'Prefer': 'return=minimal'},
        body: jsonEncode(rows),
      );
      if (r.statusCode >= 300) {
        debugPrint('[ApiMonitor] could not save alert (${r.statusCode}): ${r.body}');
      }
    } catch (e) {
      debugPrint('[ApiMonitor] could not save alert: $e');
    }
  }

  /// Called for every answered request; sends a "recovered" alert the first
  /// time a call that had failed works again. Never throws.
  static void reportSuccess(http.BaseRequest request, int status) {
    if (_raw == null || status >= 400 || _failing.isEmpty) return;
    final target = targetFor(request);
    if (!_failing.remove(target)) return;
    unawaited(_sendRecovered(request, target));
  }

  static Future<void> _sendRecovered(http.BaseRequest request, String target) async {
    final token = _accessToken();
    final raw = _raw;
    if (token == null || raw == null || _supabaseUrl.isEmpty) return;
    try {
      final admins = await _admins(raw, token);
      if (admins.isEmpty) return;
      final service = serviceFor(request.url);
      final endpoint = endpointFor(request.url);
      final rows = [
        for (final id in admins)
          {
            'recipient_id': id,
            'type': type,
            'title': '$service working again',
            'body': '${request.method} $endpoint is answering normally again.',
            'is_read': false,
            'metadata': {
              'kind': 'recovered',
              'target': target,
              'source': 'app',
              'service': service,
              'method': request.method,
              'endpoint': endpoint,
              'platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
              'occurred_at': DateTime.now().toUtc().toIso8601String(),
            },
          },
      ];
      final r = await raw.post(
        Uri.parse('$_supabaseUrl/rest/v1/notifications'),
        headers: {..._headers(token), 'Prefer': 'return=minimal'},
        body: jsonEncode(rows),
      );
      if (r.statusCode >= 300) {
        debugPrint('[ApiMonitor] could not save recovery (${r.statusCode}): ${r.body}');
      }
    } catch (e) {
      debugPrint('[ApiMonitor] could not save recovery: $e');
    }
  }

  static Future<List<String>> _admins(http.Client raw, String token) async {
    final at = _adminIdsAt;
    if (_adminIds != null && at != null && DateTime.now().difference(at) < const Duration(minutes: 30)) {
      return _adminIds!;
    }
    final r = await raw.get(
      Uri.parse('$_supabaseUrl/rest/v1/profiles?select=id&role=eq.admin'),
      headers: _headers(token),
    );
    if (r.statusCode != 200) return const [];
    _adminIds = [
      for (final row in jsonDecode(r.body) as List) row['id'].toString(),
    ];
    _adminIdsAt = DateTime.now();
    return _adminIds!;
  }

  @visibleForTesting
  static void resetForTest() {
    _lastSent.clear();
    _sentThisHour.clear();
    _failing.clear();
    _adminIds = null;
    _adminIdsAt = null;
  }
}

/// Passes every request through, reporting the ones that fail.
class MonitoredClient extends http.BaseClient {
  final http.Client _inner;
  MonitoredClient(this._inner);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    var finished = false;
    // Callers put their own timeouts on the future; this catches a request
    // that never answers even when nobody is waiting for it any more.
    final slow = Timer(ApiMonitor._slowAfter, () {
      if (!finished) {
        ApiMonitor.report(request,
            error: 'No response after ${ApiMonitor._slowAfter.inSeconds} seconds');
      }
    });
    try {
      final response = await _inner.send(request);
      finished = true;
      slow.cancel();
      if (!ApiMonitor.isFailure(request, response.statusCode)) {
        ApiMonitor.reportSuccess(request, response.statusCode);
        return response;
      }

      // Read the error body for the alert, then hand the caller an
      // identical response.
      final bytes = await response.stream.toBytes();
      final body = utf8.decode(bytes, allowMalformed: true);
      if (!ApiMonitor._notFaults.any(body.contains)) {
        ApiMonitor.report(request, status: response.statusCode, error: body);
      }
      return http.StreamedResponse(
        Stream.value(bytes),
        response.statusCode,
        contentLength: bytes.length,
        request: response.request,
        headers: response.headers,
        isRedirect: response.isRedirect,
        persistentConnection: response.persistentConnection,
        reasonPhrase: response.reasonPhrase,
      );
    } catch (e) {
      finished = true;
      slow.cancel();
      ApiMonitor.report(request, error: e.toString());
      rethrow;
    }
  }

  // The inner client is shared app-wide (Supabase + every http.get/post), so
  // it must never be closed here. Top-level http.get/post call close() after
  // each request; closing the shared client would kill all later requests.
  @override
  void close() {}
}
