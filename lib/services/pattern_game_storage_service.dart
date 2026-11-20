import 'package:flutter/foundation.dart';
import 'activity_progress_service.dart';
import 'skill_tags.dart';
import 'supabase_client.dart';
import 'activity_run_log.dart';

class PatternGameStorageService {
  static const String activityCode = 'pattern_detective';

  /// Starts a new session in `activity_sessions` and returns its UUID.
  static Future<String?> startSession({
    required String? childId,
    required int levelNumber,
    required int totalRounds,
    String? ageBand,
  }) async {
    if (childId == null) return null;

    try {
      final activityId = await ActivityProgressService.getActivityId(activityCode);
      if (activityId == null) return null;

      final response = await supabase
          .from('activity_sessions')
          .insert({
        'child_id': childId,
        'activity_id': activityId,
        'level_number': levelNumber,
        'started_at': DateTime.now().toUtc().toIso8601String(),
        'total_rounds': totalRounds,
        if (ageBand != null) 'age_band': ageBand,
      })
          .select('id')
          .single();

      final startedId = response['id'] as String?;
      ActivityRunLog.start(startedId);
      return startedId;
    } catch (e) {
      debugPrint('Error starting session: $e');
      return null;
    }
  }

  /// Inserts a round attempt into `activity_attempts`.
  static Future<void> logAttempt({
    required String? sessionId,
    required String skillTag,
    required String targetText,
    required bool wasCorrect,
    String? selectedAnswer,
    int? responseTimeMs,
  }) async {
    if (sessionId == null) return;

    ActivityRunLog.attempt(
      sessionId,
      skillTag: skillTag,
      target: targetText,
      answer: selectedAnswer ?? '',
      correct: wasCorrect,
      responseTimeMs: responseTimeMs ?? 0,
    );
    try {
      await supabase.from('activity_attempts').insert({
        'session_id': sessionId,
        'skill_tag': SkillTags.canonicalize(skillTag),
        'target_text': targetText,
        'was_correct': wasCorrect,
        if (selectedAnswer != null) 'selected_answer': selectedAnswer,
        if (responseTimeMs != null) 'response_time_ms': responseTimeMs,
      });
    } catch (e) {
      debugPrint('Error logging attempt: $e');
    }
  }

  /// Updates an existing `activity_sessions` row upon completion.
  static Future<void> completeSession({
    required String? sessionId,
    required int correctCount,
    required int totalRounds,
    required bool passed,
  }) async {
    if (sessionId == null) return;

    try {
      final accuracy = totalRounds > 0 ? (correctCount / totalRounds * 100) : 0.0;
      await supabase.from('activity_sessions').update({
        'completed_at': DateTime.now().toUtc().toIso8601String(),
        'correct_count': correctCount,
        'score': correctCount,
        'accuracy_percent': accuracy,
        'passed': passed,
      }).eq('id', sessionId);
    } catch (e) {
      debugPrint('Error completing session: $e');
    }
  }
}