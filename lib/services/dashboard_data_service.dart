import 'package:supabase_flutter/supabase_flutter.dart';
import 'supabase_client.dart';
import 'auth_service.dart';

class DashboardDataService {
  /// Fetches the latest assessment results for a child across all assessment types.
  Future<Map<String, dynamic>> getChildAssessmentSummary(String childId) async {
    final results = await Future.wait([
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

  /// 1. Sound Games (Phonological Awareness)
  Future<Map<String, dynamic>?> _getLatestSoundGameResult(String childId) async {
    try {
      final data = await supabase
          .from('assessment_sessions')
          .select()
          .eq('child_id', childId)
          .not('completed_at', 'is', null)
          .order('completed_at', ascending: false)
          .limit(1)
          .maybeSingle();
      return data;
    } catch (e) {
      return null;
    }
  }

  /// 2. Writing Assessment (Handwriting Analysis)
  Future<Map<String, dynamic>?> _getLatestWritingResult(String childId) async {
    try {
      final data = await supabase
          .from('writing_assessments')
          .select()
          .eq('child_id', childId)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();
      return data;
    } catch (e) {
      return null;
    }
  }

  /// 3. Phonics (Reading Fun)
  /// Resolved conflict: Updated to use child_id if available, fallback to user_id
  Future<Map<String, dynamic>?> _getLatestPhonicsResult(String childId) async {
    try {
      // Try fetching by child_id first (preferred)
      var data = await supabase
          .from('phonics_assessment_results')
          .select()
          .eq('child_id', childId)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      // Fallback to parent's user_id if child_id wasn't used in older records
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
      return null;
    }
  }

  /// 4. RAN (Quick Naming)
  /// Resolved conflict: Table name updated to match your latest schema
  Future<Map<String, dynamic>?> _getLatestRANResult(String childId) async {
    try {
      final data = await supabase
          .from('ran_assessment_results') // Updated from ran_results
          .select()
          .eq('child_id', childId)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();
      return data;
    } catch (e) {
      return null;
    }
  }

  /// Merges all history into one chronological list for "Activity History" tab
  Future<List<Map<String, dynamic>>> getChildAssignments(String childId) async {
    try {
      final List<Map<String, dynamic>> allAssignments = [];

      // 1. Sound Games
      final soundGames = await supabase
          .from('assessment_sessions')
          .select()
          .eq('child_id', childId)
          .not('completed_at', 'is', null);
      for (var s in soundGames) {
        allAssignments.add({
          'task_category': 'Sound Games',
          'total_score': s['total_score'],
          'session_duration_ms': s['session_duration_ms'],
          'created_at': s['created_at'],
          'completed_at': s['completed_at'],
        });
      }

      // 2. Writing
      final writing = await supabase
          .from('writing_assessments')
          .select()
          .eq('child_id', childId);
      for (var w in writing) {
        allAssignments.add({
          'task_category': 'Writing Quest',
          'total_score': w['risk_level'] == 'Low Risk' ? 90 : 50,
          'session_duration_ms': ((w['time_spent_seconds'] as num?)?.toDouble() ?? 0) * 1000,
          'created_at': w['created_at'],
          'completed_at': w['created_at'],
        });
      }

      // 3. Phonics
      final user = authService.currentUser;
      if (user != null) {
        final phonics = await supabase
            .from('phonics_assessment_results')
            .select()
            .or('user_id.eq.${user.id},child_id.eq.$childId');
        for (var p in phonics) {
          allAssignments.add({
            'task_category': 'Reading Fun',
            'total_score': p['accuracy_percent'],
            'session_duration_ms': p['session_duration_ms'],
            'created_at': p['created_at'],
            'completed_at': p['completed_at'] ?? p['created_at'],
          });
        }
      }

      // 4. RAN
      final ran = await supabase
          .from('ran_assessment_results')
          .select()
          .eq('child_id', childId);
      for (var r in ran) {
        allAssignments.add({
          'task_category': 'Quick Naming',
          'total_score': r['ran_score'],
          'session_duration_ms': ((r['naming_time_s'] as num?)?.toDouble() ?? 0) * 1000,
          'created_at': r['created_at'],
          'completed_at': r['created_at'],
        });
      }

      // Chronological Sort (Newest first)
      allAssignments.sort((a, b) {
        final dateA = DateTime.tryParse(a['completed_at'] ?? a['created_at'] ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0);
        final dateB = DateTime.tryParse(b['completed_at'] ?? b['created_at'] ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0);
        return dateB.compareTo(dateA);
      });

      return allAssignments;
    } catch (e) {
      return [];
    }
  }

  /// Teacher view: Fetch all students
  Future<List<Map<String, dynamic>>> getTeacherStudents() async {
    try {
      final data = await supabase
          .from('children')
          .select('*, profiles!parent_id(full_name)');
      return List<Map<String, dynamic>>.from(data);
    } catch (e) {
      return [];
    }
  }
}

final dashboardDataService = DashboardDataService();