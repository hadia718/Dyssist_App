// lib/services/phonics_storage_service.dart
//
// Saves a completed Phonics (Letter & Word Fun) assessment result to the
// `phonics_assessment_results` Supabase table.
// Mirrors the pattern of RanStorageService so both modules behave identically.

import 'auth_service.dart';
import 'supabase_client.dart';

const _kResultsTable = 'phonics_assessment_results';

class PhonicsStorageService {
  /// Save a completed quiz result for [childId] to Supabase.
  ///
  /// [childId] may be null if the child profile hasn't loaded yet —
  /// the row is still saved with just the parent user_id so no data is lost.
  static Future<void> saveResult({
    required String? childId,
    required String mode,
    required int totalQuestions,
    required int correctAnswers,
    required int score,
    required int accuracyPercent,
    required int sessionDurationMs, // Already here!
    required List<Map<String, dynamic>> history,
  }) async {
    final user = authService.currentUser;
    if (user == null) throw Exception('Not logged in');

    await supabase.from(_kResultsTable).insert({
      // Relations
      'user_id':  user.id,
      if (childId != null) 'child_id': childId,

      // Core scores
      'mode':             mode,
      'total_questions':  totalQuestions,
      'correct_answers':  correctAnswers,
      'score':            score,
      'accuracy_percent': accuracyPercent,

      // ADD THIS LINE BELOW:
      'session_duration_ms': sessionDurationMs,

      // Full question-by-question breakdown
      'question_breakdown': history,

      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  /// Fetch all past phonics results for [childId], newest first.
  static Future<List<Map<String, dynamic>>> fetchResults({
    required String childId,
  }) async {
    final data = await supabase
        .from(_kResultsTable)
        .select()
        .eq('child_id', childId)
        .order('created_at', ascending: false);

    return List<Map<String, dynamic>>.from(data);
  }
}
