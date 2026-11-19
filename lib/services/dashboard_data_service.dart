import 'package:flutter/foundation.dart';
import 'supabase_client.dart';
import 'auth_service.dart';

/// Shared parent/teacher dashboard reads.
///
/// Important: this service never invents scores. If a result does not expose a
/// numeric score (for example the handwriting risk classifier), callers receive
/// the real risk/probability fields instead.
class DashboardDataService {
  Future<Map<String, dynamic>> getChildAssessmentSummary(String childId) async {
    final results = await Future.wait<dynamic>([
      _getLatestSoundGameResult(childId),
      _getLatestWritingResult(childId),
      _getLatestPhonicsResult(childId),
      _getLatestRANResult(childId),
    ]);

    return {
      'sound_game': results[0],
      'writing': results[1],
      'phonics': results[2],
      'ran': results[3],
    };
  }

  Future<Map<String, dynamic>?> _getLatestSoundGameResult(String childId) async {
    try {
      return await supabase
          .from('assessment_sessions')
          .select()
          .eq('child_id', childId)
          .not('completed_at', 'is', null)
          .order('completed_at', ascending: false)
          .limit(1)
          .maybeSingle();
    } catch (e) {
      debugPrint('[DashboardDataService] sound assessment: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> _getLatestWritingResult(String childId) async {
    try {
      return await supabase
          .from('writing_assessments')
          .select()
          .eq('child_id', childId)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();
    } catch (e) {
      debugPrint('[DashboardDataService] writing assessment: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> _getLatestPhonicsResult(String childId) async {
    try {
      var data = await supabase
          .from('phonics_assessment_results')
          .select()
          .eq('child_id', childId)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (data == null) {
        final user = authService.currentUser;
        if (user != null) {
          data = await supabase
              .from('phonics_assessment_results')
              .select()
              .eq('user_id', user.id)
              .order('created_at', ascending: false)
              .limit(1)
              .maybeSingle();
        }
      }
      return data;
    } catch (e) {
      debugPrint('[DashboardDataService] phonics assessment: $e');
      return null;
    }
  }

  /// The codebase has used both `ran_results` and the legacy
  /// `ran_assessment_results`. Prefer the table written by RanStorageService
  /// and fall back to the legacy name for existing installations.
  Future<Map<String, dynamic>?> _getLatestRANResult(String childId) async {
    for (final table in const ['ran_results', 'ran_assessment_results']) {
      try {
        final data = await supabase
            .from(table)
            .select()
            .eq('child_id', childId)
            .order('created_at', ascending: false)
            .limit(1)
            .maybeSingle();
        if (data != null) return data;
      } catch (_) {
        // Try the other schema name.
      }
    }
    return null;
  }

  /// Real chronological history. Normal game sessions are included first,
  /// followed by assessment records. No fabricated improvement percentage is
  /// inserted here.
  Future<List<Map<String, dynamic>>> getChildActivityHistory(
    String childId, {
    int limit = 100,
    bool games = true,
    bool assessments = true,
  }) async {
    final all = <Map<String, dynamic>>[];

    Future<void> loadGames() async {
      // Normal learning/game sessions.
      try {
        final rows = await supabase
            .from('activity_sessions')
            .select('id, activity_id, level_number, started_at, completed_at, duration_ms, total_rounds, correct_count, score, accuracy_percent, passed, points_earned, activities(code, name)')
            .eq('child_id', childId)
            .order('started_at', ascending: false)
            .limit(limit);
        for (final raw in rows) {
          final row = Map<String, dynamic>.from(raw);
          final activity = row['activities'];
          final activityMap = activity is Map ? Map<String, dynamic>.from(activity) : <String, dynamic>{};
          final completed = row['completed_at'] != null;
          all.add({
            'kind': 'activity',
            'id': row['id'],
            'activity_id': row['activity_id'],
            'activity_code': activityMap['code'],
            'task_category': activityMap['name'] ?? activityMap['code'] ?? 'Learning Activity',
            'level_number': row['level_number'],
            'total_score': row['accuracy_percent'] ??
                // Older sessions saved only the counts — work the % out.
                (((row['total_rounds'] as num?) ?? 0) > 0 && row['correct_count'] != null
                    ? ((row['correct_count'] as num) * 100 / (row['total_rounds'] as num)).round()
                    : null),
            'accuracy_percent': row['accuracy_percent'],
            'correct_count': row['correct_count'],
            'total_rounds': row['total_rounds'],
            'points_earned': row['points_earned'] ?? 0,
            'session_duration_ms': row['duration_ms'],
            'created_at': row['started_at'],
            'completed_at': row['completed_at'],
            'passed': row['passed'],
            'status': completed ? 'complete' : 'in-progress',
          });
        }
      } catch (e) {
        debugPrint('[DashboardDataService] game history: $e');
      }

      // Games with no saved percentage (left before the end): work it out from
      // the answers given so far, so every game shows a result.
      try {
        for (final r in all) {
          if (r['activity_code'] == 'reading_time') {
            // Reading Time is not marked.
            if (r['completed_at'] == null) r['total_score'] = null;
            if (r['total_score'] == null) {
              r['result_label'] = r['completed_at'] != null ? 'Completed' : null;
            }
          }
        }
        final missing = [
          for (final r in all)
            // An unfinished game's saved 0% is only a placeholder.
            if ((r['total_score'] == null || r['completed_at'] == null) &&
                r['activity_code'] != 'reading_time' &&
                r['id'] != null)
              r['id'],
        ];
        if (missing.isNotEmpty) {
          final attempts = await supabase
              .from('activity_attempts')
              .select('session_id, was_correct')
              .inFilter('session_id', missing);
          final right = <String, int>{};
          final total = <String, int>{};
          for (final a in attempts as List) {
            final id = '${a['session_id']}';
            total[id] = (total[id] ?? 0) + 1;
            if (a['was_correct'] == true) right[id] = (right[id] ?? 0) + 1;
          }
          for (final r in all) {
            final t = total['${r['id']}'] ?? 0;
            if ((r['total_score'] == null || r['completed_at'] == null) && t > 0) {
              r['total_score'] = ((right['${r['id']}'] ?? 0) * 100 / t).round();
            }
          }
        }
      } catch (e) {
        debugPrint('[DashboardDataService] partial scores: $e');
      }
    }

    Future<void> loadSoundGames() async {
      // Phonological assessment sessions.
      try {
        final rows = await supabase
            .from('assessment_sessions')
            .select()
            .eq('child_id', childId)
            .not('completed_at', 'is', null);
        for (final raw in rows) {
          final s = Map<String, dynamic>.from(raw);
          all.add({
            'kind': 'assessment',
            // id + source let the history download this assessment's report.
            'id': s['id'],
            'source': 'assessment_sessions',
            'task_category': 'Sound Games Assessment',
            'total_score': s['total_score'],
            'session_duration_ms': s['session_duration_ms'],
            'created_at': s['created_at'],
            'completed_at': s['completed_at'],
            'risk_level': s['risk_level'],
            // The whole row: score_breakdown by category.
            'sound': s,
            'status': 'complete',
          });
        }
      } catch (_) {}
    }

    Future<void> loadWriting() async {
      // Writing assessment: keep its real classifier output. Do not invent 90/50.
      try {
        final rows = await supabase
            .from('writing_assessments')
            .select()
            .eq('child_id', childId);
        for (final raw in rows) {
          final w = Map<String, dynamic>.from(raw);
          all.add({
            'kind': 'assessment',
            'id': w['id'],
            'source': 'writing_assessments',
            'task_category': 'Writing Quest',
            'total_score': null,
            'risk_level': w['risk_level'],
            'dyslexia_probability': w['dyslexia_probability'],
            'summary': w['summary'],
            'feature_flags': w['feature_flags'],
            // The whole row: probability, flags, photo quality.
            'writing': w,
            'session_duration_ms': ((w['time_spent_seconds'] as num?)?.toDouble() ?? 0) * 1000,
            'created_at': w['created_at'],
            'completed_at': w['created_at'],
            'status': 'complete',
          });
        }
      } catch (_) {}
    }

    Future<void> loadPhonics() async {
      // Phonics assessment.
      try {
        final user = authService.currentUser;
        var query = supabase.from('phonics_assessment_results').select();
        if (user != null) {
          query = query.or('child_id.eq.$childId,user_id.eq.${user.id}');
        } else {
          query = query.eq('child_id', childId);
        }
        final rows = await query;
        for (final raw in rows) {
          final p = Map<String, dynamic>.from(raw);
          all.add({
            'kind': 'assessment',
            'id': p['id'],
            'source': 'phonics_assessment_results',
            'task_category': 'Reading Fun',
            'total_score': p['accuracy_percent'],
            'session_duration_ms': p['session_duration_ms'],
            'created_at': p['created_at'],
            'completed_at': p['completed_at'] ?? p['created_at'],
            // The whole row: question_breakdown, mode, counts.
            'phonics': p,
            'status': 'complete',
          });
        }
      } catch (_) {}
    }

    Future<void> loadRan() async {
      // RAN, supporting both names.
      for (final table in const ['ran_results', 'ran_assessment_results']) {
        try {
          final rows = await supabase.from(table).select().eq('child_id', childId);
          for (final raw in rows) {
            final r = Map<String, dynamic>.from(raw);
            all.add({
              'kind': 'assessment',
              'id': r['id'],
              'source': table,
              'task_category': 'Quick Naming',
              'total_score': r['ran_score'],
              'session_duration_ms': ((r['naming_time_s'] as num?)?.toDouble() ?? 0) * 1000,
              'created_at': r['created_at'],
              'completed_at': r['created_at'],
              'risk_level': r['risk_level'],
              'raw_result': r['raw_result'],
              // The whole row: score breakdown, age norm, timing.
              'ran': r,
              'status': 'complete',
            });
          }
          if (rows.isNotEmpty) break;
        } catch (_) {}
      }
    }

    // All at once, not one after another.
    await Future.wait([
      if (games) loadGames(),
      if (assessments) ...[loadSoundGames(), loadWriting(), loadPhonics(), loadRan()],
    ]);

    all.sort((a, b) {
      final da = DateTime.tryParse((a['completed_at'] ?? a['created_at'] ?? '').toString()) ?? DateTime.fromMillisecondsSinceEpoch(0);
      final db = DateTime.tryParse((b['completed_at'] ?? b['created_at'] ?? '').toString()) ?? DateTime.fromMillisecondsSinceEpoch(0);
      return db.compareTo(da);
    });

    return all.take(limit).toList();
  }

  /// Backwards-compatible alias used by older dashboard code.
  Future<List<Map<String, dynamic>>> getChildAssignments(String childId) =>
      getChildActivityHistory(childId);

  Future<DateTime?> getLastActiveAt(String childId) async {
    try {
      final row = await supabase
          .from('activity_sessions')
          .select('completed_at')
          .eq('child_id', childId)
          .not('completed_at', 'is', null)
          .order('completed_at', ascending: false)
          .limit(1)
          .maybeSingle();
      final raw = row?['completed_at']?.toString();
      return raw == null ? null : DateTime.tryParse(raw)?.toLocal();
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, int>> getSessionCounts(String childId) async {
    try {
      final rows = await supabase
          .from('activity_sessions')
          .select('completed_at')
          .eq('child_id', childId);
      var complete = 0;
      var incomplete = 0;
      for (final row in rows) {
        if (row['completed_at'] == null) {
          incomplete++;
        } else {
          complete++;
        }
      }
      return {'total': rows.length, 'complete': complete, 'incomplete': incomplete};
    } catch (_) {
      return const {'total': 0, 'complete': 0, 'incomplete': 0};
    }
  }

  Future<List<Map<String, dynamic>>> getTeacherStudents() async {
    try {
      final data = await supabase
          .from('children')
          .select('*, profiles!parent_id(full_name)');
      return List<Map<String, dynamic>>.from(data);
    } catch (_) {
      return [];
    }
  }
}

final dashboardDataService = DashboardDataService();
