import 'package:flutter/foundation.dart';
import 'supabase_client.dart';
import 'rung_config.dart';

class AdaptiveProgressState {
  final int placementRung;
  final int currentRung;
  final int highestUnlockedRung;
  final int visibleLevel;
  final int highestVisibleLevel;
  final double eloAbility;

  /// When the rung last moved. Promotion/demotion only counts sessions that
  /// finished AFTER this instant, so the same sessions can never be reused
  /// as evidence for a second move.
  final DateTime? lastChangeAt;

  const AdaptiveProgressState({
    required this.placementRung,
    required this.currentRung,
    required this.highestUnlockedRung,
    required this.visibleLevel,
    required this.highestVisibleLevel,
    required this.eloAbility,
    this.lastChangeAt,
  });
}

class ActivityProgressService {
  static final Map<String, String> _activityIdCache = {};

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
        final id = response['id'] as String;
        _activityIdCache[activityCode] = id;
        return id;
      }
    } catch (e) {
      debugPrint('Error getting activity ID for $activityCode: $e');
    }
    return null;
  }

  static int visibleLevelForRung({
    required int rung,
    required int placementRung,
  }) {
    if (rung <= placementRung) return 1;
    return (rung - placementRung + 1).clamp(1, 3);
  }

  static int rungForVisibleLevel({
    required int visibleLevel,
    required int placementRung,
  }) {
    return (placementRung + visibleLevel - 1)
        .clamp(RungConfig.minRung, RungConfig.maxRung);
  }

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
        return (response['unlocked_level'] as num).toInt().clamp(1, 3);
      }
    } catch (e) {
      debugPrint('Error fetching unlocked level for $activityCode: $e');
    }
    return 1;
  }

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
        'unlocked_level': level.clamp(1, 3),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };
      if (ageBand != null) data['age_band'] = ageBand;
      await supabase
          .from('activity_progress')
          .upsert(data, onConflict: 'child_id,activity_id');
    } catch (e) {
      debugPrint('Error unlocking level for $activityCode: $e');
    }
  }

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
        return (response['best_score'] as num).toInt();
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
          .select(
            'placement_rung,current_rung,highest_unlocked_rung,elo_ability,unlocked_level,last_change_at',
          )
          .eq('child_id', childId)
          .eq('activity_id', activityId)
          .maybeSingle();
    } catch (e) {
      debugPrint('Error fetching rung state: $e');
      return null;
    }
  }

  static Future<AdaptiveProgressState> getAdaptiveStateByActivityId({
    required String childId,
    required String activityId,
  }) async {
    final row = await _getProgressRow(childId: childId, activityId: activityId);
    final current = ((row?['current_rung'] as num?)?.toInt() ?? 1)
        .clamp(RungConfig.minRung, RungConfig.maxRung);
    final placement = ((row?['placement_rung'] as num?)?.toInt() ?? current)
        .clamp(RungConfig.minRung, RungConfig.maxRung);
    final highest = ((row?['highest_unlocked_rung'] as num?)?.toInt() ?? current)
        .clamp(RungConfig.minRung, RungConfig.maxRung);
    final ability = (row?['elo_ability'] as num?)?.toDouble() ??
        RungConfig.seedFor(current);
    return AdaptiveProgressState(
      placementRung: placement,
      currentRung: current,
      highestUnlockedRung: highest,
      visibleLevel: visibleLevelForRung(rung: current, placementRung: placement),
      highestVisibleLevel:
          visibleLevelForRung(rung: highest, placementRung: placement),
      eloAbility: ability,
      lastChangeAt:
          DateTime.tryParse(row?['last_change_at']?.toString() ?? ''),
    );
  }

  static Future<AdaptiveProgressState?> getAdaptiveState({
    required String? childId,
    required String activityCode,
  }) async {
    if (childId == null) return null;
    final activityId = await getActivityId(activityCode);
    if (activityId == null) return null;
    return getAdaptiveStateByActivityId(childId: childId, activityId: activityId);
  }

  static Future<int> getCurrentRung({
    required String? childId,
    required String activityCode,
  }) async {
    final state = await getAdaptiveState(childId: childId, activityCode: activityCode);
    return state?.currentRung ?? 1;
  }

  static Future<int> getCurrentVisibleLevel({
    required String? childId,
    required String activityCode,
  }) async {
    final state = await getAdaptiveState(childId: childId, activityCode: activityCode);
    return state?.visibleLevel ?? 1;
  }

  static Future<double> getEloAbility({
    required String? childId,
    required String activityCode,
  }) async {
    final state = await getAdaptiveState(childId: childId, activityCode: activityCode);
    return state?.eloAbility ?? RungConfig.seedFor(1);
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
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'child_id,activity_id');
    } catch (e) {
      debugPrint('Error saving Elo ability: $e');
    }
  }

  static Future<int> getCurrentRungByActivityId({
    required String childId,
    required String activityId,
  }) async {
    final state = await getAdaptiveStateByActivityId(
      childId: childId,
      activityId: activityId,
    );
    return state.currentRung;
  }

  static Future<void> noteSessionWithoutRungChange({
    required String childId,
    required String activityId,
  }) async {
    try {
      final row = await supabase
          .from('activity_progress')
          .select('sessions_since_last_change')
          .eq('child_id', childId)
          .eq('activity_id', activityId)
          .maybeSingle();
      final count = ((row?['sessions_since_last_change'] as num?)?.toInt() ?? 0) + 1;
      await supabase.from('activity_progress').upsert({
        'child_id': childId,
        'activity_id': activityId,
        'sessions_since_last_change': count,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'child_id,activity_id');
    } catch (e) {
      debugPrint('Error updating adaptive session counter: $e');
    }
  }

  static Future<AdaptiveProgressState> changeRung({
    required String childId,
    required String activityId,
    required int delta,
    required String reason,
  }) async {
    final before = await getAdaptiveStateByActivityId(
      childId: childId,
      activityId: activityId,
    );
    final newRung = (before.currentRung + delta)
        .clamp(RungConfig.minRung, RungConfig.maxRung);
    final newHighest = newRung > before.highestUnlockedRung
        ? newRung
        : before.highestUnlockedRung;
    final highestVisible = visibleLevelForRung(
      rung: newHighest,
      placementRung: before.placementRung,
    );
    final needsReview = delta < 0 &&
        before.currentRung == RungConfig.minRung &&
        newRung == RungConfig.minRung;

    try {
      await supabase.from('activity_progress').upsert({
        'child_id': childId,
        'activity_id': activityId,
        'placement_rung': before.placementRung,
        'current_rung': newRung,
        'highest_unlocked_rung': newHighest,
        'unlocked_level': highestVisible,
        'sessions_since_last_change': 0,
        'last_change_at': DateTime.now().toUtc().toIso8601String(),
        'last_change_reason': reason,
        if (needsReview) 'needs_human_review': true,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'child_id,activity_id');
    } catch (e) {
      debugPrint('Error changing rung: $e');
    }

    return AdaptiveProgressState(
      placementRung: before.placementRung,
      currentRung: newRung,
      highestUnlockedRung: newHighest,
      visibleLevel: visibleLevelForRung(
        rung: newRung,
        placementRung: before.placementRung,
      ),
      highestVisibleLevel: highestVisible,
      eloAbility: before.eloAbility,
      lastChangeAt: DateTime.now().toUtc(),
    );
  }
}
