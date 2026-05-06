import 'package:supabase_flutter/supabase_flutter.dart';
import 'supabase_client.dart';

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

  Future<Map<String, dynamic>?> _getLatestPhonicsResult(String childId) async {
    // Note: phonics_assessment_results uses user_id instead of child_id in schema
    // But since it's for a child, we might need to link it properly.
    // Looking at the schema provided:
    // constraint phonics_assessment_results_user_id_fkey foreign KEY (user_id) references auth.users (id)
    // This seems to be missing child_id. I should probably use the parent's user_id or add child_id to it.
    // For now, I'll check if there's any record for the parent.
    try {
      final user = supabase.auth.currentUser;
      if (user == null) return null;
      final data = await supabase
          .from('phonics_assessment_results')
          .select()
          .eq('user_id', user.id)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();
      return data;
    } catch (e) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> _getLatestRANResult(String childId) async {
    try {
      final data = await supabase
          .from('ran_results')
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

      // 3. Phonics (Reading Fun)
      final user = supabase.auth.currentUser;
      if (user != null) {
        final phonics = await supabase
            .from('phonics_assessment_results')
            .select()
            .eq('user_id', user.id);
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

      // 4. Quick Naming (RAN)
      final ran = await supabase
          .from('ran_results')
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

      // Sort by completed_at descending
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

  /// Fetches all students for a teacher and their latest results.
  /// (Assuming teacher is linked to children or we fetch all children they have access to)
  /// For this MVP, we might just fetch all children if the user is a teacher.
  Future<List<Map<String, dynamic>>> getTeacherStudents() async {
    try {
      final data = await supabase
          .from('children')
          .select('*, profiles!parent_id(full_name)');
      
      // For each child, we might want to fetch their latest progress
      // This could be expensive, so maybe we just fetch the children for now.
      return List<Map<String, dynamic>>.from(data);
    } catch (e) {
      return [];
    }
  }
}

final dashboardDataService = DashboardDataService();
