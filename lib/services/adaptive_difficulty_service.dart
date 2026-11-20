// lib/services/adaptive_difficulty_service.dart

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

  static const double kChild = 24;
  static const double kWord = 6;

  static const String _generationApiBaseUrl = String.fromEnvironment(
    'RAN_API_URL',
    defaultValue: 'https://dyssist-app.onrender.com',
  );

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

  /// Evaluates one completed session against the child's *current internal
  /// rung*. Games still store sessions using visible Level 1-3. The
  /// placement rung defines how the five internal rungs project onto those
  /// three visible levels, so a support dip below placement stays Level 1.
  static Future<RungChange> evaluateRungChange({
    required String childId,
    required String activityId,
    required int visibleLevelNumber,
  }) async {
    final state = await ActivityProgressService.getAdaptiveStateByActivityId(
      childId: childId,
      activityId: activityId,
    );

    // Replays/review of a non-current visible level never move the ladder.
    if (visibleLevelNumber != state.visibleLevel) {
      await ActivityProgressService.noteSessionWithoutRungChange(
        childId: childId,
        activityId: activityId,
      );
      return RungChange.none;
    }

    // Only sessions finished AFTER the last rung change are evidence for the
    // next one. Without this, rungs that share a visible level could be
    // promoted twice from the same three sessions.
    final since = state.lastChangeAt;

    final promoted = await ActivityService.rollingThresholdMet(
          childId: childId,
          activityId: activityId,
          levelNumber: visibleLevelNumber,
          accuracyThreshold: 80,
          requiredPasses: 3,
          lookback: 3,
          since: since,
        ) ||
        await ActivityService.rollingThresholdMet(
          childId: childId,
          activityId: activityId,
          levelNumber: visibleLevelNumber,
          accuracyThreshold: 90,
          requiredPasses: 2,
          lookback: 2,
          since: since,
        );

    if (promoted && state.currentRung < RungConfig.maxRung) {
      final after = await ActivityProgressService.changeRung(
        childId: childId,
        activityId: activityId,
        delta: 1,
        reason: '3 sessions >=80% or 2 sessions >=90%',
      );
      unawaited(_flagPoolIfThin(
        activityId: activityId,
        internalRung: after.currentRung,
        visibleLevelNumber: after.visibleLevel,
      ));
      return RungChange.promoted;
    }

    final recent = await ActivityService.recentAccuracies(
      childId: childId,
      activityId: activityId,
      levelNumber: visibleLevelNumber,
      limit: 3,
      since: since,
    );
    final severeStruggle =
        recent.length >= 2 && recent[0] < 40 && recent[1] < 40;
    final softStruggle =
        recent.length >= 3 && recent.where((a) => a < 60).length >= 2;

    if ((severeStruggle || softStruggle) &&
        state.currentRung > RungConfig.minRung) {
      final after = await ActivityProgressService.changeRung(
        childId: childId,
        activityId: activityId,
        delta: -1,
        reason: severeStruggle
            ? '2 consecutive sessions under 40%'
            : '2 of last 3 sessions under 60%',
      );
      unawaited(_flagPoolIfThin(
        activityId: activityId,
        internalRung: after.currentRung,
        visibleLevelNumber: after.visibleLevel,
      ));
      return RungChange.demoted;
    }

    if ((severeStruggle || softStruggle) &&
        state.currentRung == RungConfig.minRung) {
      // changeRung(0) records the repeated floor struggle and sets review.
      final after = await ActivityProgressService.changeRung(
        childId: childId,
        activityId: activityId,
        delta: -1,
        reason: severeStruggle
            ? 'Repeated struggle at minimum rung: 2 sessions under 40%'
            : 'Repeated struggle at minimum rung: 2 of last 3 under 60%',
      );
      // A child who is already on the floor can still expose a missing
      // support-content pool. Check the exact internal rung even though no
      // further demotion is possible.
      unawaited(_flagPoolIfThin(
        activityId: activityId,
        internalRung: after.currentRung,
        visibleLevelNumber: after.visibleLevel,
      ));
      return RungChange.none;
    }

    await ActivityProgressService.noteSessionWithoutRungChange(
      childId: childId,
      activityId: activityId,
    );
    return RungChange.none;
  }

  static Future<void> _flagPoolIfThin({
    required String activityId,
    required int internalRung,
    required int visibleLevelNumber,
  }) async {
    try {
      final activity = await supabase
          .from('activities')
          .select('code')
          .eq('id', activityId)
          .maybeSingle();
      final activityCode = activity?['code']?.toString();
      // Activities the backend can generate content for. Others (Reading
      // Time, Beat Your Score, Letter Trace, Word Machine, Odd One Out,
      // Sound Detective) need human-written content, so no request is sent.
      const generatable = {
        'sound_smash',
        'sound_to_spell',
        'monster_names',
        'sight_word_flash',
        'rhyme_match',
        'pattern_detective',
        'word_vines',
        'fill_the_blank',
      };
      if (activityCode == null || !generatable.contains(activityCode)) return;

      // The backend is the single authority on pool size: it counts suitable
      // approved words by linguistic rung (not Elo) plus drafts already
      // waiting for review, and returns without generating if the pool is
      // full. Always asking it keeps app and server from disagreeing.
      const batchSize = 10;
      final response = await http.post(
        Uri.parse('$_generationApiBaseUrl/generation/trigger'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization':
              'Bearer ${supabase.auth.currentSession?.accessToken ?? ''}',
        },
        body: jsonEncode({
          'activity_id': activityId,
          'rung_key': internalRung,
          'visible_level_number': visibleLevelNumber,
          'batch_size': batchSize,
        }),
      );

      if (response.statusCode < 200 || response.statusCode >= 300) {
        debugPrint(
          '[AdaptiveDifficultyService] generation trigger failed '
          '(${response.statusCode}): ${response.body}',
        );
      } else {
        debugPrint(
          '[AdaptiveDifficultyService] generation queued for '
          '$activityCode (R$internalRung, Level $visibleLevelNumber).',
        );
      }
    } catch (e) {
      debugPrint('[AdaptiveDifficultyService] thin-pool check failed: $e');
    }
  }
}
