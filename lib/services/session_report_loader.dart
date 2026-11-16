import 'dart:convert';
// lib/services/session_report_loader.dart
//
// Builds the full activity report for one finished game session, for the
// download buttons in the parent's Activity History and the teacher's Recent
// Activity.
//
// The parent's account can read its child's sessions directly. A teacher may
// not be allowed to (row-level security), so when the direct read comes back
// empty the Dyssist API is asked instead; it checks the teacher is linked to
// the child.

import 'package:flutter/foundation.dart';

import 'activity_report.dart';
import 'recommendation_api_service.dart' show activityDisplayName;
import 'supabase_client.dart';
import 'teacher_assignment_service.dart';

class SessionReportLoader {
  SessionReportLoader._();

  static Future<ActivityReportData?> load(String sessionId, {String? childName}) async {
    try {
      final session = await supabase
          .from('activity_sessions')
          .select('id, child_id, level_number, started_at, completed_at, '
              'accuracy_percent, correct_count, total_rounds, activities(code, name)')
          .eq('id', sessionId)
          .maybeSingle();
      if (session != null) {
        final attempts = await supabase
            .from('activity_attempts')
            .select('skill_tag, target_text, selected_answer, was_correct, '
                'response_time_ms, used_hint')
            .eq('session_id', sessionId)
            .order('attempted_at');
        var name = childName;
        if (name == null || name.isEmpty) {
          final child = await supabase
              .from('children')
              .select('name')
              .eq('id', session['child_id'])
              .maybeSingle();
          name = child?['name']?.toString();
        }
        final row = Map<String, dynamic>.from(session);
        var answers = List<Map<String, dynamic>>.from(attempts as List);
        // The parent's account may not be allowed to read the answers
        // (row-level security), which left its report without the
        // question-by-question list the teacher sees. The server reads them
        // for the child's own parent the same way it does for the teacher.
        if (answers.isEmpty) {
          final api = await TeacherAssignmentService.childSessionReport(sessionId);
          final fromApi = api?['attempts'];
          if (fromApi is List && fromApi.isNotEmpty) {
            answers = fromApi.map((e) => Map<String, dynamic>.from(e as Map)).toList();
          }
        }
        return _withSaved(fromRows(row, answers, name), row);
      }
    } catch (e) {
      debugPrint('[SessionReport] direct read failed: $e');
    }

    final api = await TeacherAssignmentService.sessionReport(sessionId) ??
        await TeacherAssignmentService.childSessionReport(sessionId);
    if (api == null) return null;
    final row = Map<String, dynamic>.from(api['session'] as Map);
    row['id'] ??= sessionId;
    return _withSaved(
      fromRows(
        row,
        List<Map<String, dynamic>>.from(
            (api['attempts'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map))),
        childName ?? api['child_name']?.toString(),
      ),
      row,
    );
  }

  // ── The full saved report ──────────────────────────────────────────
  //
  // When a session completed a teacher's assignment, the complete report —
  // every answer exactly as the game recorded it, plus the assignment
  // details — was saved in the 'assignment_complete' notification sent to
  // both the parent and the teacher. The teacher's notifications show that
  // report; the activity lists use it too, so both see the same thing.

  static const _matchWindow = Duration(minutes: 15);

  static Future<ActivityReportData> _withSaved(
      ActivityReportData fromDb, Map<String, dynamic> session) async {
    try {
      final saved = await _savedReport(fromDb, session);
      return saved == null ? fromDb : merge(fromDb, saved);
    } catch (e) {
      debugPrint('[SessionReport] saved report unavailable: $e');
      return fromDb;
    }
  }

  static Future<ActivityReportData?> _savedReport(
      ActivityReportData fromDb, Map<String, dynamic> session) async {
    final me = supabase.auth.currentUser?.id;
    final sessionId = session['id']?.toString();
    if (me == null) return null;

    // Reports that name their session.
    if (sessionId != null && sessionId.isNotEmpty) {
      final rows = await supabase
          .from('notifications')
          .select('metadata')
          .eq('type', 'assignment_complete')
          .eq('recipient_id', me)
          .eq('metadata->>session_id', sessionId)
          .limit(1);
      for (final r in rows as List) {
        final report = _reportOf(r);
        if (report != null) return report;
      }
    }

    // Older reports: same child and game, finished at about the same time.
    final childId = session['child_id']?.toString();
    final activity = session['activities'];
    final code = activity is Map ? activity['code']?.toString() : null;
    if (childId == null || code == null || code.isEmpty) return null;
    final rows = await supabase
        .from('notifications')
        .select('metadata')
        .eq('type', 'assignment_complete')
        .eq('recipient_id', me)
        .eq('metadata->>child_id', childId)
        .eq('metadata->>activity_code', code);
    ActivityReportData? best;
    Duration? bestGap;
    for (final r in rows as List) {
      final report = _reportOf(r);
      if (report == null) continue;
      if (report.sessionId != null && report.sessionId != sessionId) continue;
      final gap = report.completedAt.difference(fromDb.completedAt).abs();
      if (gap > _matchWindow) continue;
      if (bestGap == null || gap < bestGap) {
        best = report;
        bestGap = gap;
      }
    }
    return best;
  }

  static ActivityReportData? _reportOf(Object? row) {
    if (row is! Map || row['metadata'] is! Map) return null;
    return ActivityReportData.tryFromJson((row['metadata'] as Map)['report']);
  }

  /// The database report filled in from the saved one: the saved answers
  /// when they are the fuller record, and the assignment details.
  @visibleForTesting
  static ActivityReportData merge(ActivityReportData fromDb, ActivityReportData saved) {
    final useSaved = saved.attempts.length >= fromDb.attempts.length;
    final named = fromDb.childName != 'Your child' ? fromDb.childName : saved.childName;
    return ActivityReportData(
      activityName: saved.activityName.isNotEmpty ? saved.activityName : fromDb.activityName,
      childName: named,
      levelNumber: fromDb.levelNumber ?? saved.levelNumber,
      scored: saved.scored,
      accuracyOverride: useSaved
          ? (saved.accuracyOverride ?? fromDb.accuracyOverride)
          : (fromDb.accuracyOverride ?? saved.accuracyOverride),
      fallbackCorrect: saved.fallbackCorrect ?? fromDb.fallbackCorrect,
      fallbackTotal: saved.fallbackTotal ?? fromDb.fallbackTotal,
      startedAt: saved.startedAt ?? fromDb.startedAt,
      completedAt: saved.completedAt,
      attempts: useSaved ? saved.attempts : fromDb.attempts,
      assignment: saved.assignment ?? fromDb.assignment,
      riskLevel: saved.riskLevel ?? fromDb.riskLevel,
      sessionId: fromDb.sessionId ?? saved.sessionId,
      notes: saved.notes.isNotEmpty ? saved.notes : fromDb.notes,
    );
  }

  /// [session] is an `activity_sessions` row with `activities(code, name)`;
  /// [attempts] are its `activity_attempts` rows in order.
  static ActivityReportData fromRows(
    Map<String, dynamic> session,
    List<Map<String, dynamic>> attempts,
    String? childName,
  ) {
    final activity = session['activities'] is Map
        ? Map<String, dynamic>.from(session['activities'] as Map)
        : const <String, dynamic>{};
    final code = activity['code']?.toString() ?? '';
    return ActivityReportData(
      activityName: code.isNotEmpty
          ? activityDisplayName(code)
          : (activity['name']?.toString() ?? 'Activity'),
      childName: (childName == null || childName.trim().isEmpty) ? 'Your child' : childName.trim(),
      levelNumber: (session['level_number'] as num?)?.toInt(),
      // Reading Time is deliberately not marked.
      scored: code != 'reading_time',
      accuracyOverride: (session['accuracy_percent'] as num?)?.round(),
      fallbackCorrect: (session['correct_count'] as num?)?.toInt(),
      fallbackTotal: (session['total_rounds'] as num?)?.toInt(),
      startedAt: DateTime.tryParse('${session['started_at']}')?.toLocal(),
      completedAt: DateTime.tryParse('${session['completed_at']}')?.toLocal() ??
          DateTime.tryParse('${session['started_at']}')?.toLocal() ??
          DateTime.now(),
      notes: session['completed_at'] == null
          ? const ['This game was not finished — the result covers the answers given before leaving.']
          : const [],
      sessionId: session['id']?.toString(),
      attempts: [
        for (final r in attempts)
          ReportAttempt(
            skill: ReportAttempt.skillName(r['skill_tag'] as String?),
            target: '${r['target_text'] ?? ''}',
            answer: '${r['selected_answer'] ?? ''}',
            correct: r['was_correct'] == true,
            responseMs: (r['response_time_ms'] as num?)?.toInt() ?? 0,
            usedHint: r['used_hint'] == true,
          ),
      ],
    );
  }

  // ── Assessments (Sound Games, Writing Quest, Reading Fun, Quick Naming) ──

  static const _soundCategories = {
    'rhyme_detection': 'Rhyme detection',
    'initial_sound': 'Initial sound',
    'blending': 'Blending',
    'segmentation': 'Segmentation',
    'deletion': 'Deletion',
  };

  /// The report for one assessment row from the activity history
  /// (DashboardDataService.getChildActivityHistory). Sound Games has every
  /// answer stored, so its report is question by question; the others give
  /// their result, risk level and timing.
  static Future<ActivityReportData?> loadAssessment(
    Map<String, dynamic> row, {
    String? childName,
  }) async {
    final name = (childName == null || childName.trim().isEmpty) ? 'Your child' : childName.trim();
    final completed = DateTime.tryParse('${row['completed_at'] ?? row['created_at']}')?.toLocal() ??
        DateTime.now();
    final durationMs = (row['session_duration_ms'] as num?)?.toInt() ?? 0;
    final score = (row['total_score'] as num?)?.round();

    var attempts = <ReportAttempt>[];
    // Answers the server already sent (a teacher can't read them directly).
    final sent = row['answers'];
    if (sent is List && sent.isNotEmpty) {
      attempts = [
        for (final r in sent.whereType<Map>())
          ReportAttempt(
            skill: _soundCategories[r['task_category']] ?? '${r['task_category'] ?? 'General'}',
            target: () {
              if (r['instruction_text'] == null) return 'Question ${r['question_id'] ?? ''}'.trim();
              final answer = r['correct_answer']?.toString();
              return '${r['instruction_text']}'
                  '${answer == null || answer.isEmpty ? '' : ' (answer: $answer)'}';
            }(),
            answer: '${r['child_answer'] ?? ''}',
            correct: r['is_correct'] == true,
            responseMs: (r['response_time_ms'] as num?)?.toInt() ?? 0,
            usedHint: false,
          ),
      ];
    }
    if (attempts.isEmpty && row['source'] == 'assessment_sessions' && row['id'] != null) {
      try {
        final results = List<Map<String, dynamic>>.from(await supabase
            .from('assessment_results')
            .select('question_id, task_category, is_correct, response_time_ms, child_answer')
            .eq('session_id', row['id']) as List);
        final ids = results.map((r) => r['question_id']).whereType<Object>().toSet().toList();
        final questions = <String, Map<String, dynamic>>{};
        if (ids.isNotEmpty) {
          final qs = await supabase
              .from('assessment_questions')
              .select('id, instruction_text, correct_answer')
              .inFilter('id', ids);
          for (final q in qs as List) {
            questions['${q['id']}'] = Map<String, dynamic>.from(q as Map);
          }
        }
        attempts = [
          for (final r in results)
            ReportAttempt(
              skill: _soundCategories[r['task_category']] ?? '${r['task_category'] ?? 'General'}',
              target: () {
                final q = questions['${r['question_id']}'];
                if (q == null) return 'Question ${r['question_id'] ?? ''}'.trim();
                final answer = q['correct_answer']?.toString();
                return '${q['instruction_text'] ?? ''}'
                    '${answer == null || answer.isEmpty ? '' : ' (answer: $answer)'}';
              }(),
              answer: '${r['child_answer'] ?? ''}',
              correct: r['is_correct'] == true,
              responseMs: (r['response_time_ms'] as num?)?.toInt() ?? 0,
              usedHint: false,
            ),
        ];
      } catch (e) {
        debugPrint('[SessionReport] Sound Games answers unavailable: $e');
      }
    }

    // Quick Naming keeps every named item in raw_result.item_results.
    if (attempts.isEmpty && row['raw_result'] != null) {
      try {
        var raw = row['raw_result'];
        if (raw is String) raw = jsonDecode(raw);
        final items = raw is Map ? raw['item_results'] : null;
        if (items is List) {
          attempts = [
            for (final it in items.whereType<Map>())
              ReportAttempt(
                skill: 'Rapid naming',
                target: 'Item ${it['position'] ?? ''}: ${it['expected'] ?? ''}'.trim(),
                answer: '${it['spoken'] ?? it['raw_word'] ?? ''}'.trim().isEmpty
                    ? '(not said)'
                    : '${it['spoken'] ?? it['raw_word']}',
                correct: it['correct'] == true,
                responseMs: (it['articulation_ms'] as num?)?.toInt() ?? 0,
                usedHint: false,
              ),
          ];
        }
      } catch (e) {
        debugPrint('[SessionReport] Quick Naming items unavailable: $e');
      }
    }

    // Writing Quest: what the handwriting check found.
    final notes = <String>[];
    if (row['source'] == 'writing_assessments') {
      final summary = row['summary']?.toString().trim() ?? '';
      if (summary.isNotEmpty) notes.add(summary);
      final p = (row['dyslexia_probability'] as num?)?.toDouble();
      if (p != null) {
        notes.add('Likelihood of dyslexia-type writing signs: ${((p <= 1 ? p * 100 : p)).round()}%.');
      }
      final flags = row['feature_flags'];
      if (flags is Map) {
        final flagged = [
          for (final e in flags.entries)
            if (e.value == true) '${e.key}'.replaceAll('_', ' '),
        ];
        notes.add(flagged.isEmpty
            ? 'No writing features were flagged.'
            : 'Flagged (${flagged.length} of ${flags.length}): ${flagged.join(', ')}.');
      }
    }

    return ActivityReportData(
      notes: notes,
      activityName: '${row['task_category'] ?? 'Assessment'}',
      childName: name,
      // Writing Quest reports a risk result rather than a score.
      scored: score != null || attempts.isNotEmpty,
      accuracyOverride: score,
      startedAt: durationMs > 0 ? completed.subtract(Duration(milliseconds: durationMs)) : null,
      completedAt: completed,
      attempts: attempts,
      riskLevel: row['risk_level']?.toString(),
    );
  }
}
