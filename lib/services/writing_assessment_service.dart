// lib/services/writing_assessment_service.dart
//
// Supabase persistence layer for Writing Quest assessments.
// Stores session data and results in the writing_assessments table.

import '../services/supabase_client.dart';
import '../services/auth_service.dart';
import 'writing_api_service.dart';

class WritingAssessmentService {
  // ── Child lookup ─────────────────────────────────────────────

  Future<Map<String, dynamic>?> getCurrentChild() async {
    final user = authService.currentUser;
    if (user == null) return null;
    return await supabase
        .from('children')
        .select()
        .eq('parent_id', user.id)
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
      final now = DateTime.now().toIso8601String();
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
          })
          .select('id')
          .single();
      return row['id'] as String?;
    } catch (e) {
      // Non-fatal — app still shows results even if DB save fails
      return null;
    }
  }

  // ── Fetch history ─────────────────────────────────────────────

  /// Returns list of past writing assessments for the current user's child.
  Future<List<Map<String, dynamic>>> fetchHistory() async {
    final user = authService.currentUser;
    if (user == null) return [];
    final res = await supabase
        .from('writing_assessments')
        .select()
        .eq('parent_id', user.id)
        .order('created_at', ascending: false)
        .limit(20);
    return List<Map<String, dynamic>>.from(res as List);
  }
}

final writingAssessmentService = WritingAssessmentService();
