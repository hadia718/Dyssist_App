// lib/widgets/system_alerts_panel.dart
//
// "System Alerts" on the admin dashboard: every failed API call the app or
// the Dyssist API reported (see ApiMonitor and ran_api/system_alerts.py).
// Repeats of the same failure are grouped into one row with a count.
// Marking a row resolved marks all of its alerts read.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/api_monitor.dart';
import '../services/supabase_client.dart';
import '../theme/themed_colors.dart';

class _AlertGroup {
  final String key;
  final String service;
  final String method;
  final String endpoint;
  final int? status;
  final List<Map<String, dynamic>> rows = [];
  _AlertGroup(this.key, this.service, this.method, this.endpoint, this.status);

  Map<String, dynamic> get latest => rows.first;
  Map<String, dynamic> get latestMeta => _meta(latest);
  int get unresolved => rows.where((r) => r['is_read'] != true).length;
  DateTime get lastSeen => _time(latest);
  DateTime get firstSeen => _time(rows.last);
  Set<String> get sources => {for (final r in rows) '${_meta(r)['source'] ?? 'app'}'};
  Set<String> get platforms => {for (final r in rows) '${_meta(r)['platform'] ?? '?'}'};

  static Map<String, dynamic> _meta(Map<String, dynamic> r) =>
      r['metadata'] is Map ? Map<String, dynamic>.from(r['metadata'] as Map) : {};
  static DateTime _time(Map<String, dynamic> r) =>
      DateTime.tryParse('${_meta(r)['occurred_at'] ?? r['created_at']}')?.toLocal() ??
      DateTime.now();
}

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
    // New failures show up without a manual refresh.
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
      for (final raw in rows as List) {
        final r = Map<String, dynamic>.from(raw as Map);
        final m = _AlertGroup._meta(r);
        final key = '${m['key'] ?? '${m['service']} ${m['endpoint']}'}';
        groups
            .putIfAbsent(
              key,
              () => _AlertGroup(
                key,
                '${m['service'] ?? 'Unknown service'}',
                '${m['method'] ?? ''}',
                '${m['endpoint'] ?? ''}',
                (m['status'] as num?)?.toInt(),
              ),
            )
            .rows
            .add(r);
      }
      final list = groups.values.toList()
        ..sort((a, b) {
          final open = (b.unresolved > 0 ? 1 : 0).compareTo(a.unresolved > 0 ? 1 : 0);
          return open != 0 ? open : b.lastSeen.compareTo(a.lastSeen);
        });
      if (mounted) {
        setState(() {
          _groups = list;
          _loading = false;
          _error = null;
        });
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
    for (final g in _groups.where((g) => g.unresolved > 0).toList()) {
      await _resolve(g);
    }
  }

  @override
  Widget build(BuildContext context) {
    final open = _groups.where((g) => g.unresolved > 0).toList();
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
            'Failed API calls reported by the app and the server. Repeats of the same failure are grouped.',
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
                _groups.isEmpty ? '✅ No API failures reported.' : '✅ All alerts resolved.',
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
    final resolved = g.unresolved == 0;
    final when = DateFormat('d MMM, h:mm a');
    final status = g.status == null ? 'No response' : 'HTTP ${g.status}';
    final error = meta['error']?.toString();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: resolved ? ThemedColors.bg(const Color(0xFFF9FAFB)) : ThemedColors.bg(const Color(0xFFFEF2F2)),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: resolved ? ThemedColors.line(const Color(0xFFE5E7EB)) : ThemedColors.line(const Color(0xFFFECACA))),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${g.service} · $status',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: ThemedColors.fg(const Color(0xFF1F2937)))),
                const SizedBox(height: 2),
                Text('${g.method} ${g.endpoint}',
                    style: TextStyle(fontSize: 13, fontFamily: 'monospace', color: ThemedColors.fg(const Color(0xFF374151)))),
                if (error != null && error.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(error,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                ],
                const SizedBox(height: 6),
                Text(
                  [
                    '${g.rows.length}× · last ${when.format(g.lastSeen)}',
                    if (g.rows.length > 1) 'first ${when.format(g.firstSeen)}',
                    'from ${g.sources.join(' & ')} (${g.platforms.join(', ')})',
                  ].join(' · '),
                  style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (resolved)
            Text('Resolved', style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF10B981)), fontWeight: FontWeight.w600))
          else
            TextButton(onPressed: () => _resolve(g), child: const Text('Mark resolved')),
        ],
      ),
    );
  }
}
