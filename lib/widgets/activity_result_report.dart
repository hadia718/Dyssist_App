// lib/widgets/activity_result_report.dart
//
// The result shown to the child at the end of every activity: the score box
// (with when it was finished and how long it took), the skill breakdown, and
// a button to download the full report as a PDF. The PDF holds everything —
// session details, question-by-question review and "what this means" — see
// ActivityReportData.
//
// The answers come from ActivityRunLog (filled in as the game saves them);
// if that is empty — e.g. the app restarted — they are read back from the
// database by session id. A game with no session (offline) still gets the
// summary from the numbers it passes in.
//
// Finishing an activity a teacher assigned also notifies the parent and the
// teacher, with this report attached (see AssignmentReportNotifier).

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/activity_report.dart';
import '../services/activity_run_log.dart';
import '../services/assignment_report_notifier.dart';
import '../services/child_service.dart';
import '../services/supabase_client.dart';

class ActivityResultReport extends StatefulWidget {
  /// The `activity_sessions.id` of the playthrough, if one was saved.
  final String? sessionId;
  final String activityName;
  final int? levelNumber;

  /// The score the game itself shows (e.g. "independent accuracy"), so the
  /// report agrees with it. Worked out from the answers when null.
  final int? accuracyPercent;

  /// Used when no individual answers are available.
  final int? correctCount;
  final int? totalCount;

  /// For activities without a saved session: when the child started.
  final DateTime? startedAt;

  /// False for activities that deliberately aren't marked (Reading Time):
  /// only the timing is shown.
  final bool scored;

  const ActivityResultReport({
    super.key,
    required this.activityName,
    this.sessionId,
    this.levelNumber,
    this.accuracyPercent,
    this.correctCount,
    this.totalCount,
    this.startedAt,
    this.scored = true,
  });

  @override
  State<ActivityResultReport> createState() => _ActivityResultReportState();
}

class _ActivityResultReportState extends State<ActivityResultReport> {
  static const _ink = Color(0xFF1F2937);
  static const _muted = Color(0xFF6B7280);
  static const _accent = Color(0xFF6366F1);

  static final _uuid = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
      caseSensitive: false);

  ActivityReportData? _data;
  bool _makingPdf = false;

  @override
  void initState() {
    super.initState();
    ActivityRunLog.finish(widget.sessionId);
    _load();
  }

  Future<void> _load() async {
    DateTime? startedAt;
    var completedAt = DateTime.now();
    var attempts = <ReportAttempt>[];

    final run = ActivityRunLog.of(widget.sessionId);
    if (run != null) {
      startedAt = run.startedAt;
      completedAt = run.completedAt ?? completedAt;
      attempts = run.attempts
          .map((a) => ReportAttempt(
                skill: ReportAttempt.skillName(a.skillTag),
                target: a.target,
                answer: a.answer,
                correct: a.correct,
                responseMs: a.responseTimeMs,
                usedHint: a.usedHint,
              ))
          .toList();
    }
    startedAt ??= widget.startedAt;

    // Only real session ids are in the database; practice/quiz runs use
    // local ids.
    final id = widget.sessionId;
    if (attempts.isEmpty && id != null && _uuid.hasMatch(id)) {
      try {
        final session = await supabase
            .from('activity_sessions')
            .select('started_at, completed_at')
            .eq('id', id)
            .maybeSingle();
        final started = DateTime.tryParse('${session?['started_at']}');
        final completed = DateTime.tryParse('${session?['completed_at']}');
        if (started != null) startedAt ??= started.toLocal();
        if (completed != null) completedAt = completed.toLocal();

        final rows = await supabase
            .from('activity_attempts')
            .select('skill_tag, target_text, selected_answer, was_correct, '
                'response_time_ms, used_hint')
            .eq('session_id', id)
            .order('attempted_at');
        attempts = (rows as List)
            .map((r) => ReportAttempt(
                  skill: ReportAttempt.skillName(r['skill_tag'] as String?),
                  target: '${r['target_text'] ?? ''}',
                  answer: '${r['selected_answer'] ?? ''}',
                  correct: r['was_correct'] == true,
                  responseMs: (r['response_time_ms'] as num?)?.toInt() ?? 0,
                  usedHint: r['used_hint'] == true,
                ))
            .toList();
      } catch (e) {
        debugPrint('[ActivityResultReport] could not load from database: $e');
      }
    }

    final name = childService.currentChild?['name']?.toString().trim();
    final data = ActivityReportData(
      activityName: widget.activityName,
      childName: (name == null || name.isEmpty) ? 'Your child' : name,
      levelNumber: widget.levelNumber,
      scored: widget.scored,
      accuracyOverride: widget.accuracyPercent,
      fallbackCorrect: widget.correctCount,
      fallbackTotal: widget.totalCount,
      startedAt: startedAt,
      completedAt: completedAt,
      attempts: attempts,
      sessionId: id != null && _uuid.hasMatch(id) ? id : null,
    );
    if (!mounted) return;
    setState(() => _data = data);

    // A finished real session may complete a teacher's assignment.
    if (id != null && _uuid.hasMatch(id)) {
      AssignmentReportNotifier.activityFinished(data);
    }
  }

  // ── UI ──────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: data == null
            ? const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (data.scored) _scoreCard(data) else _timingCard(data),
                  if (data.scored && data.skills.isNotEmpty) _skillsCard(data),
                  _pdfButton(data),
                ],
              ),
      ),
    );
  }

  Widget _card({required String title, required Widget child}) {
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 14, offset: Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: _ink)),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  /// "Finished Tue 10 Nov 2026 at 3:30 PM · took 4 min 12 sec"
  Widget _whenLine(ActivityReportData d) => Text(
        'Finished ${d.dateText} at ${d.timeText} · '
        'took ${ActivityReportData.formatDuration(d.timeTaken)}',
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 13, color: _muted, height: 1.4),
      );

  Widget _scoreCard(ActivityReportData d) {
    final band = d.band;
    final color = Color(band.color);
    return _card(
      title: '📊 ${d.activityName} Report',
      child: Column(
        children: [
          Text('${d.percent}%',
              style: TextStyle(fontSize: 52, fontWeight: FontWeight.w900, color: color)),
          if (d.total > 0)
            Text('${d.correct} of ${d.total} correct',
                style: const TextStyle(fontSize: 14, color: _muted)),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(color: Color(band.background), borderRadius: BorderRadius.circular(999)),
            child: Text('${band.emoji} ${band.label}',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: color)),
          ),
          const SizedBox(height: 12),
          Text(d.interpretation,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: _muted, height: 1.5)),
          const SizedBox(height: 10),
          _whenLine(d),
        ],
      ),
    );
  }

  /// For unmarked activities the only box is when and how long.
  Widget _timingCard(ActivityReportData d) {
    return _card(
      title: '📊 ${d.activityName}',
      child: SizedBox(width: double.infinity, child: _whenLine(d)),
    );
  }

  Widget _skillsCard(ActivityReportData d) {
    final skills = d.skills.entries.toList()..sort((a, b) => b.value.total.compareTo(a.value.total));
    return _card(
      title: '🧠 Skill breakdown',
      child: Column(
        children: [
          for (final s in skills)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(s.key, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _ink))),
                      const SizedBox(width: 8),
                      Text('${s.value.correct}/${s.value.total}  (${s.value.percent}%)',
                          style: const TextStyle(fontSize: 13, color: _muted)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: s.value.total == 0 ? 0 : s.value.correct / s.value.total,
                      minHeight: 8,
                      backgroundColor: const Color(0xFFE5E7EB),
                      valueColor: AlwaysStoppedAnimation(s.value.percent >= 75
                          ? const Color(0xFF10B981)
                          : s.value.percent >= 50
                              ? const Color(0xFFF59E0B)
                              : const Color(0xFFEF4444)),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _pdfButton(ActivityReportData d) {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: ElevatedButton.icon(
        onPressed: _makingPdf ? null : () => _downloadPdf(d),
        icon: _makingPdf
            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : const Icon(Icons.picture_as_pdf_outlined),
        label: Text(_makingPdf ? 'Generating…' : 'Download Report (PDF)'),
        style: ElevatedButton.styleFrom(
          backgroundColor: _accent,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
    );
  }

  Future<void> _downloadPdf(ActivityReportData d) async {
    setState(() => _makingPdf = true);
    try {
      final saved = await d.download();
      if (saved != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(saved)));
      }
    } catch (e) {
      debugPrint('[ActivityResultReport] PDF failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not create the report. Please try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _makingPdf = false);
    }
  }

  /// The report shown, for tests.
  @visibleForTesting
  ActivityReportData? get data => _data;
}
