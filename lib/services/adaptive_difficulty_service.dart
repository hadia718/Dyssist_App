// lib/services/adaptive_difficulty_service.dart
//
// Rung promotion/demotion and Elo-style word-difficulty updates, built on
// top of ActivityService's existing session/accuracy queries — no new
// query logic, just new thresholds and persistence. Also flags a rung's
// pool for background regeneration via the FastAPI backend when it runs
// thin, without blocking gameplay.

import 'dart:async' show unawaited;
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' as http;

import 'activity_service.dart';
import 'activity_progress_service.dart';
import 'rung_config.dart';
import 'supabase_client.dart';

enum RungChange { promoted, demoted, none }

class AdaptiveDifficultyService {
  AdaptiveDifficultyService._();

  // K_child high: a child has few data points, needs to move fast.
  // K_word low: a word is touched by many children, should move slowly
  // and not swing on any one child's bad day.
  static const double kChild = 24;
  static const double kWord = 6;

  static const String _generationApiBaseUrl = String.fromEnvironment(
    'RAN_API_URL',
    defaultValue: 'https://dyssist-app.onrender.com',
  );
  static const int _thinPoolThreshold = 20;

  /// Pure function, no I/O — safe to unit test on its own.
  static (double newChildAbility, double newWordDifficulty) updateElo({
    required double childAbility,
    required double wordDifficulty,
    required bool correct,
  }) {
    final expected =
        1 / (1 + math.pow(10, (wordDifficulty - childAbility) / 400));
    final actual = correct ? 1.0 : 0.0;
    final newChild = childAbility + kChild * (actual - expected);
    final newWord = wordDifficulty + kWord * (expected - actual);
    return (newChild, newWord);
  }

  /// Call after ActivityService.completeSession, in place of (or alongside,
  /// while migrating) unlockNextLevelIfPassed.
  static Future<RungChange> evaluateRungChange({
    required String childId,
    required String activityId,
    required int levelNumber,
  }) async {
    // Guard against the wrong session moving the ladder: only a session
    // played at the child's actual current rung counts toward
    // promotion/demotion. Replaying an already-unlocked but non-current
    // level (practice/review) must not move current_rung.
    final currentRung = await ActivityProgressService.getCurrentRungByActivityId(
      childId: childId,
      activityId: activityId,
    );
    if (levelNumber != currentRung) {
      return RungChange.none;
    }

    final promoted = await ActivityService.rollingThresholdMet(
      childId: childId,
      activityId: activityId,
      levelNumber: levelNumber,
      accuracyThreshold: 80,
      requiredPasses: 3,
      lookback: 3,
    ) ||
        await ActivityService.rollingThresholdMet(
          childId: childId,
          activityId: activityId,
          levelNumber: levelNumber,
          accuracyThreshold: 90,
          requiredPasses: 2,
          lookback: 2,
        );

    if (promoted) {
      await ActivityProgressService.changeRung(
        childId: childId,
        activityId: activityId,
        delta: 1,
        reason: '3 consecutive passes or 2 sessions >=90%',
      );
      unawaited(
        _flagPoolIfThin(
          activityId: activityId,
          levelNumber:
          (levelNumber + 1).clamp(RungConfig.minRung, RungConfig.maxRung),
        ),
      );
      return RungChange.promoted;
    }

    final recent = await ActivityService.recentAccuracies(
      childId: childId,
      activityId: activityId,
      levelNumber: levelNumber,
      limit: 3,
    );
    final severeStruggle =
        recent.length >= 2 && recent[0] < 40 && recent[1] < 40;
    final softStruggle =
        recent.length >= 3 && recent.where((a) => a < 60).length >= 2;

    if (severeStruggle || softStruggle) {
      await ActivityProgressService.changeRung(
        childId: childId,
        activityId: activityId,
        delta: -1,
        reason: severeStruggle
            ? '2 consecutive sessions under 40%'
            : '2 of last 3 sessions under 60%',
      );
      unawaited(
        _flagPoolIfThin(
          activityId: activityId,
          levelNumber:
          (levelNumber - 1).clamp(RungConfig.minRung, RungConfig.maxRung),
        ),
      );
      return RungChange.demoted;
    }

    return RungChange.none;
  }

  /// If [levelNumber]'s approved word pool is thin, fires a non-blocking
  /// request to the FastAPI backend to generate more. The child's session
  /// never waits on this.
  static Future<void> _flagPoolIfThin({
    required String activityId,
    required int levelNumber,
  }) async {
    try {
      final count = await supabase
          .from('activity_words')
          .select('id')
          .eq('activity_id', activityId)
          .eq('level_number', levelNumber)
          .count();
      if ((count.count ?? 0) >= _thinPoolThreshold) return;

      unawaited(http.post(
        Uri.parse('$_generationApiBaseUrl/generation/trigger'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'activity_id': activityId,
          'level_number': levelNumber,
        }),
      ).catchError((e) {
        debugPrint('[AdaptiveDifficultyService] trigger failed: $e');
      }));
    } catch (e) {
      debugPrint('[AdaptiveDifficultyService] thin-pool check failed: $e');
    }
  }
}