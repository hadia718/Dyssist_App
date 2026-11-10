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
        return fromRows(
          Map<String, dynamic>.from(session),
          List<Map<String, dynamic>>.from(attempts as List),
          name,
        );
      }
    } catch (e) {
      debugPrint('[SessionReport] direct read failed: $e');
    }

    final api = await TeacherAssignmentService.sessionReport(sessionId);
    if (api == null) return null;
    return fromRows(
      Map<String, dynamic>.from(api['session'] as Map),
      List<Map<String, dynamic>>.from(
          (api['attempts'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map))),
      childName ?? api['child_name']?.toString(),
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
      completedAt:
          DateTime.tryParse('${session['completed_at']}')?.toLocal() ?? DateTime.now(),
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
    if (row['source'] == 'assessment_sessions' && row['id'] != null) {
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

    return ActivityReportData(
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
