// lib/widgets/child_insights_panel.dart
//
// The full "AI Insights" body for the parent dashboard.
//
// Before this, the tab showed one card (the latest recommendation) plus a
// strongest / weakest pair. A parent could not see the other skills, how
// often their child practises, how each game is going, or the screening
// results. This panel shows all of it, from GET /insights/{child_id}, which
// the backend builds from saved rows only (child_skill_state,
// activity_sessions, activity_progress, the assessment tables and
// child_achievements). The "Why?" chat reads the very same report, so the
// screen and the chat cannot disagree.

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/recommendation_api_service.dart';
import '../theme/themed_colors.dart';

class ChildInsightsPanel extends StatefulWidget {
  final String childId;
  const ChildInsightsPanel({super.key, required this.childId});

  @override
  State<ChildInsightsPanel> createState() => _ChildInsightsPanelState();
}

class _ChildInsightsPanelState extends State<ChildInsightsPanel> {
  late Future<Map<String, dynamic>?> _future;

  @override
  void initState() {
    super.initState();
    _future = RecommendationApiService.insights(widget.childId);
  }

  @override
  void didUpdateWidget(ChildInsightsPanel old) {
    super.didUpdateWidget(old);
    if (old.childId != widget.childId) {
      _future = RecommendationApiService.insights(widget.childId);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>?>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(
              child: Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator(strokeWidth: 2.5)));
        }
        final data = snap.data;
        if (data == null) {
          return _card(Text(
              "Couldn't load the full picture right now. Pull to refresh or try again in a moment.",
              style: TextStyle(
                  fontSize: 13, color: ThemedColors.fg(const Color(0xFF6B7280)))));
        }
        return _body(data);
      },
    );
  }

  // ── helpers ────────────────────────────────────────────────────────────
  List<Map<String, dynamic>> _list(dynamic v) => [
        for (final e in (v as List? ?? const []))
          if (e is Map) e.cast<String, dynamic>(),
      ];

  String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  String _date(dynamic raw) {
    final d = DateTime.tryParse(raw?.toString() ?? '')?.toLocal();
    return d == null ? '—' : DateFormat('MMM d').format(d);
  }

  String _minutes(num? m) {
    if (m == null) return '—';
    if (m < 60) return '${m.round()} min';
    final h = m ~/ 60;
    final r = (m % 60).round();
    return r == 0 ? '${h}h' : '${h}h ${r}m';
  }

  Widget _card(Widget child) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: ThemedColors.bg(Colors.white),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB))),
        ),
        child: child,
      );

  Widget _title(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(text,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      );

  Widget _muted(String text) => Text(text,
      style: TextStyle(
          fontSize: 12.5,
          height: 1.4,
          color: ThemedColors.fg(const Color(0xFF6B7280))));

  Widget _stat(String label, String value) => Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          decoration: BoxDecoration(
            color: ThemedColors.bg(const Color(0xFFF8FAFC)),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(children: [
            Text(value,
                style: const TextStyle(
                    fontSize: 17, fontWeight: FontWeight.bold)),
            const SizedBox(height: 2),
            Text(label,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 11,
                    color: ThemedColors.fg(const Color(0xFF6B7280)))),
          ]),
        ),
      );

  // ── body ───────────────────────────────────────────────────────────────
  Widget _body(Map<String, dynamic> d) {
    final practice = (d['practice'] as Map?)?.cast<String, dynamic>() ?? {};
    final skills = _list(d['skills']);
    final summary = (d['skill_summary'] as Map?)?.cast<String, dynamic>() ?? {};
    final assessments =
        (d['assessments'] as Map?)?.cast<String, dynamic>() ?? {};
    final achievements = (d['achievements_earned'] as List?) ?? const [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _practiceCard(practice),
        const SizedBox(height: 16),
        _bestAndWeakest(d),
        const SizedBox(height: 16),
        _highlights(summary),
        const SizedBox(height: 16),
        _skillsCard(skills),
        const SizedBox(height: 16),
        _gamesCard(_list(practice['games'])),
        const SizedBox(height: 16),
        _recentCard(_list(practice['recent_sessions'])),
        if (assessments.keys.any((k) => k != 'note')) ...[
          const SizedBox(height: 16),
          _assessmentsCard(assessments),
        ],
        if (achievements.isNotEmpty) ...[
          const SizedBox(height: 16),
          _card(Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title('Achievements earned (${achievements.length})'),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final a in achievements)
                  Chip(
                    label: Text(_cap(a.toString()),
                        style: const TextStyle(fontSize: 12)),
                    visualDensity: VisualDensity.compact,
                  ),
              ]),
            ],
          )),
        ],
        const SizedBox(height: 12),
        _muted(
            'Numbers come from your child\'s saved practice. Tap "Why?" at the top to ask the assistant anything about them.'),
      ],
    );
  }

  Widget _practiceCard(Map<String, dynamic> p) {
    final last = p['days_since_last_active'];
    final lastText = last == null
        ? 'No finished sessions yet'
        : last == 0
            ? 'Last practised today'
            : 'Last practised ${last == 1 ? 'yesterday' : '$last days ago'} (${_date(p['last_active'])})';
    return _card(Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _title('Practice habits'),
        Row(children: [
          _stat('Sessions done', '${p['sessions_completed_total'] ?? 0}'),
          _stat('Total time', _minutes(p['total_practice_minutes'] as num?)),
          _stat('Day streak', '${p['current_streak_days'] ?? 0}'),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          _stat('Sessions, 7 days', '${p['sessions_last_7_days'] ?? 0}'),
          _stat('Time, 7 days', _minutes(p['minutes_last_7_days'] as num?)),
          _stat('Active days, 7', '${p['days_active_last_7'] ?? 0}'),
        ]),
        const SizedBox(height: 10),
        _muted(lastText),
        if ((p['sessions_not_finished'] ?? 0) != 0)
          _muted('${p['sessions_not_finished']} session(s) were started but not finished.'),
      ],
    ));
  }

  /// Strongest and weakest skill and game. When no skill has enough tries
  /// yet the backend sends early signals and says so; we repeat that caveat.
  Widget _bestAndWeakest(Map<String, dynamic> d) {
    Map<String, dynamic>? m(String k) => (d[k] as Map?)?.cast<String, dynamic>();
    final ss = m('strongest_skill');
    final ws = m('weakest_skill');
    final sg = m('strongest_game');
    final wg = m('weakest_game');

    String skillLine(Map<String, dynamic> x) {
      final pct = x['mastery_percent'] ?? x['accuracy_percent'];
      final early = '${x['evidence']}'.startsWith('early');
      return '${_cap('${x['skill']}')}: $pct% '
          '${x['mastery_percent'] != null ? 'mastery' : 'correct'} '
          'over ${x['tries_counted']} tries${early ? ' (early signal)' : ''}';
    }

    String gameLine(Map<String, dynamic> x) =>
        '${x['game']}: ${x['average_accuracy_last_5_sessions_percent']}% '
        'average over ${x['sessions_completed']} '
        '${x['sessions_completed'] == 1 ? 'session' : 'sessions'}';

    final rows = <(String, String)>[
      if (ss != null) ('Strongest skill', skillLine(ss)),
      if (ws != null) ('Needs most practice', skillLine(ws)),
      if (sg != null) ('Strongest game', gameLine(sg)),
      if (wg != null) ('Hardest game', gameLine(wg)),
    ];
    return _card(Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _title('Strongest and weakest'),
        if (rows.isEmpty)
          _muted('Play a few games and this will fill in.')
        else
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.$1,
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w600)),
                  Text(r.$2, style: const TextStyle(fontSize: 13.5, height: 1.4)),
                ],
              ),
            ),
        if (rows.isNotEmpty)
          _muted('"Early signal" means fewer than 8 tries so far, so it may change.'),
      ],
    ));
  }

  Widget _highlights(Map<String, dynamic> s) {
    List<String> names(String k) =>
        [for (final e in (s[k] as List? ?? const [])) e.toString()];
    final rows = <(Color, Color, IconData, String, List<String>)>[
      (const Color(0xFFFFF7ED), const Color(0xFF92400E), Icons.flag,
          'Needs practice', names('needs_practice')),
      (const Color(0xFFEFF6FF), const Color(0xFF1E40AF), Icons.trending_up,
          'Developing', names('developing')),
      (const Color(0xFFF0FDF4), const Color(0xFF065F46), Icons.check_circle,
          'Mastered', names('mastered')),
      (const Color(0xFFF0FDF4), const Color(0xFF065F46), Icons.north_east,
          'Improving lately', names('improving_recently')),
      (const Color(0xFFFEF2F2), const Color(0xFF991B1B), Icons.south_east,
          'Slipping lately', names('slipping_recently')),
      (const Color(0xFFFFFBEB), const Color(0xFF92400E), Icons.lightbulb,
          'Leans on hints a lot', names('relies_on_hints_a_lot')),
      (const Color(0xFFF8FAFC), const Color(0xFF64748B), Icons.hourglass_empty,
          'Not enough tries yet', names('not_enough_tries_yet')),
    ].where((r) => r.$5.isNotEmpty).toList();

    return _card(Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _title('At a glance'),
        if (rows.isEmpty)
          _muted(
              'Not enough practice yet for a summary. A skill needs at least a handful of recent tries before we say how it is going.'),
        for (final r in rows) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: ThemedColors.bg(r.$1),
                borderRadius: BorderRadius.circular(10)),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(r.$3, size: 18, color: ThemedColors.fg(r.$2)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('${r.$4}: ${r.$5.map(_cap).join(', ')}',
                      style: TextStyle(
                          fontSize: 13,
                          height: 1.4,
                          color: ThemedColors.fg(r.$2))),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    ));
  }

  Color _bandColor(String? band) => switch (band) {
        'struggling' => const Color(0xFFF97316),
        'developing' => const Color(0xFF5B9BD5),
        'mastered' => const Color(0xFF10B981),
        _ => const Color(0xFF94A3B8),
      };

  String _bandLabel(String? band) => switch (band) {
        'struggling' => 'Needs practice',
        'developing' => 'Developing',
        'mastered' => 'Mastered',
        _ => 'Not enough tries',
      };

  Widget _skillsCard(List<Map<String, dynamic>> skills) {
    return _card(Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _title('All skills (${skills.length})'),
        if (skills.isEmpty)
          _muted('No skills practised yet.')
        else ...[
          _muted(
              'Mastery gives half credit for answers that needed a hint, so it can be lower than plain accuracy. Each skill looks at up to the last 20 tries.'),
          const SizedBox(height: 10),
          for (final s in skills) _skillTile(s),
        ],
      ],
    ));
  }

  Widget _skillTile(Map<String, dynamic> s) {
    final band = s['band'] as String?;
    final color = _bandColor(band);
    final mastery = (s['mastery_percent'] as num?)?.toInt();
    final acc = (s['accuracy_percent'] as num?)?.toInt();
    final hints = (s['hint_use_percent'] as num?)?.toInt();
    final tries = (s['tries_counted'] as num?)?.toInt() ?? 0;
    final trend = (s['recent_vs_previous_change_points'] as num?)?.toInt();
    final secs = (s['typical_answer_time_seconds'] as num?);
    final misses = [
      for (final m in (s['most_missed_items'] as List? ?? const [])) m.toString()
    ];

    final details = <String>[
      if (acc != null) '$acc% correct of the last $tries tries',
      if (hints != null) 'hints used on $hints%',
      if (secs != null) 'about ${secs.toStringAsFixed(1)}s per answer',
    ];

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ThemedColors.bg(Colors.white),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ThemedColors.line(const Color(0xFFE5E7EB))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text(_cap('${s['skill'] ?? ''}'),
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600)),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: ThemedColors.bg(color).withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(_bandLabel(band),
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: ThemedColors.bg(color))),
            ),
          ]),
          if (mastery != null && band != 'insufficient_data') ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: mastery / 100,
                minHeight: 7,
                backgroundColor: ThemedColors.bg(const Color(0xFFE5E7EB)),
                valueColor: AlwaysStoppedAnimation(ThemedColors.bg(color)),
              ),
            ),
            const SizedBox(height: 4),
            _muted('Mastery $mastery%'),
          ],
          if (band == 'insufficient_data') ...[
            _muted('Early signal from only $tries tries; we need a few more before saying how this is going.'),
            if (details.isNotEmpty) _muted(details.join(' · ')),
          ] else if (details.isNotEmpty)
            _muted(details.join(' · ')),
          if (trend != null && trend != 0 && band != 'insufficient_data')
            _muted(trend > 0
                ? 'Getting better: last 5 tries are $trend points up on the 5 before.'
                : 'Slipping: last 5 tries are ${-trend} points down on the 5 before.'),
          if (misses.isNotEmpty)
            _muted('Most missed: ${misses.take(3).join(', ')}'),
        ],
      ),
    );
  }

  Widget _gamesCard(List<Map<String, dynamic>> games) {
    return _card(Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _title('How each game is going'),
        if (games.isEmpty) _muted('No finished games yet.'),
        for (final g in games)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${g['game']}',
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w600)),
                _muted(
                  '${g['sessions_completed']} sessions · ${_minutes(g['total_minutes'] as num?)} · '
                  'latest ${g['latest_accuracy_percent'] ?? '—'}% · '
                  'avg of last 5: ${g['average_accuracy_last_5_sessions_percent'] ?? '—'}% · '
                  'level ${g['level_unlocked'] ?? g['highest_level_played']} unlocked · '
                  'last played ${_date(g['last_played'])}',
                ),
              ],
            ),
          ),
      ],
    ));
  }

  Widget _recentCard(List<Map<String, dynamic>> recent) {
    return _card(Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _title('Latest sessions'),
        if (recent.isEmpty) _muted('Nothing finished yet.'),
        for (final r in recent)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              SizedBox(width: 56, child: _muted(_date(r['date']))),
              Expanded(
                  child: Text('${r['game']} · Level ${r['level'] ?? 1}',
                      style: const TextStyle(fontSize: 13))),
              Text(
                  r['accuracy_percent'] == null
                      ? '—'
                      : '${r['accuracy_percent']}%',
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600)),
            ]),
          ),
      ],
    ));
  }

  Widget _assessmentsCard(Map<String, dynamic> a) {
    Map<String, dynamic>? m(String k) => (a[k] as Map?)?.cast<String, dynamic>();
    final lines = <String>[];
    final rf = m('reading_fun');
    if (rf != null) {
      lines.add('Reading Fun: ${rf['accuracy_percent']}% accuracy (${_date(rf['date'])})');
    }
    final qn = m('quick_naming');
    if (qn != null) {
      lines.add('Quick Naming: score ${qn['score'] ?? '—'}, ${qn['result'] ?? 'no label'} (${_date(qn['date'])})');
    }
    final wq = m('writing_quest');
    if (wq != null) {
      final flagged = [for (final f in (wq['areas_flagged'] as List? ?? const [])) f.toString()];
      lines.add('Writing Quest: ${wq['result'] ?? 'done'}'
          '${flagged.isEmpty ? '' : '; worth practising: ${flagged.join(', ')}'} (${_date(wq['date'])})');
    }
    final sg = m('sound_games');
    if (sg != null) {
      final parts = (sg['part_scores_percent'] as Map?)?.cast<String, dynamic>() ?? {};
      lines.add('Sound Games: score ${sg['score'] ?? '—'}, ${sg['result'] ?? 'no label'}'
          '${parts.isEmpty ? '' : ' (${parts.entries.map((e) => '${e.key} ${e.value}%').join(', ')})'}'
          ' (${_date(sg['date'])})');
    }
    return _card(Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _title('Screening activities (latest)'),
        for (final l in lines)
          Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(l, style: const TextStyle(fontSize: 13, height: 1.4))),
        _muted('These show where practice may help. They are not a diagnosis.'),
      ],
    ));
  }
}
