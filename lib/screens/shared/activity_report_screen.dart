// lib/screens/shared/activity_report_screen.dart
//
// The full activity report on screen, for parents and teachers: score and
// level, assignment details, session details (date, time, time taken,
// hints, answer speed), skill breakdown, every question with the child's
// answer, and "what this means" — the same content as the PDF, which can be
// downloaded from here too.
//
// Opened from the "View report" buttons next to the PDF icons
// (ReportActions).

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/activity_report.dart';
import '../../widgets/report_download_button.dart';

class ActivityReportScreen extends StatelessWidget {
  final ActivityReportData report;

  const ActivityReportScreen({super.key, required this.report});

  static Future<void> open(BuildContext context, ActivityReportData report) =>
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ActivityReportScreen(report: report),
      ));

  static const _ink = Color(0xFF1F2937);
  static const _muted = Color(0xFF6B7280);
  static const _accent = Color(0xFF6366F1);

  @override
  Widget build(BuildContext context) {
    final r = report;
    return Scaffold(
      backgroundColor: const Color(0xFFF3F4F6),
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _ink,
        elevation: 0,
        title: Text('${r.childName} · ${r.activityName}',
            maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (r.scored) _scoreCard(r),
                  if (r.assignment != null) _assignmentCard(r),
                  for (final s in r.sections.take(1)) _sectionCard(s),
                  _sessionCard(r),
                  for (final s in r.sections.skip(1)) _sectionCard(s),
                  if (r.scored && r.skills.isNotEmpty) _skillsCard(r),
                  if (r.attempts.isNotEmpty) _itemsCard(r),
                  if (r.strengths.isNotEmpty) _bulletCard('✅ Strengths', r.strengths, const Color(0xFF10B981)),
                  if (r.focusAreas.isNotEmpty) _bulletCard('🎯 Focus areas', r.focusAreas, const Color(0xFFF59E0B)),
                  if (r.scored || r.notes.isNotEmpty) _guidanceCard(r),
                  const SizedBox(height: 14),
                  Align(child: ReportDownloadButton(report: r)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static Widget _card({required String title, required Widget child}) {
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

  static Widget _rows(List<(IconData, String, String)> rows) => Column(
        children: [
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(row.$1, size: 18, color: _accent),
                  const SizedBox(width: 10),
                  Expanded(child: Text(row.$2, style: const TextStyle(fontSize: 14, color: _muted))),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(row.$3,
                        textAlign: TextAlign.end,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _ink)),
                  ),
                ],
              ),
            ),
        ],
      );

  Widget _scoreCard(ActivityReportData r) {
    final band = r.band;
    final color = Color(band.color);
    return _card(
      title: '📊 ${r.activityName} Report',
      child: Column(
        children: [
          Center(
            child: Text(r.scoreText ?? '${r.percent}%',
                style: TextStyle(fontSize: 52, fontWeight: FontWeight.w900, color: color)),
          ),
          if (r.scoreCaption != null)
            Text(r.scoreCaption!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: _muted)),
          if (r.total > 0)
            Text('${r.correct} of ${r.total} correct',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _ink)),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(color: Color(band.background), borderRadius: BorderRadius.circular(999)),
            child: Text('${band.emoji} ${band.label}',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: color)),
          ),
          if (r.riskLevel != null) ...[
            const SizedBox(height: 8),
            Text('Risk level: ${r.riskLevel}',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _ink)),
          ],
          const SizedBox(height: 12),
          Text(r.interpretation,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: _muted, height: 1.5)),
        ],
      ),
    );
  }

  Widget _assignmentCard(ActivityReportData r) {
    final a = r.assignment!;
    final day = DateFormat('EEE d MMM yyyy');
    final late = a.dueDate != null &&
        r.completedAt.isAfter(DateTime(a.dueDate!.year, a.dueDate!.month, a.dueDate!.day, 23, 59, 59));
    return _card(
      title: '📋 Assignment',
      child: _rows([
        if (a.title != null) (Icons.assignment_outlined, 'Assignment', a.title!),
        if (a.teacherName != null) (Icons.person_outline, 'Assigned by', a.teacherName!),
        if (a.assignedAt != null) (Icons.event_note, 'Assigned on', day.format(a.assignedAt!)),
        if (a.dueDate != null) (Icons.event_busy_outlined, 'Due', day.format(a.dueDate!)),
        if (a.dueDate != null) (Icons.flag_outlined, 'Handed in', late ? 'Late' : 'On time'),
        if (a.submissionName != null) (Icons.attach_file, 'Submitted file', a.submissionName!),
      ]),
    );
  }

  Widget _sessionCard(ActivityReportData r) {
    return _card(
      title: '🕒 Session details',
      child: _rows([
        (Icons.event, 'Completed on', r.dateText),
        (Icons.schedule, 'Completed at', r.timeText),
        (Icons.timer_outlined, 'Time taken', ActivityReportData.formatDuration(r.timeTaken)),
        if (r.levelNumber != null) (Icons.flag_outlined, 'Level', '${r.levelNumber}'),
        if (r.total > 0) (Icons.quiz_outlined, r.scored ? 'Questions answered' : 'Items completed', '${r.total}'),
        if (r.scored && r.attempts.isNotEmpty) (Icons.lightbulb_outline, 'Hints used', '${r.hints}'),
        if (r.averageAnswerMs != null)
          (Icons.speed, 'Average answer time', ActivityReportData.formatSeconds(r.averageAnswerMs!)),
        if (!r.scored && r.riskLevel != null) (Icons.health_and_safety_outlined, 'Risk level', r.riskLevel!),
      ]),
    );
  }

  Widget _skillsCard(ActivityReportData r) {
    final skills = r.skills.entries.toList()..sort((a, b) => b.value.total.compareTo(a.value.total));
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

  Widget _itemsCard(ActivityReportData r) {
    return _card(
      title: r.scored ? '📝 Question by question' : '📝 What was done',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < r.attempts.length; i++) _itemRow(r, i + 1, r.attempts[i]),
        ],
      ),
    );
  }

  Widget _itemRow(ActivityReportData r, int n, ReportAttempt a) {
    final showAnswer = a.answer.isNotEmpty && a.answer != a.target;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (r.scored)
            Icon(a.correct ? Icons.check_circle : Icons.cancel,
                size: 20, color: a.correct ? const Color(0xFF10B981) : const Color(0xFFEF4444))
          else
            const Icon(Icons.check, size: 20, color: _accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$n. ${a.target.isEmpty ? '—' : a.target}',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _ink)),
                if (r.scored && showAnswer)
                  Text('Answered: ${a.answer}', style: const TextStyle(fontSize: 13, color: _muted)),
                Text(
                  [
                    if (a.skill != 'General') a.skill,
                    if (a.responseMs > 0) ActivityReportData.formatSeconds(a.responseMs),
                    if (a.usedHint) 'hint used',
                  ].join(' · '),
                  style: const TextStyle(fontSize: 12, color: _muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
  Widget _sectionCard(ReportSection s) {
    return _card(
      title: s.title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final row in s.rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: Text(row.label, style: const TextStyle(fontSize: 14, color: _ink))),
                      const SizedBox(width: 12),
                      Text(row.value,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _ink)),
                    ],
                  ),
                  if (row.note != null && row.note!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(row.note!,
                          style: const TextStyle(fontSize: 12, color: _muted, height: 1.4)),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _bulletCard(String title, List<String> items, Color dot) {
    return _card(
      title: title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final t in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('•  ', style: TextStyle(fontSize: 14, color: dot, fontWeight: FontWeight.w700)),
                  Expanded(child: Text(t, style: const TextStyle(fontSize: 14, color: _ink, height: 1.4))),
                ],
              ),
            ),
        ],
      ),
    );
  }
  Widget _guidanceCard(ActivityReportData r) {
    return _card(
      title: '💡 What this means',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final g in r.guidance)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('•  ', style: TextStyle(fontSize: 14, color: _accent, fontWeight: FontWeight.w700)),
                  Expanded(child: Text(g, style: const TextStyle(fontSize: 14, color: _ink, height: 1.4))),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
