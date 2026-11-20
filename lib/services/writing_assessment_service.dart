import '../services/supabase_client.dart';
import '../services/auth_service.dart';
import '../services/child_service.dart';
import 'writing_api_service.dart';

class WritingAssessmentService {
  // ── Child lookup ─────────────────────────────────────────────

  /// Fetches the current child profile linked to the parent.
  Future<Map<String, dynamic>?> getCurrentChild() async {
    final user = authService.currentUser;
    if (user == null) return null;

    // The child the app is already using (a parent may have several).
    final active = childService.currentChild;
    if (active != null) return active;

    // .limit(1) because .maybeSingle() throws when a parent has 2+ children.
    return await supabase
        .from('children')
        .select()
        .eq('parent_id', user.id)
        .order('created_at', ascending: true)
        .limit(1)
        .maybeSingle();
  }

  // ── Save result to Supabase ───────────────────────────────────

  /// Inserts a completed writing assessment into the database.
  /// Returns the newly created row ID.
  Future<String?> saveResult({
    required WritingResult result,
    String? imageUrl,
    int? timeSpentSeconds,
  }) async {
    final user = authService.currentUser;
    if (user == null) return null;

    final child = await getCurrentChild();

    try {
      final row = await supabase
          .from('writing_assessments')
          .insert({
        'parent_id':            user.id,
        'child_id':             child?['id'],
        'child_name':           child?['name'],
        'child_age':            child?['age'],
        'prediction':           result.prediction,
        'dyslexia_probability': result.dyslexiaProbability,
        'risk_level':           result.riskLevel,
        'risk_color':           result.riskColor,
        'features':             result.features,
        'feature_flags':        result.featureFlags,
        'flagged_count':        result.flaggedCount,
        'summary':              result.summary,
        'image_quality':        result.imageQuality,
        'image_url':            imageUrl,
        'time_spent_seconds':   timeSpentSeconds ?? 0,
        'created_at':           DateTime.now().toUtc().toIso8601String(),
      })
          .select('id')
          .single();

      return row['id'] as String?;
    } catch (e) {
      // Non-fatal — we log the error but don't crash the UI
      print('Supabase Writing Save Error: $e');
      return null;
    }
  }

  // ── Fetch history ─────────────────────────────────────────────

  /// Returns list of past writing assessments for the current user's child.
  Future<List<Map<String, dynamic>>> fetchHistory({String? childId}) async {
    final user = authService.currentUser;
    if (user == null) return [];

    try {
      var query = supabase.from('writing_assessments').select();

      // If childId is provided, filter by it; otherwise, use parent_id
      if (childId != null) {
        query = query.eq('child_id', childId);
      } else {
        query = query.eq('parent_id', user.id);
      }

      final res = await query
          .order('created_at', ascending: false)
          .limit(20);

      return List<Map<String, dynamic>>.from(res);
    } catch (e) {
      print('Supabase Writing Fetch Error: $e');
      return [];
    }
  }
}

final writingAssessmentService = WritingAssessmentService();