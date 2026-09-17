import 'package:flutter/foundation.dart';
import 'supabase_client.dart';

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
}