// lib/widgets/system_alerts_panel.dart
//
// "System Alerts" on the admin dashboard: every failed API call the app or
// the Dyssist API reported (see ApiMonitor and ran_api/system_alerts.py).
// Repeats of the same failure are grouped into one row with a count, and
// each row explains in plain words what broke and what it means.
//
// An alert resolves itself when the same call later works again: the app
// and the server send a "recovered" row (metadata kind = 'recovered') the
// first time a call that had failed succeeds. Admins can also mark a row
// resolved by hand. Resolving marks the group's alerts read.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/api_monitor.dart';
import '../services/supabase_client.dart';
import '../theme/themed_colors.dart';

Map<String, dynamic> _metaOf(Map<String, dynamic> r) =>
    r['metadata'] is Map ? Map<String, dynamic>.from(r['metadata'] as Map) : {};

DateTime _timeOf(Map<String, dynamic> r) =>
    DateTime.tryParse('${_metaOf(r)['occurred_at'] ?? r['created_at']}')?.toLocal() ??
    DateTime.now();

/// "METHOD service endpoint" — the call an alert is about, whatever its code.
String _targetOf(Map<String, dynamic> m) =>
    '${m['target'] ?? '${m['method'] ?? ''} ${m['service'] ?? ''} ${m['endpoint'] ?? ''}'}';

class _AlertGroup {
  final String key;
  final String target;
  final String service;
  final String method;
  final String endpoint;
  final int? status;
  final List<Map<String, dynamic>> rows = [];

  /// When the same call last worked again after this failure, if it has.
  DateTime? recoveredAt;
  List<Map<String, dynamic>> recoveryRows = const [];

  _AlertGroup(this.key, this.target, this.service, this.method, this.endpoint, this.status);

  Map<String, dynamic> get latest => rows.first;
  Map<String, dynamic> get latestMeta => _metaOf(latest);
  DateTime get lastSeen => _timeOf(latest);
  DateTime get firstSeen => _timeOf(rows.last);
  Set<String> get sources => {for (final r in rows) '${_metaOf(r)['source'] ?? 'app'}'};
  Set<String> get platforms => {for (final r in rows) '${_metaOf(r)['platform'] ?? '?'}'};

  bool get autoResolved => recoveredAt != null && !recoveredAt!.isBefore(lastSeen);
  bool get markedResolved => rows.every((r) => r['is_read'] == true);
  bool get resolved => autoResolved || markedResolved;
}

// ── Plain-English explanations ─────────────────────────────────────────

/// Database tables, in words an admin will recognise.
const _tables = {
  'activity_sessions': 'game sessions',
  'activity_attempts': 'game answers',
  'activities': 'the games list',
  'children': 'child profiles',
  'profiles': 'user profiles',
  'notifications': 'notifications',
  'assignments': 'assignments',
  'assessment_sessions': 'Sound Games assessments',
  'assessment_results': 'Sound Games answers',
  'assessment_questions': 'assessment questions',
  'ran_results': 'Quick Naming results',
  'writing_assessments': 'Writing Quest results',
  'phonics_assessment_results': 'Reading Fun results',
  'skill_tags': 'skills list',
  'word_bank': 'word bank',
  'messages': 'chat messages',
  'conversations': 'chats',
};

/// What the call was for, e.g. "Saving game sessions".
String _feature(_AlertGroup g) {
  final e = g.endpoint;
  final verb = switch (g.method.toUpperCase()) {
    'GET' => 'Loading',
    'POST' => 'Saving',
    'PATCH' || 'PUT' => 'Updating',
    'DELETE' => 'Deleting',
    _ => 'Using',
  };
  if (g.service == 'Dyssist API') {
    if (e.startsWith('/analyze-ran')) return 'Quick Naming analysis';
    if (e.startsWith('/analyze-writing')) return 'Writing Quest analysis';
    if (e.startsWith('/writing-helper')) return 'Writing helper';
    if (e.startsWith('/transcribe')) return 'Speech to text';
    if (e.startsWith('/recommendation')) return 'Recommendations';
    if (e.startsWith('/class-explain') || e.startsWith('/explain')) return 'AI explanations';
    if (e.startsWith('/child/') && e.endsWith('/recent')) return "Parent's Recent Activity";
    if (e.contains('/report')) return 'Activity report';
    if (e.startsWith('/teacher/class-analytics')) return 'Teacher analytics';
    if (e.startsWith('/teacher/')) return 'Teacher dashboard data';
    if (e.startsWith('/assignments')) return '$verb assignments';
    final first = e.split('/').where((p) => p.isNotEmpty && p != ':id').take(2).join(' ');
    return first.isEmpty ? 'Dyssist API' : '$verb ${first.replaceAll(RegExp(r'[-_]'), ' ')}';
  }
  if (g.service.startsWith('Sign-in')) return 'Signing in';
  if (g.service.startsWith('File storage')) return verb == 'Loading' ? 'Loading files and audio' : 'Uploading files';
  if (g.service.startsWith('Edge functions')) return 'Background function';
  final m = RegExp(r'/rest/v1/(?:rpc/)?([A-Za-z0-9_]+)').firstMatch(e);
  if (m != null) {
    final name = m.group(1)!;
    return '$verb ${_tables[name] ?? name.replaceAll('_', ' ')}';
  }
  return 'Request to ${g.service}';
}

/// What went wrong, in one sentence.
String _whatHappened(_AlertGroup g, String? error) {
  final s = g.status;
  final err = (error ?? '').toLowerCase();
  if (s == null) {
    if (err.contains('no response after')) {
      return 'It took too long to answer (over a minute), so the app gave up waiting.';
    }
    if (err.contains('socket') || err.contains('connection') || err.contains('host') || err.contains('network')) {
      return 'The app could not reach ${g.service} — the device was offline or the service was down.';
    }
    if (g.latestMeta['source'] == 'server') {
      return 'The server crashed while handling it.';
    }
    return 'The request failed before any answer came back.';
  }
  if (s == 404 && g.service == 'Dyssist API') {
    return 'The server does not have this feature (404). The server probably needs to be redeployed with the latest code.';
  }
  if (s == 502 || s == 503) {
    return 'The server was down or restarting ($s). On Render this usually means it was waking up or redeploying.';
  }
  if (s == 504) return 'The server took too long and timed out (504).';
  if (s == 500) return 'The server hit an error while handling it (500). See the details below.';
  if (s >= 500) return 'The server returned an error ($s).';
  return 'The request failed with code $s.';
}

/// The useful part of an error body: a JSON "detail"/"message", or plain
/// text with any HTML removed.
String? _readableError(String? raw) {
  if (raw == null) return null;
  var t = raw.trim();
  if (t.isEmpty) return null;
  try {
    final j = jsonDecode(t);
    if (j is Map) {
      final d = j['detail'] ?? j['message'] ?? j['error_description'] ?? j['error'] ?? j['hint'];
      if (d != null) t = d is String ? d : jsonEncode(d);
    }
  } catch (_) {}
  t = t.replaceAll(RegExp(r'<[^>]+>'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  return t.isEmpty ? null : t;
}

// ── Panel ──────────────────────────────────────────────────────────────

class SystemAlertsPanel extends StatefulWidget {
  const SystemAlertsPanel({super.key});

  @override
  State<SystemAlertsPanel> createState() => _SystemAlertsPanelState();
}

class _SystemAlertsPanelState extends State<SystemAlertsPanel> {
  List<_AlertGroup> _groups = const [];
  bool _loading = true;
  String? _error;
  bool _showResolved = false;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
    // New failures (and recoveries) show up without a manual refresh.
    _poll = Timer.periodic(const Duration(seconds: 60), (_) => _load(quiet: true));
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return;
    if (!quiet) setState(() => _loading = true);
    try {
      final rows = await supabase
          .from('notifications')
          .select('id, created_at, is_read, metadata')
          .eq('recipient_id', uid)
          .eq('type', ApiMonitor.type)
          .order('created_at', ascending: false)
          .limit(300);

      final groups = <String, _AlertGroup>{};
      final recoveries = <String, List<Map<String, dynamic>>>{};
      for (final raw in rows as List) {
        final r = Map<String, dynamic>.from(raw as Map);
        final m = _metaOf(r);
        if (m['kind'] == 'recovered') {
          recoveries.putIfAbsent(_targetOf(m), () => []).add(r);
          continue;
        }
        final key = '${m['key'] ?? '${m['service']} ${m['endpoint']}'}';
        groups
            .putIfAbsent(
              key,
              () => _AlertGroup(
                key,
                _targetOf(m),
                '${m['service'] ?? 'Unknown service'}',
                '${m['method'] ?? ''}',
                '${m['endpoint'] ?? ''}',
                (m['status'] as num?)?.toInt(),
              ),
            )
            .rows
            .add(r);
      }

      // Match each failure to the latest time its call worked again.
      for (final g in groups.values) {
        final rec = recoveries[g.target];
        if (rec == null || rec.isEmpty) continue;
        g.recoveryRows = rec;
        g.recoveredAt = rec.map(_timeOf).reduce((a, b) => a.isAfter(b) ? a : b);
      }

      final list = groups.values.toList()
        ..sort((a, b) {
          final open = (a.resolved ? 0 : 1).compareTo(b.resolved ? 0 : 1);
          return open != 0 ? -open : b.lastSeen.compareTo(a.lastSeen);
        });
      if (mounted) {
        setState(() {
          _groups = list;
          _loading = false;
          _error = null;
        });
      }

      // Store the automatic resolution, so it also counts as read elsewhere.
      final toMark = [
        for (final g in list)
          if (g.autoResolved) ...[
            for (final r in g.rows) if (r['is_read'] != true) r['id'],
            for (final r in g.recoveryRows) if (r['is_read'] != true) r['id'],
          ],
      ];
      if (toMark.isNotEmpty) {
        try {
          await supabase.from('notifications').update({'is_read': true}).inFilter('id', toMark);
        } catch (_) {}
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Could not load system alerts.';
        });
      }
    }
  }

  Future<void> _resolve(_AlertGroup g) async {
    final ids = [for (final r in g.rows) if (r['is_read'] != true) r['id']];
    if (ids.isEmpty) return;
    try {
      await supabase.from('notifications').update({'is_read': true}).inFilter('id', ids);
      await _load(quiet: true);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not mark as resolved.')),
        );
      }
    }
  }

  Future<void> _resolveAll() async {
    for (final g in _groups.where((g) => !g.resolved).toList()) {
      await _resolve(g);
    }
  }

  @override
  Widget build(BuildContext context) {
    final open = _groups.where((g) => !g.resolved).toList();
    final shown = _showResolved ? _groups : open;
    final red = ThemedColors.fg(const Color(0xFFDC2626));

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: open.isEmpty
              ? ThemedColors.line(const Color(0xFFE5E7EB))
              : ThemedColors.line(const Color(0xFFFCA5A5)),
          width: open.isEmpty ? 1 : 2,
        ),
        boxShadow: [BoxShadow(color: ThemedColors.bg(const Color(0x14000000)), blurRadius: 16, offset: const Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(open.isEmpty ? Icons.verified_outlined : Icons.warning_amber_rounded,
                  color: open.isEmpty ? ThemedColors.fg(const Color(0xFF10B981)) : red),
              const SizedBox(width: 10),
              Expanded(
                child: Text('System Alerts',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF333333)))),
              ),
              if (open.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFFEE2E2)), borderRadius: BorderRadius.circular(999)),
                  child: Text('${open.length} open', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: red)),
                ),
              IconButton(
                tooltip: 'Refresh',
                onPressed: _load,
                icon: Icon(Icons.refresh, color: ThemedColors.fg(const Color(0xFF6366F1))),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Parts of the app that failed for users. Repeats are grouped, and an alert '
            'resolves itself once the same thing works again.',
            style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280))),
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()))
          else if (_error != null)
            Text(_error!, style: TextStyle(color: red))
          else if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                _groups.isEmpty ? 'No failures reported.' : 'All alerts resolved.',
                style: TextStyle(fontSize: 14, color: ThemedColors.fg(const Color(0xFF047857)), fontWeight: FontWeight.w600),
              ),
            )
          else
            for (final g in shown.take(20)) _alertRow(g),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              if (_groups.length > open.length)
                TextButton(
                  onPressed: () => setState(() => _showResolved = !_showResolved),
                  child: Text(_showResolved ? 'Hide resolved' : 'Show resolved (${_groups.length - open.length})'),
                ),
              if (open.length > 1)
                TextButton(onPressed: _resolveAll, child: const Text('Mark all resolved')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _alertRow(_AlertGroup g) {
    final meta = g.latestMeta;
    final resolved = g.resolved;
    final when = DateFormat('d MMM, h:mm a');
    final rawError = meta['error']?.toString();
    final error = _readableError(rawError);
    final code = g.status == null ? 'no response' : 'code ${g.status}';
    final green = ThemedColors.fg(const Color(0xFF047857));
    final muted = ThemedColors.fg(const Color(0xFF6B7280));

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: resolved ? ThemedColors.bg(const Color(0xFFF0FDF4)) : ThemedColors.bg(const Color(0xFFFEF2F2)),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: resolved ? ThemedColors.line(const Color(0xFFBBF7D0)) : ThemedColors.line(const Color(0xFFFECACA))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text('${_feature(g)} failed',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF1F2937)))),
              ),
              const SizedBox(width: 8),
              if (resolved)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: ThemedColors.bg(const Color(0xFFDCFCE7)), borderRadius: BorderRadius.circular(999)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.check_circle, size: 14, color: green),
                    const SizedBox(width: 4),
                    Text('Resolved', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: green)),
                  ]),
                )
              else
                TextButton(onPressed: () => _resolve(g), child: const Text('Mark resolved')),
            ],
          ),
          const SizedBox(height: 4),
          Text(_whatHappened(g, rawError),
              style: TextStyle(fontSize: 14, height: 1.4, color: ThemedColors.fg(const Color(0xFF374151)))),
          if (resolved) ...[
            const SizedBox(height: 4),
            Text(
              g.autoResolved
                  ? 'Working again since ${when.format(g.recoveredAt!)} — resolved automatically.'
                  : 'Marked resolved by an admin.',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: green),
            ),
          ],
          const SizedBox(height: 6),
          Text(
            [
              g.rows.length == 1 ? 'Happened once' : 'Happened ${g.rows.length} times',
              'last ${when.format(g.lastSeen)}',
              if (g.rows.length > 1) 'first ${when.format(g.firstSeen)}',
              'reported by the ${g.sources.join(' & ')}',
            ].join(' · '),
            style: TextStyle(fontSize: 12, color: muted),
          ),
          // The raw details, for whoever fixes it.
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 4),
              dense: true,
              visualDensity: VisualDensity.compact,
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              title: Text('Technical details', style: TextStyle(fontSize: 12, color: muted)),
              children: [
                SelectableText(
                  [
                    '${g.service}: ${g.method} ${g.endpoint} ($code)',
                    if (error != null) 'Error: $error',
                    'Platform: ${g.platforms.join(', ')}',
                  ].join('\n'),
                  style: TextStyle(fontSize: 12, fontFamily: 'monospace', color: ThemedColors.fg(const Color(0xFF374151))),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
