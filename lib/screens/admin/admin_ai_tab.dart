import 'package:flutter/material.dart';
import '../../services/admin_service.dart';

import '../../theme/themed_colors.dart';
class AdminAIModelsTab extends StatefulWidget {
  const AdminAIModelsTab({super.key});

  @override
  State<AdminAIModelsTab> createState() => _AdminAIModelsTabState();
}

class _AdminAIModelsTabState extends State<AdminAIModelsTab> {
  static const Map<String, int> _timeframes = {
    'Last 24 Hours': 1,
    'Last 7 Days': 7,
    'Last 30 Days': 30,
    'All Time': 36500,
  };

  String _timeframe = 'Last 30 Days';
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await AdminService.learningInsights(
          days: _timeframes[_timeframe] ?? 30);
      if (!mounted) return;
      setState(() {
        _data = res;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load learning insights.';
        _loading = false;
      });
    }
  }

  // ─── helpers ───────────────────────────────────────────────────────────────

  double? _num(dynamic v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }

  int _int(dynamic v) => _num(v)?.round() ?? 0;

  List<Map<String, dynamic>> _list(dynamic v) {
    if (v is! List) return [];
    return v.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  String _pct(dynamic v) {
    final n = _num(v);
    return n == null ? '—' : '${n.toStringAsFixed(1)}%';
  }

  Color _accColor(double? a) {
    if (a == null) return ThemedColors.fg(const Color(0xFF9CA3AF));
    if (a >= 80) return ThemedColors.bg(const Color(0xFF10B981));
    if (a >= 50) return ThemedColors.bg(const Color(0xFFF59E0B));
    return ThemedColors.bg(const Color(0xFFEF4444));
  }

  String _pretty(dynamic v) {
    final s = (v ?? '').toString().replaceAll('_', ' ').trim();
    if (s.isEmpty) return '—';
    return s[0].toUpperCase() + s.substring(1);
  }

  // ─── small widgets ─────────────────────────────────────────────────────────

  Widget _box({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB))),
      ),
      child: child,
    );
  }

  Widget _section(String title, String subtitle, Widget child) {
    return _box(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: ThemedColors.fg(const Color(0xFF333333)))),
          const SizedBox(height: 4),
          Text(subtitle,
              style: TextStyle(fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }

  Widget _empty(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(text,
          style: TextStyle(fontSize: 13, color: ThemedColors.fg(const Color(0xFF9CA3AF)))),
    );
  }

  Widget _bar(double? value, Color color) {
    final f = ((value ?? 0) / 100).clamp(0.0, 1.0).toDouble();
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: Stack(
        children: [
          Container(height: 8, color: ThemedColors.bg(const Color(0xFFE5E7EB))),
          FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: f,
            child: Container(height: 8, color: color),
          ),
        ],
      ),
    );
  }

  Widget _statCard(String label, String value, IconData icon, Color color,
      double width) {
    return SizedBox(
      width: width,
      child: _box(
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: TextStyle(
                          fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                  const SizedBox(height: 2),
                  Text(value,
                      style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: ThemedColors.fg(const Color(0xFF333333)))),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// One row: title, percentage on the right, bar, and a small detail line.
  Widget _metricRow({
    required String title,
    required double? percent,
    required String detail,
  }) {
    final color = _accColor(percent);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(title,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: ThemedColors.fg(const Color(0xFF333333)))),
              ),
              Text(_pct(percent),
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: color)),
            ],
          ),
          const SizedBox(height: 6),
          _bar(percent, color),
          const SizedBox(height: 4),
          Text(detail,
              style: TextStyle(fontSize: 11, color: ThemedColors.fg(const Color(0xFF6B7280)))),
        ],
      ),
    );
  }

  // ─── sections ──────────────────────────────────────────────────────────────

  Widget _domainSection(List<Map<String, dynamic>> rows) {
    return _section(
      'Accuracy by skill domain',
      'From individual answers, grouped by the skill they practise.',
      rows.isEmpty
          ? _empty('No answered questions in this period.')
          : Column(
        children: rows.map((r) {
          final ms = _num(r['median_response_ms']);
          return _metricRow(
            title: _pretty(r['domain']),
            percent: _num(r['accuracy_percent']),
            detail:
            '${_int(r['attempts'])} answers · ${_int(r['children'])} children · '
                'hints used ${_pct(r['hint_rate_percent'])} · '
                'median time ${ms == null ? '—' : '${(ms / 1000).toStringAsFixed(1)}s'}',
          );
        }).toList(),
      ),
    );
  }

  Widget _activitySection(List<Map<String, dynamic>> rows) {
    return _section(
      'Results by activity',
      'Average session accuracy for each activity.',
      rows.isEmpty
          ? _empty('No activity sessions in this period.')
          : Column(
        children: rows.map((r) {
          return _metricRow(
            title: (r['name'] ?? r['code'] ?? 'Activity').toString(),
            percent: _num(r['accuracy_percent']),
            detail:
            '${_pretty(r['domain'])} · ${_int(r['sessions'])} sessions · '
                '${_int(r['completed'])} completed · ${_int(r['children'])} children',
          );
        }).toList(),
      ),
    );
  }

  Widget _ageSection(List<Map<String, dynamic>> rows) {
    return _section(
      'Accuracy by age band',
      'Average session accuracy for each age group.',
      rows.isEmpty
          ? _empty('No sessions with an age band in this period.')
          : Column(
        children: rows.map((r) {
          return _metricRow(
            title: 'Age ${r['age_band']}',
            percent: _num(r['accuracy_percent']),
            detail:
            '${_int(r['sessions'])} sessions · ${_int(r['completed'])} completed · '
                '${_int(r['children'])} children',
          );
        }).toList(),
      ),
    );
  }

  Widget _skillSection(List<Map<String, dynamic>> rows) {
    final shown = rows.take(10).toList();
    return _section(
      'Most practised skills',
      'Top 10 skills by number of answers.',
      shown.isEmpty
          ? _empty('No skill data in this period.')
          : Column(
        children: shown.map((r) {
          return _metricRow(
            title: (r['name'] ?? r['tag'] ?? 'Skill').toString(),
            percent: _num(r['accuracy_percent']),
            detail:
            '${_pretty(r['domain'])} · ${_int(r['attempts'])} answers · '
                '${_int(r['children'])} children',
          );
        }).toList(),
      ),
    );
  }

  Widget _masterySection(Map<String, dynamic> bands, List<Map<String, dynamic>> skills) {
    final bandEntries = bands.entries.toList();
    return _section(
      'Skill mastery (all time)',
      'Current mastery state across all children. Not affected by the time filter.',
      (bandEntries.isEmpty && skills.isEmpty)
          ? _empty('No mastery data yet.')
          : Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (bandEntries.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: bandEntries.map((e) {
                return Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: ThemedColors.bg(const Color(0xFFEEF2FF)),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text('${_pretty(e.key)}: ${_int(e.value)}',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: ThemedColors.fg(const Color(0xFF6366F1)))),
                );
              }).toList(),
            ),
          if (bandEntries.isNotEmpty && skills.isNotEmpty)
            const SizedBox(height: 16),
          ...skills.take(10).map((r) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text((r['name'] ?? r['tag'] ?? 'Skill').toString(),
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: ThemedColors.fg(const Color(0xFF333333)))),
                  ),
                  Text('${_int(r['children'])} children',
                      style: TextStyle(
                          fontSize: 12, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                  const SizedBox(width: 12),
                  Text('avg ${_num(r['avg_mastery'])?.toStringAsFixed(1) ?? '—'}',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: ThemedColors.fg(const Color(0xFF333333)))),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  // ─── build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Container(
      color: ThemedColors.bg(const Color(0xFFF1F3F9)),
      child: LayoutBuilder(builder: (context, c) {
        final mobile = c.maxWidth < 700;
        final pad = mobile ? 16.0 : 32.0;
        final inner = c.maxWidth - pad * 2;
        final cardW = mobile ? inner : (inner - 32) / 3;

        final d = _data;
        final totals = d == null
            ? <String, dynamic>{}
            : Map<String, dynamic>.from((d['totals'] ?? {}) as Map);
        final bandsRaw = d?['mastery_bands'];
        final bands = bandsRaw is Map
            ? Map<String, dynamic>.from(bandsRaw)
            : <String, dynamic>{};

        return SingleChildScrollView(
          padding: EdgeInsets.all(pad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Wrap(
                spacing: 16,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Learning Insights',
                          style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: ThemedColors.fg(const Color(0xFF333333)))),
                      const SizedBox(height: 4),
                      Text('How children are doing across skills and activities',
                          style: TextStyle(
                              fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)))),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: ThemedColors.bg(Colors.white),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: ThemedColors.line(const Color(0xFFE5E7EB)), width: 2),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: _timeframe,
                            items: _timeframes.keys
                                .map((k) => DropdownMenuItem(
                                value: k, child: Text(k)))
                                .toList(),
                            onChanged: _loading
                                ? null
                                : (v) {
                              if (v == null) return;
                              setState(() => _timeframe = v);
                              _load();
                            },
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Refresh',
                        onPressed: _loading ? null : _load,
                        icon: const Icon(Icons.refresh),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_loading) const LinearProgressIndicator(minHeight: 3),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: ThemedColors.bg(const Color(0xFFFEE2E2)),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: ThemedColors.line(const Color(0xFFFCA5A5))),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.error_outline,
                          color: ThemedColors.fg(const Color(0xFFDC2626))),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(_error!,
                            style: TextStyle(
                                color: ThemedColors.fg(const Color(0xFFDC2626)),
                                fontWeight: FontWeight.w600)),
                      ),
                      TextButton(onPressed: _load, child: const Text('Retry')),
                    ],
                  ),
                ),
              ],
              if (d != null) ...[
                const SizedBox(height: 16),
                Wrap(
                  spacing: 16,
                  runSpacing: 16,
                  children: [
                    _statCard('Answers recorded', '${_int(totals['attempts'])}',
                        Icons.quiz_outlined, ThemedColors.bg(const Color(0xFF6366F1)), cardW),
                    _statCard('Children practising',
                        '${_int(totals['children'])}', Icons.child_care,
                        ThemedColors.bg(const Color(0xFF8B5CF6)), cardW),
                    _statCard('Answer accuracy', _pct(totals['accuracy_percent']),
                        Icons.check_circle_outline,
                        _accColor(_num(totals['accuracy_percent'])), cardW),
                  ],
                ),
                const SizedBox(height: 16),
                _domainSection(_list(d['by_domain'])),
                const SizedBox(height: 16),
                _activitySection(_list(d['by_activity'])),
                const SizedBox(height: 16),
                _ageSection(_list(d['by_age_band'])),
                const SizedBox(height: 16),
                _skillSection(_list(d['by_skill'])),
                const SizedBox(height: 16),
                _masterySection(bands, _list(d['mastery_by_skill'])),
                const SizedBox(height: 16),
                Text(
                  'All figures come from real activity data. Speech recognition, '
                      'text-to-speech and classifier accuracy are not tracked, so they are not shown.',
                  style: TextStyle(fontSize: 11, color: ThemedColors.fg(const Color(0xFF9CA3AF))),
                ),
              ],
            ],
          ),
        );
      }),
    );
  }
}