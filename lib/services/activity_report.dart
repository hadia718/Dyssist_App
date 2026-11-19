// lib/services/activity_report.dart
//
// Everything in one activity result report, as plain data, plus the PDF built
// from it. The child's results screen (ActivityResultReport), the parent's
// notifications and the teacher's notifications all use this, so the PDF is
// identical wherever it is downloaded.
//
// The data travels inside the "assignment completed" notification (see
// AssignmentReportNotifier), so the parent and teacher can download the full
// report without needing access to the child's raw answers.

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'report_saver.dart';
import 'skill_tags.dart';

class ReportAttempt {
  final String skill;
  final String target;
  final String answer;
  final bool correct;
  final int responseMs;
  final bool usedHint;

  const ReportAttempt({
    required this.skill,
    required this.target,
    required this.answer,
    required this.correct,
    required this.responseMs,
    required this.usedHint,
  });

  /// A readable skill name for a raw tag ('General' when it isn't a skill).
  static String skillName(String? raw) {
    final tag = SkillTags.canonicalize(raw);
    if (tag == null) return 'General';
    final name = SkillTags.displayName(tag);
    return name.isEmpty ? 'General' : name[0].toUpperCase() + name.substring(1);
  }

  Map<String, dynamic> toJson() => {
        's': skill,
        't': target,
        'a': answer,
        'c': correct,
        'ms': responseMs,
        'h': usedHint,
      };

  factory ReportAttempt.fromJson(Map<String, dynamic> j) => ReportAttempt(
        skill: j['s']?.toString() ?? 'General',
        target: j['t']?.toString() ?? '',
        answer: j['a']?.toString() ?? '',
        correct: j['c'] == true,
        responseMs: (j['ms'] as num?)?.toInt() ?? 0,
        usedHint: j['h'] == true,
      );
}
/// One labelled line in a report section.
class ReportRow {
  final String label;
  final String value;
  final String? note;
  const ReportRow(this.label, this.value, [this.note]);
}

/// A titled group of rows (e.g. "How the score was worked out").
class ReportSection {
  final String title;
  final List<ReportRow> rows;
  const ReportSection(this.title, this.rows);
}
class SkillTally {
  int correct = 0;
  int total = 0;
  int get percent => total == 0 ? 0 : (correct * 100 / total).round();
}

class ReportBand {
  final String emoji;
  final String label;
  final int color; // ARGB
  final int background;
  const ReportBand(this.emoji, this.label, this.color, this.background);
}

/// Details of the teacher assignment this activity completed, if any.
class ReportAssignment {
  final String? title;
  final String? teacherName;
  final DateTime? assignedAt;
  final DateTime? dueDate;
  final String? submissionName;

  const ReportAssignment({
    this.title,
    this.teacherName,
    this.assignedAt,
    this.dueDate,
    this.submissionName,
  });

  Map<String, dynamic> toJson() => {
        if (title != null) 'title': title,
        if (teacherName != null) 'teacher_name': teacherName,
        if (assignedAt != null) 'assigned_at': assignedAt!.toUtc().toIso8601String(),
        if (dueDate != null) 'due_date': dueDate!.toIso8601String(),
        if (submissionName != null) 'submission_name': submissionName,
      };

  factory ReportAssignment.fromJson(Map<String, dynamic> j) => ReportAssignment(
        title: j['title']?.toString(),
        teacherName: j['teacher_name']?.toString(),
        assignedAt: DateTime.tryParse('${j['assigned_at']}')?.toLocal(),
        dueDate: DateTime.tryParse('${j['due_date']}'),
        submissionName: j['submission_name']?.toString(),
      );
}

class ActivityReportData {
  final String activityName;
  final String childName;
  final int? levelNumber;

  /// False for activities that aren't marked (Reading Time): timing only.
  final bool scored;

  /// The score the game showed, when it differs from plain correct/total.
  final int? accuracyOverride;
  final int? fallbackCorrect;
  final int? fallbackTotal;
  final DateTime? startedAt;
  final DateTime completedAt;
  final List<ReportAttempt> attempts;
  final ReportAssignment? assignment;

  /// An assessment's risk result (e.g. "Low Risk"), when there is one.
  final String? riskLevel;

  /// The `activity_sessions` id this report is for, when it is a real
  /// session. Lets the activity lists find the full saved report.
  final String? sessionId;

  /// Findings to show under "What this means" ahead of the worked-out
  /// guidance — e.g. what a Writing Quest assessment noticed.
  final List<String> notes;

  /// Replaces the "45%" headline when the score is not a percentage ("45/100").
  final String? scoreText;

  /// One line under the headline saying what the score is.
  final String? scoreCaption;

  /// Replaces the generic one-line interpretation (and the generic advice).
  final String? summaryText;

  /// Extra detail cards (score breakdown, timing, per-item timing).
  final List<ReportSection> sections;

  /// Worked out from the stored data.
  final List<String> strengths;
  final List<String> focusAreas;

  const ActivityReportData({
    required this.activityName,
    required this.childName,
    required this.completedAt,
    this.levelNumber,
    this.scored = true,
    this.accuracyOverride,
    this.fallbackCorrect,
    this.fallbackTotal,
    this.startedAt,
    this.attempts = const [],
    this.assignment,
    this.riskLevel,
    this.sessionId,
    this.notes = const [],
    this.scoreText,
    this.scoreCaption,
    this.summaryText,
    this.sections = const [],
    this.strengths = const [],
    this.focusAreas = const [],
  });

  ActivityReportData withAssignment(ReportAssignment a) => ActivityReportData(
        activityName: activityName,
        childName: childName,
        completedAt: completedAt,
        levelNumber: levelNumber,
        scored: scored,
        accuracyOverride: accuracyOverride,
        fallbackCorrect: fallbackCorrect,
        fallbackTotal: fallbackTotal,
        startedAt: startedAt,
        attempts: attempts,
        assignment: a,
        riskLevel: riskLevel,
        sessionId: sessionId,
        notes: notes,
        scoreText: scoreText,
        scoreCaption: scoreCaption,
        summaryText: summaryText,
        sections: sections,
        strengths: strengths,
        focusAreas: focusAreas,
      );

  // ── JSON (stored in notification metadata) ─────────────────────────

  Map<String, dynamic> toJson() => {
        'v': 1,
        'activity': activityName,
        'child': childName,
        if (levelNumber != null) 'level': levelNumber,
        'scored': scored,
        if (accuracyOverride != null) 'accuracy': accuracyOverride,
        if (fallbackCorrect != null) 'correct': fallbackCorrect,
        if (fallbackTotal != null) 'total': fallbackTotal,
        if (startedAt != null) 'started_at': startedAt!.toUtc().toIso8601String(),
        'completed_at': completedAt.toUtc().toIso8601String(),
        'attempts': attempts.map((a) => a.toJson()).toList(),
        if (assignment != null) 'assignment': assignment!.toJson(),
        if (riskLevel != null) 'risk': riskLevel,
        if (sessionId != null) 'session': sessionId,
        if (notes.isNotEmpty) 'notes': notes,
      };

  static ActivityReportData? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    try {
      final j = Map<String, dynamic>.from(raw);
      return ActivityReportData(
        activityName: j['activity']?.toString() ?? 'Activity',
        childName: j['child']?.toString() ?? 'Your child',
        levelNumber: (j['level'] as num?)?.toInt(),
        scored: j['scored'] != false,
        accuracyOverride: (j['accuracy'] as num?)?.toInt(),
        fallbackCorrect: (j['correct'] as num?)?.toInt(),
        fallbackTotal: (j['total'] as num?)?.toInt(),
        startedAt: DateTime.tryParse('${j['started_at']}')?.toLocal(),
        completedAt:
            DateTime.tryParse('${j['completed_at']}')?.toLocal() ?? DateTime.now(),
        attempts: (j['attempts'] as List? ?? const [])
            .whereType<Map>()
            .map((m) => ReportAttempt.fromJson(Map<String, dynamic>.from(m)))
            .toList(),
        assignment: j['assignment'] is Map
            ? ReportAssignment.fromJson(Map<String, dynamic>.from(j['assignment'] as Map))
            : null,
        riskLevel: j['risk']?.toString(),
        sessionId: j['session']?.toString(),
        notes: [for (final n in (j['notes'] as List? ?? const [])) '$n'],
      );
    } catch (e) {
      debugPrint('[ActivityReport] unreadable report: $e');
      return null;
    }
  }

  // ── Derived numbers ─────────────────────────────────────────────────

  int get correct =>
      attempts.isNotEmpty ? attempts.where((a) => a.correct).length : (fallbackCorrect ?? 0);

  int get total => attempts.isNotEmpty ? attempts.length : (fallbackTotal ?? 0);

  int get percent {
    if (accuracyOverride != null) return accuracyOverride!.clamp(0, 100);
    return total == 0 ? 0 : (correct * 100 / total).round();
  }

  int get hints => attempts.where((a) => a.usedHint).length;

  Duration? get timeTaken {
    final start = startedAt;
    if (start == null) return null;
    final d = completedAt.difference(start);
    return d.isNegative ? null : d;
  }

  int? get averageAnswerMs {
    final timed = attempts.where((a) => a.responseMs > 0).toList();
    if (timed.isEmpty) return null;
    return (timed.fold<int>(0, (s, a) => s + a.responseMs) / timed.length).round();
  }

  Map<String, SkillTally> get skills {
    final map = <String, SkillTally>{};
    for (final a in attempts) {
      final t = map.putIfAbsent(a.skill, SkillTally.new);
      t.total++;
      if (a.correct) t.correct++;
    }
    return map;
  }

  ReportBand get band {
    final p = percent;
    if (p >= 90) return const ReportBand('🌟', 'Mastered', 0xFF047857, 0xFFD1FAE5);
    if (p >= 75) return const ReportBand('💪', 'Strong', 0xFF1D4ED8, 0xFFDBEAFE);
    if (p >= 50) return const ReportBand('🌱', 'Developing', 0xFFB45309, 0xFFFEF3C7);
    return const ReportBand('🧩', 'Needs more practice', 0xFFB91C1C, 0xFFFEE2E2);
  }

  String get interpretation {
    if (summaryText != null) return summaryText!;
    final level = levelNumber == null ? 'this level' : 'Level $levelNumber';
    switch (band.label) {
      case 'Mastered':
        return '$childName answered almost everything correctly on $level and is ready for something harder.';
      case 'Strong':
        return '$childName did well on $level. A little more practice will make it secure.';
      case 'Developing':
        return '$childName is getting there on $level. Playing it again will build confidence.';
      default:
        return '$level was tricky this time. Playing it again, or an easier level, will help.';
    }
  }

  List<String> get guidance {
    final out = <String>[...notes];
    // A report that explains itself (Quick Naming) skips the generic game advice.
    if (summaryText != null) return out;
    // An unmarked activity has no score to draw advice from.
    if (!scored) return out;
    final ranked = skills.entries.where((e) => e.value.total >= 2).toList()
      ..sort((a, b) => a.value.percent.compareTo(b.value.percent));
    if (ranked.length >= 2) {
      final weak = ranked.first;
      final strong = ranked.last;
      if (strong.value.percent > weak.value.percent) {
        out.add('Strongest: ${strong.key} (${strong.value.percent}%).');
        out.add('Needs most practice: ${weak.key} (${weak.value.percent}%).');
      }
    } else if (ranked.length == 1 && ranked.first.value.percent < 75) {
      out.add('Keep practising ${ranked.first.key} — it is still settling in.');
    }
    if (total > 0 && hints * 100 / total >= 30) {
      out.add('Hints were used on $hints of $total questions — try a round with fewer hints next time.');
    }
    final avg = averageAnswerMs;
    if (avg != null && avg > 8000) {
      out.add('Answers took about ${(avg / 1000).round()} seconds each — speed will come with practice; accuracy matters most.');
    }
    final missed =
        attempts.where((a) => !a.correct).map((a) => a.target).where((t) => t.isNotEmpty).toSet();
    if (missed.isNotEmpty) {
      out.add('Worth practising again: ${missed.take(8).join(', ')}${missed.length > 8 ? '…' : ''}.');
    }
    switch (band.label) {
      case 'Mastered':
        out.add('Next step: move on to the next level.');
      case 'Strong':
        out.add('Next step: one more go at this level, then move on.');
      default:
        out.add('Next step: replay this level — short, regular practice works best.');
    }
    return out;
  }

  // ── Formatting ──────────────────────────────────────────────────────

  String get dateText => DateFormat('EEE d MMM yyyy').format(completedAt);
  String get timeText => DateFormat('h:mm a').format(completedAt);

  static String formatDuration(Duration? d) {
    if (d == null) return 'Not recorded';
    if (d.inSeconds < 60) return '${d.inSeconds} sec';
    final h = d.inHours;
    final m = d.inMinutes % 60;
    final s = d.inSeconds % 60;
    if (h > 0) return '$h hr $m min';
    return s == 0 ? '$m min' : '$m min $s sec';
  }

  static String formatSeconds(int ms) =>
      ms < 1000 ? '${(ms / 1000).toStringAsFixed(1)} s' : '${(ms / 1000).round()} s';

  String get fileName {
    final safe = activityName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    final who = childName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    return 'dyssist_${who}_${safe}_${DateFormat('yyyyMMdd_HHmm').format(completedAt)}.pdf';
  }

  // ── PDF ─────────────────────────────────────────────────────────────

  /// The PDF's built-in font has no em dash or ellipsis glyphs.
  static String _pdfSafe(String s) =>
      s.replaceAll('—', '-').replaceAll('–', '-').replaceAll('…', '...').replaceAll('→', '->');

  Future<Uint8List> buildPdf() async {
    final doc = pw.Document();
    pw.Widget heading(String t) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 14, bottom: 6),
          child: pw.Text(t, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
        );
    pw.Widget pair(String k, String v) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 2),
          child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.SizedBox(width: 150, child: pw.Text(k, style: const pw.TextStyle(color: PdfColors.grey700))),
            pw.Expanded(child: pw.Text(_pdfSafe(v), style: pw.TextStyle(fontWeight: pw.FontWeight.bold))),
          ]),
        );
    final a = assignment;
    final dayFmt = DateFormat('EEE d MMM yyyy');

    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      build: (_) => [
        pw.Text(_pdfSafe('Dyssist - $activityName Report'),
            style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 4),
        pw.Text(_pdfSafe(childName), style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey700)),
        if (a != null) ...[
          heading('Assignment'),
          if (a.title != null) pair('Assignment', a.title!),
          if (a.teacherName != null) pair('Assigned by', a.teacherName!),
          if (a.assignedAt != null) pair('Assigned on', dayFmt.format(a.assignedAt!)),
          if (a.dueDate != null) pair('Due', dayFmt.format(a.dueDate!)),
          if (a.dueDate != null)
            pair('Handed in',
                completedAt.isAfter(DateTime(a.dueDate!.year, a.dueDate!.month, a.dueDate!.day, 23, 59, 59))
                    ? 'Late'
                    : 'On time'),
          if (a.submissionName != null) pair('Submitted file', a.submissionName!),
        ],
        heading('Session details'),
        pair('Completed on', dateText),
        pair('Completed at', timeText),
        pair('Time taken', formatDuration(timeTaken)),
        if (levelNumber != null) pair('Level', '$levelNumber'),
        if (total > 0) pair(scored ? 'Questions answered' : 'Items completed', '$total'),
        if (scored && attempts.isNotEmpty) pair('Hints used', '$hints'),
        if (averageAnswerMs != null) pair('Average answer time', formatSeconds(averageAnswerMs!)),
        if (riskLevel != null) pair('Risk level', riskLevel!),
        if (scored) ...[
          heading('Result'),
          pair('Score', '${scoreText ?? '$percent%'}${total > 0 ? '  ($correct of $total correct)' : ''}'),
          pair('Level of mastery', band.label),
          pw.SizedBox(height: 4),
          pw.Text(_pdfSafe(interpretation)),
        ],
        for (final s in sections) ...[
          heading(s.title),
          for (final r in s.rows) ...[
            pair(r.label, r.value),
            if (r.note != null && r.note!.isNotEmpty)
              pw.Padding(
                padding: const pw.EdgeInsets.only(left: 150, bottom: 3),
                child: pw.Text(_pdfSafe(r.note!),
                    style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
              ),
          ],
        ],
        for (final s in sections) ...[
          heading(s.title),
          for (final r in s.rows) ...[
            pair(r.label, r.value),
            if (r.note != null && r.note!.isNotEmpty)
              pw.Padding(
                padding: const pw.EdgeInsets.only(left: 150, bottom: 3),
                child: pw.Text(_pdfSafe(r.note!),
                    style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
              ),
          ],
        ],
        for (final s in sections) ...[
          heading(s.title),
          for (final r in s.rows) ...[
            pair(r.label, r.value),
            if (r.note != null && r.note!.isNotEmpty)
              pw.Padding(
                padding: const pw.EdgeInsets.only(left: 150, bottom: 3),
                child: pw.Text(_pdfSafe(r.note!),
                    style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
              ),
          ],
        ],
        if (scored && skills.isNotEmpty) ...[
          heading('Skill breakdown'),
          pw.TableHelper.fromTextArray(
            headers: ['Skill', 'Correct', 'Total', 'Accuracy'],
            data: [
              for (final s in skills.entries)
                [_pdfSafe(s.key), '${s.value.correct}', '${s.value.total}', '${s.value.percent}%'],
            ],
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            cellAlignment: pw.Alignment.centerLeft,
          ),
        ],
        if (attempts.isNotEmpty) ...[
          heading(scored ? 'Question by question' : 'What was done'),
          pw.TableHelper.fromTextArray(
            headers: scored ? ['#', 'Item', 'Answer', 'Result', 'Time', 'Hint'] : ['#', 'Item', 'Time'],
            data: [
              for (var i = 0; i < attempts.length; i++)
                scored
                    ? [
                        '${i + 1}',
                        _pdfSafe(attempts[i].target),
                        _pdfSafe(attempts[i].answer),
                        attempts[i].correct ? 'Correct' : 'Incorrect',
                        attempts[i].responseMs > 0 ? formatSeconds(attempts[i].responseMs) : '',
                        attempts[i].usedHint ? 'Yes' : '',
                      ]
                    : [
                        '${i + 1}',
                        _pdfSafe(attempts[i].target),
                        attempts[i].responseMs > 0 ? formatSeconds(attempts[i].responseMs) : '',
                      ],
            ],
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            cellStyle: const pw.TextStyle(fontSize: 9),
            cellAlignment: pw.Alignment.centerLeft,
          ),
        ],
        if (strengths.isNotEmpty) ...[
          heading('Strengths'),
          for (final s in strengths) pw.Bullet(text: _pdfSafe(s)),
        ],
        if (focusAreas.isNotEmpty) ...[
          heading('Focus areas'),
          for (final s in focusAreas) pw.Bullet(text: _pdfSafe(s)),
        ],
        if (scored || notes.isNotEmpty) ...[
          heading('What this means'),
          for (final g in guidance) pw.Bullet(text: _pdfSafe(g)),
        ],
        pw.SizedBox(height: 18),
        pw.Text('Generated by Dyssist on ${DateFormat('d MMM yyyy, h:mm a').format(DateTime.now())}',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
      ],
    ));
    return doc.save();
  }

  /// Builds the PDF and saves it as a file (see ReportSaver). Returns a
  /// message to show, or null if the user cancelled.
  Future<String?> download() async => ReportSaver.save(await buildPdf(), fileName);
}
