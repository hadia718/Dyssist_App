import 'package:flutter/foundation.dart';
import 'activity_progress_service.dart';
import 'activity_service.dart';
import 'skill_tags.dart';
import 'supabase_client.dart';
import 'activity_run_log.dart';

/// Storage service for the Sound Smash phonics activity.
///
/// Mirrors [PatternGameStorageService]'s pattern (session -> attempts -> complete),
/// which is the one confirmed-correct/complete pattern in the existing codebase.
/// Deliberately centralizes all Supabase access here instead of inline
/// `supabase.from(...)` calls in the widget, per the project handoff doc
/// (Section 3): the inline-insert drift seen in Pattern Detective — a working
/// service existing side-by-side with a separate inline insert missing
/// `age_band` — should not be repeated a fourth time.
class SoundSmashStorageService {
  static const String activityCode = 'sound_smash';

  /// Sound Smash's `age_band` reflects the LEVEL's designed target band,
  /// never the child's real chronological age — these are deliberately
  /// separate concepts (see handoff doc Section 1). Level unlock is
  /// skill-based (80% accuracy), not age-gated.
  static String ageBandForLevel(int level) {
    switch (level) {
      case 1:
        return '5-6';
      case 2:
        return '7-8';
      case 3:
        return '9-10';
      default:
        return '5-6';
    }
  }

  /// Starts a new session in `activity_sessions` and returns its UUID.
  static Future<String?> startSession({
    required String? childId,
    required int levelNumber,
    required int totalRounds,
  }) async {
    if (childId == null || childId.isEmpty) return null;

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
        'age_band': ageBandForLevel(levelNumber),
      })
          .select('id')
          .single();

      final startedId = response['id'] as String?;
      ActivityRunLog.start(startedId);
      return startedId;
    } catch (e) {
      debugPrint('Error starting Sound Smash session: $e');
      return null;
    }
  }

  /// Inserts one round's attempt into `activity_attempts`.
  ///
  /// [usedHint] records whether the auto slow-blend recovery replay was
  /// triggered at any point during this round — used to distinguish
  /// independent-correct from hint-assisted-correct, a real diagnostic
  /// requirement from the original design (handoff doc Section 1 & 2).
  static Future<void> logAttempt({
    required String? sessionId,
    required String wordId,
    required String skillTag,
    required String targetText,
    required bool wasCorrect,
    required bool usedHint,
    String? selectedAnswer,
    int? responseTimeMs,
  }) async {
    if (sessionId == null) return;

    try {
      await ActivityService.logAttempt(
        sessionId: sessionId,
        wordId: wordId,
        skillTag: skillTag,
        targetText: targetText,
        wasCorrect: wasCorrect,
        selectedAnswer: selectedAnswer ?? '',
        responseTimeMs: responseTimeMs ?? 0,
        usedHint: usedHint,
      );
    } catch (e) {
      debugPrint('Error logging Sound Smash attempt: $e');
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
      debugPrint('Error completing Sound Smash session: $e');
    }
  }

  /// Fetches the word_ids answered in the child's most recent COMPLETED
  /// session for this activity + level, so the next session can exclude
  /// them (no-repeat-last-session logic). Exact same query pattern already
  /// used correctly in `pattern_detective_screen.dart` — reused here rather
  /// than re-derived, per the handoff doc's explicit instruction.
  static Future<List<String>> getLastSessionWordIds({
    required String? childId,
    required int levelNumber,
  }) async {
    if (childId == null || childId.isEmpty) return [];

    try {
      final activityId = await ActivityProgressService.getActivityId(activityCode);
      if (activityId == null) return [];

      final lastSession = await supabase
          .from('activity_sessions')
          .select('id')
          .eq('child_id', childId)
          .eq('activity_id', activityId)
          .eq('level_number', levelNumber)
          .not('completed_at', 'is', null)
          .order('completed_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (lastSession == null || lastSession['id'] == null) return [];

      final prevAttempts = await supabase
          .from('activity_attempts')
          .select('word_id')
          .eq('session_id', lastSession['id'] as String);

      return (prevAttempts as List)
          .map((a) => a['word_id']?.toString())
          .whereType<String>()
          .toList();
    } catch (e) {
      debugPrint('Error fetching last Sound Smash session word_ids: $e');
      return [];
    }
  }

  /// Fetches this activity's `activity_id` UUID (thin passthrough, cached
  /// by [ActivityProgressService]).
  static Future<String?> getActivityId() {
    return ActivityProgressService.getActivityId(activityCode);
  }
}