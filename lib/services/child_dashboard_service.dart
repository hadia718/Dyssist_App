import 'package:flutter/foundation.dart';

import 'supabase_client.dart';

class ChildDashboardStats {
  final int totalPoints;
  final int level;
  final int streak;
  final double levelProgress;
  final int pointsToNextLevel;
  final int activitiesThisWeek;
  final int learningMinutesThisWeek;
  final List<bool> activeWeekDays;

  const ChildDashboardStats({
    required this.totalPoints,
    required this.level,
    required this.streak,
    required this.levelProgress,
    required this.pointsToNextLevel,
    required this.activitiesThisWeek,
    required this.learningMinutesThisWeek,
    required this.activeWeekDays,
  });

  static const empty = ChildDashboardStats(
    totalPoints: 0,
    level: 1,
    streak: 0,
    levelProgress: 0,
    pointsToNextLevel: ChildDashboardService.pointsPerLevel,
    activitiesThisWeek: 0,
    learningMinutesThisWeek: 0,
    activeWeekDays: <bool>[false, false, false, false, false, false, false],
  );
}

/// Read-only summary service for the child dashboard.
///
/// It intentionally derives dashboard statistics from completed
/// `activity_sessions` instead of introducing duplicate summary tables.
/// `points_earned` is used when populated. Older sessions created before that
/// column existed fall back to 10 points per correct round so existing history
/// still contributes to the child's total.
class ChildDashboardService {
  ChildDashboardService._();

  static const int pointsPerLevel = 500;
  static const int _pageSize = 1000;

  static Future<ChildDashboardStats> fetchStats(String childId) async {
    if (childId.isEmpty) return ChildDashboardStats.empty;

    try {
      final rows = await _fetchCompletedSessions(childId);
      if (rows.isEmpty) return ChildDashboardStats.empty;

      var totalPoints = 0;
      var activitiesThisWeek = 0;
      var learningMsThisWeek = 0;
      final activeDays = <DateTime>{};

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final weekStart = today.subtract(Duration(days: today.weekday - 1));

      for (final row in rows) {
        final completedRaw = row['completed_at']?.toString();
        if (completedRaw == null) continue;
        final completed = DateTime.tryParse(completedRaw)?.toLocal();
        if (completed == null) continue;

        final day = DateTime(completed.year, completed.month, completed.day);
        activeDays.add(day);

        final storedPoints = (row['points_earned'] as num?)?.toInt() ?? 0;
        final correctCount = (row['correct_count'] as num?)?.toInt() ?? 0;
        totalPoints += storedPoints > 0 ? storedPoints : correctCount * 10;

        if (!day.isBefore(weekStart)) {
          activitiesThisWeek += 1;
          learningMsThisWeek += (row['duration_ms'] as num?)?.toInt() ?? 0;
        }
      }

      final level = (totalPoints ~/ pointsPerLevel) + 1;
      final pointsIntoLevel = totalPoints % pointsPerLevel;
      final levelProgress = pointsIntoLevel / pointsPerLevel;
      final pointsToNextLevel = pointsPerLevel - pointsIntoLevel;
      final streak = _calculateCurrentStreak(activeDays, today);
      final activeWeekDays = List<bool>.generate(7, (index) {
        final day = weekStart.add(Duration(days: index));
        return activeDays.contains(day);
      }, growable: false);

      return ChildDashboardStats(
        totalPoints: totalPoints,
        level: level,
        streak: streak,
        levelProgress: levelProgress,
        pointsToNextLevel: pointsToNextLevel,
        activitiesThisWeek: activitiesThisWeek,
        learningMinutesThisWeek: (learningMsThisWeek / 60000).round(),
        activeWeekDays: activeWeekDays,
      );
    } catch (e) {
      debugPrint('[ChildDashboardService] fetchStats failed: $e');
      return ChildDashboardStats.empty;
    }
  }

  static Future<List<Map<String, dynamic>>> _fetchCompletedSessions(
    String childId,
  ) async {
    final all = <Map<String, dynamic>>[];
    var from = 0;

    while (true) {
      final response = await supabase
          .from('activity_sessions')
          .select(
            'completed_at, duration_ms, correct_count, points_earned',
          )
          .eq('child_id', childId)
          .not('completed_at', 'is', null)
          .order('completed_at', ascending: false)
          .range(from, from + _pageSize - 1);

      final page = List<Map<String, dynamic>>.from(response);
      all.addAll(page);
      if (page.length < _pageSize) break;
      from += _pageSize;
    }

    return all;
  }

  static int _calculateCurrentStreak(Set<DateTime> activeDays, DateTime today) {
    if (activeDays.isEmpty) return 0;

    final yesterday = today.subtract(const Duration(days: 1));
    DateTime cursor;

    if (activeDays.contains(today)) {
      cursor = today;
    } else if (activeDays.contains(yesterday)) {
      // Not playing yet today should not break yesterday's active streak.
      cursor = yesterday;
    } else {
      return 0;
    }

    var streak = 0;
    while (activeDays.contains(cursor)) {
      streak += 1;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }
}
