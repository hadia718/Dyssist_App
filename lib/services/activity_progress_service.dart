import 'package:flutter/foundation.dart';
import 'supabase_client.dart';
import 'rung_config.dart';

class ActivityProgressService {
  static final Map<String, String> _activityIdCache = {};

  /// Looks up an activity's UUID from the `activities` table by its code column.
  /// Uses an in-memory cache to avoid repeated network calls.
  static Future<String?> getActivityId(String activityCode) async {
    if (_activityIdCache.containsKey(activityCode)) {
      return _activityIdCache[activityCode];
    }

    try {
      final response = await supabase
          .from('activities')
          .select('id')
          .eq('code', activityCode)
          .maybeSingle();

      if (response != null && response['id'] != null) {
        final String id = response['id'] as String;
        _activityIdCache[activityCode] = id;
        return id;
      }
    } catch (e) {
      debugPrint('Error getting activity ID for $activityCode: $e');
    }

    return null;
  }

  /// Queries activity_progress table for a matching row and returns unlocked_level or 1.
  static Future<int> getUnlockedLevel({
    required String? childId,
    required String activityCode,
  }) async {
    if (childId == null) return 1;

    try {
      final activityId = await getActivityId(activityCode);
      if (activityId == null) return 1;

      final response = await supabase
          .from('activity_progress')
          .select('unlocked_level')
          .eq('child_id', childId)
          .eq('activity_id', activityId)
          .maybeSingle();

      if (response != null && response['unlocked_level'] != null) {
        return response['unlocked_level'] as int;
      }
    } catch (e) {
      debugPrint('Error fetching unlocked level for $activityCode: $e');
    }

    return 1;
  }

  /// Upserts a row into activity_progress without downgrading unlocked_level.
  static Future<void> unlockLevel({
    required String? childId,
    required String activityCode,
    required int level,
    String? ageBand,
  }) async {
    if (childId == null) return;

    try {
      final activityId = await getActivityId(activityCode);
      if (activityId == null) return;

      final currentLevel = await getUnlockedLevel(
        childId: childId,
        activityCode: activityCode,
      );

      if (level <= currentLevel) return;

      final data = <String, dynamic>{
        'child_id': childId,
        'activity_id': activityId,
        'unlocked_level': level,
        'updated_at': DateTime.now().toIso8601String(),
      };
      if (ageBand != null) {
        data['age_band'] = ageBand;
      }

      await supabase
          .from('activity_progress')
          .upsert(data, onConflict: 'child_id,activity_id');
    } catch (e) {
      debugPrint('Error unlocking level for $activityCode: $e');
    }
  }

  /// Queries the activity_best_scores view for a matching best score or returns 0.
  static Future<int> getBestScore({
    required String? childId,
    required String activityCode,
    required int levelNumber,
  }) async {
    if (childId == null) return 0;

    try {
      final activityId = await getActivityId(activityCode);
      if (activityId == null) return 0;

      final response = await supabase
          .from('activity_best_scores')
          .select('best_score')
          .eq('child_id', childId)
          .eq('activity_id', activityId)
          .eq('level_number', levelNumber)
          .maybeSingle();

      if (response != null && response['best_score'] != null) {
        return response['best_score'] as int;
      }
    } catch (e) {
      debugPrint('Error fetching best score for $activityCode level $levelNumber: $e');
    }

    return 0;
  }

  static Future<Map<String, dynamic>?> _getProgressRow({
    required String childId,
    required String activityId,
  }) async {
    try {
      return await supabase
          .from('activity_progress')
          .select('current_rung, highest_unlocked_rung, elo_ability')
          .eq('child_id', childId)
          .eq('activity_id', activityId)
          .maybeSingle();
    } catch (e) {
      debugPrint('Error fetching rung state: $e');
      return null;
    }
  }

  /// The rung currently being served (defaults to 1, same as unlocked_level).
  static Future<int> getCurrentRung({
    required String? childId,
    required String activityCode,
  }) async {
    if (childId == null) return 1;
    final activityId = await getActivityId(activityCode);
    if (activityId == null) return 1;
    final row = await _getProgressRow(childId: childId, activityId: activityId);
    return (row?['current_rung'] as int?) ?? 1;
  }

  /// This child's Elo ability for [activityCode]. Seeded from the current
  /// rung's base difficulty the first time it's read (no row/column value
  /// yet), from then on reads the stored value.
  static Future<double> getEloAbility({
    required String? childId,
    required String activityCode,
  }) async {
    if (childId == null) return RungConfig.seedFor(1);
    final activityId = await getActivityId(activityCode);
    if (activityId == null) return RungConfig.seedFor(1);
    final row = await _getProgressRow(childId: childId, activityId: activityId);
    final existing = row?['elo_ability'];
    if (existing != null) return (existing as num).toDouble();
    final rung = (row?['current_rung'] as int?) ?? 1;
    return RungConfig.seedFor(rung);
  }

  static Future<void> setEloAbility({
    required String childId,
    required String activityCode,
    required double eloAbility,
  }) async {
    try {
      final activityId = await getActivityId(activityCode);
      if (activityId == null) return;
      await supabase.from('activity_progress').upsert({
        'child_id': childId,
        'activity_id': activityId,
        'elo_ability': eloAbility,
        'updated_at': DateTime.now().toIso8601String(),
      }, onConflict: 'child_id,activity_id');
    } catch (e) {
      debugPrint('Error saving Elo ability: $e');
    }
  }

  /// Same as getCurrentRung, but for when you already have activityId
  /// (skips the activityCode -> activityId lookup).
  static Future<int> getCurrentRungByActivityId({
    required String childId,
    required String activityId,
  }) async {
    final row = await _getProgressRow(childId: childId, activityId: activityId);
    return (row?['current_rung'] as int?) ?? 1;
  }

  /// Moves current_rung by [delta] (clamped 0-4), keeps
  /// highest_unlocked_rung as a high-water mark so a demotion never hides
  /// a level the child already reached, keeps legacy unlocked_level in
  /// sync, and logs the reason.
  static Future<void> changeRung({
    required String childId,
    required String activityId,
    required int delta,
    required String reason,
  }) async {
    try {
      final row = await supabase
          .from('activity_progress')
          .select('current_rung, highest_unlocked_rung')
          .eq('child_id', childId)
          .eq('activity_id', activityId)
          .maybeSingle();

      final current = (row?['current_rung'] as int?) ?? 1;
      final highest = (row?['highest_unlocked_rung'] as int?) ?? 1;
      final newRung = (current + delta).clamp(0, 4);
      final newHighest = newRung > highest ? newRung : highest;
      final needsReview = delta < 0 && current == 0 && newRung == 0;

      await supabase.from('activity_progress').upsert({
        'child_id': childId,
        'activity_id': activityId,
        'current_rung': newRung,
        'highest_unlocked_rung': newHighest,
        'unlocked_level': newHighest,
        'sessions_since_last_change': 0,
        'last_change_at': DateTime.now().toIso8601String(),
        'last_change_reason': reason,
        if (needsReview) 'needs_human_review': true,
        'updated_at': DateTime.now().toIso8601String(),
      }, onConflict: 'child_id,activity_id');
    } catch (e) {
      debugPrint('Error changing rung: $e');
    }
  }
}