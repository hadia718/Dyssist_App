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
      // For now, we'll treat assessment_sessions as assignments
      final data = await supabase
          .from('assessment_sessions')
          .select()
          .eq('child_id', childId)
          .order('completed_at', ascending: false);
      return List<Map<String, dynamic>>.from(data);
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
