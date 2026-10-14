// lib/services/parent_dashboard_service.dart

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import 'achievement_service.dart';
import 'auth_service.dart';
import 'child_service.dart';
import 'notification_service.dart';
import 'supabase_client.dart';

class ParentChartPoint {
  final String label;
  final double performance;
  final double practiceMinutes;

  const ParentChartPoint({
    required this.label,
    required this.performance,
    required this.practiceMinutes,
  });
}

class ParentActivityTime {
  final String name;
  final double hours;
  final double totalHours;

  const ParentActivityTime({
    required this.name,
    required this.hours,
    required this.totalHours,
  });
}

class ParentAchievementSummary {
  final String name;
  final String emoji;
  final DateTime earnedAt;

  const ParentAchievementSummary({
    required this.name,
    required this.emoji,
    required this.earnedAt,
  });

  String get relativeDate {
    final diff = DateTime.now().difference(earnedAt);
    if (diff.inDays == 0) return 'Today';
    if (diff.inDays == 1) return 'Yesterday';
    if (diff.inDays < 7) return '${diff.inDays} days ago';
    return DateFormat('MMM d').format(earnedAt);
  }
}

class ParentMilestone {
  final String title;
  final String detail;
  final double progress;

  const ParentMilestone({
    required this.title,
    required this.detail,
    required this.progress,
  });
}

class ParentDashboardOverview {
  final List<ParentChartPoint> chart;
  final List<ParentActivityTime> activityTimes;
  final List<String> strengths;
  final List<String> needsAttention;
  final List<ParentAchievementSummary> achievements;
  final ParentMilestone milestone;
  final int unreadNotifications;
  final double totalHours;

  const ParentDashboardOverview({
    required this.chart,
    required this.activityTimes,
    required this.strengths,
    required this.needsAttention,
    required this.achievements,
    required this.milestone,
    required this.unreadNotifications,
    required this.totalHours,
  });
}

class ParentDashboardService {
  ParentDashboardService._();

  /// Uses the already-selected child when possible. After a browser refresh,
  /// restores a real child belonging to the signed-in parent and puts it back
  /// into ChildService so every parent screen shares the same selection.
  static Future<Map<String, dynamic>?> resolveChild() async {
    final user = authService.currentUser;
    if (user == null) return null;

    final current = childService.currentChild;
    if (current != null && current['parent_id']?.toString() == user.id) {
      await childService.refreshCurrentChild();
      return childService.currentChild;
    }

    final row = await supabase
        .from('children')
        .select()
        .eq('parent_id', user.id)
        .order('created_at', ascending: true)
        .limit(1)
        .maybeSingle();

    if (row == null) return null;
    final child = Map<String, dynamic>.from(row);
    childService.setCurrentChild(child);
    return child;
  }

  /// Calendar window used by the existing Week/Month/Year controls.
  /// Week 01 = days 1-7, Week 02 = 8-14, etc.; All Weeks = whole month.
  static ({DateTime start, DateTime end}) period({
    required int year,
    required int month,
    required String week,
  }) {
    final monthStart = DateTime(year, month, 1);
    final nextMonth = month == 12
        ? DateTime(year + 1, 1, 1)
        : DateTime(year, month + 1, 1);

    if (week == 'All Weeks') {
      return (start: monthStart, end: nextMonth);
    }

    final n = int.tryParse(RegExp(r'\d+').firstMatch(week)?.group(0) ?? '') ?? 1;
    final startDay = ((n - 1) * 7) + 1;
    var start = DateTime(year, month, startDay);
    if (!start.isBefore(nextMonth)) start = monthStart;
    var end = start.add(const Duration(days: 7));
    if (end.isAfter(nextMonth)) end = nextMonth;
    return (start: start, end: end);
  }

  static Future<ParentDashboardOverview> fetch({
    required String childId,
    required DateTime start,
    required DateTime end,
  }) async {
    if (childId.isEmpty) return _empty();

    try {
      final results = await Future.wait<dynamic>([
        _sessions(childId, start, end),
        _skillState(childId),
        _achievements(childId),
        NotificationService.unreadCount(),
      ]);

      final sessions = results[0] as List<Map<String, dynamic>>;
      final skillState = results[1] as List<Map<String, dynamic>>;
      final achievements = results[2] as List<ParentAchievementSummary>;
      final unread = results[3] as int;

      final chart = _chartFor(sessions, start, end);
      final activityTimes = _activityTimesFor(sessions);
      final totalHours = sessions.fold<double>(
            0,
            (sum, row) => sum + ((row['duration_ms'] as num?)?.toDouble() ?? 0),
          ) /
          3600000;

      final strengths = _strengths(skillState);
      final needs = _needs(skillState);
      final milestone = await _nextMilestone(childId, achievements);

      return ParentDashboardOverview(
        chart: chart,
        activityTimes: activityTimes,
        strengths: strengths,
        needsAttention: needs,
        achievements: achievements,
        milestone: milestone,
        unreadNotifications: unread,
        totalHours: totalHours,
      );
    } catch (e) {
      debugPrint('[ParentDashboardService] fetch failed: $e');
      return _empty();
    }
  }

  static Future<List<Map<String, dynamic>>> _sessions(
    String childId,
    DateTime start,
    DateTime end,
  ) async {
    final rows = await supabase
        .from('activity_sessions')
        .select('completed_at, duration_ms, accuracy_percent, score, correct_count, total_rounds, activities(code, name)')
        .eq('child_id', childId)
        .not('completed_at', 'is', null)
        .gte('completed_at', start.toUtc().toIso8601String())
        .lt('completed_at', end.toUtc().toIso8601String())
        .order('completed_at');
    return List<Map<String, dynamic>>.from(rows);
  }

  static Future<List<Map<String, dynamic>>> _skillState(String childId) async {
    try {
      final rows = await supabase
          .from('child_skill_state')
          .select('skill_tag, mastery_score, confidence, band, priority_score, attempts_counted')
          .eq('child_id', childId);
      return List<Map<String, dynamic>>.from(rows);
    } catch (_) {
      return const [];
    }
  }

  static Future<List<ParentAchievementSummary>> _achievements(String childId) async {
    await AchievementService.evaluateAndSync(childId);
    final earned = await AchievementService.fetchEarned(childId);
    return [
      for (final a in earned.take(5))
        ParentAchievementSummary(
          name: a.definition.name,
          emoji: a.definition.emoji,
          earnedAt: a.earnedAt,
        ),
    ];
  }

  static List<ParentChartPoint> _chartFor(
    List<Map<String, dynamic>> sessions,
    DateTime start,
    DateTime end,
  ) {
    final days = end.difference(start).inDays.clamp(1, 31);
    final count = days > 7 ? 7 : days;

    // For a whole month, show the latest seven calendar days in the selected
    // period so the existing chart stays readable instead of squeezing 30 labels.
    final first = days > 7 ? end.subtract(const Duration(days: 7)) : start;

    return List.generate(count, (i) {
      final day = DateTime(first.year, first.month, first.day).add(Duration(days: i));
      final next = day.add(const Duration(days: 1));
      final rows = sessions.where((r) {
        final dt = DateTime.tryParse(r['completed_at']?.toString() ?? '')?.toLocal();
        return dt != null && !dt.isBefore(day) && dt.isBefore(next);
      }).toList();

      double performance = 0;
      double minutes = 0;
      if (rows.isNotEmpty) {
        final scores = <double>[];
        for (final row in rows) {
          var accuracy = (row['accuracy_percent'] as num?)?.toDouble();
          if (accuracy == null) {
            final total = (row['total_rounds'] as num?)?.toDouble() ?? 0;
            final correct = (row['correct_count'] as num?)?.toDouble() ?? 0;
            accuracy = total > 0 ? (correct / total) * 100 : (row['score'] as num?)?.toDouble();
          }
          if (accuracy != null) scores.add(accuracy.clamp(0, 100).toDouble());
          minutes += ((row['duration_ms'] as num?)?.toDouble() ?? 0) / 60000;
        }
        if (scores.isNotEmpty) {
          performance = scores.reduce((a, b) => a + b) / scores.length;
        }
      }

      return ParentChartPoint(
        label: DateFormat('EEE').format(day),
        performance: performance,
        practiceMinutes: minutes.clamp(0, 100).toDouble(),
      );
    });
  }

  static List<ParentActivityTime> _activityTimesFor(List<Map<String, dynamic>> sessions) {
    final grouped = <String, double>{};

    for (final row in sessions) {
      final activity = row['activities'];
      final code = activity is Map ? activity['code']?.toString() ?? '' : '';
      final label = switch (code) {
        'letter_trace' => 'Writing Practice',
        'sound_smash' || 'sound_detective' || 'rhyme_match' || 'odd_one_out' => 'Phonics & Sound Games',
        _ => 'Reading & Word Games',
      };
      grouped[label] = (grouped[label] ?? 0) +
          (((row['duration_ms'] as num?)?.toDouble() ?? 0) / 3600000);
    }

    final total = grouped.values.fold<double>(0, (a, b) => a + b);
    return [
      for (final e in grouped.entries)
        ParentActivityTime(name: e.key, hours: e.value, totalHours: total),
    ]..sort((a, b) => b.hours.compareTo(a.hours));
  }

  static String _skillName(String raw) {
    return raw
        .replaceAll(RegExp(r'^[a-z]+_'), '')
        .split('_')
        .where((e) => e.isNotEmpty)
        .map((e) => '${e[0].toUpperCase()}${e.substring(1)}')
        .join(' ');
  }

  static List<String> _strengths(List<Map<String, dynamic>> rows) {
    final usable = rows.where((r) => ((r['attempts_counted'] as num?)?.toInt() ?? 0) > 0).toList();
    usable.sort((a, b) =>
        ((b['mastery_score'] as num?)?.toDouble() ?? -1)
            .compareTo((a['mastery_score'] as num?)?.toDouble() ?? -1));
    return [
      for (final r in usable.take(2))
        '${_skillName(r['skill_tag']?.toString() ?? 'Skill')}: ${(r['mastery_score'] as num?)?.toInt() ?? 0}% mastery',
    ];
  }

  static List<String> _needs(List<Map<String, dynamic>> rows) {
    final usable = rows.where((r) => ((r['attempts_counted'] as num?)?.toInt() ?? 0) > 0).toList();
    usable.sort((a, b) =>
        ((b['priority_score'] as num?)?.toDouble() ?? 0)
            .compareTo((a['priority_score'] as num?)?.toDouble() ?? 0));
    return [
      for (final r in usable.take(2))
        '${_skillName(r['skill_tag']?.toString() ?? 'Skill')}: ${(r['mastery_score'] as num?)?.toInt() ?? 0}% mastery',
    ];
  }

  static Future<ParentMilestone> _nextMilestone(
    String childId,
    List<ParentAchievementSummary> earned,
  ) async {
    final earnedCodesRows = await supabase
        .from('child_achievements')
        .select('achievement_code')
        .eq('child_id', childId);
    final earnedCodes = {
      for (final r in List<Map<String, dynamic>>.from(earnedCodesRows))
        r['achievement_code']?.toString() ?? '',
    };

    // First Steps is the natural first milestone and is already earned for any
    // child with a completed session. Prefer the next concrete badge rule.
    if (!earnedCodes.contains('reading_star')) {
      final rows = await supabase
          .from('activity_sessions')
          .select('id, activities!inner(code)')
          .eq('child_id', childId)
          .eq('activities.code', 'reading_time')
          .not('completed_at', 'is', null);
      final count = List<dynamic>.from(rows).length;
      return ParentMilestone(
        title: 'Reading Star',
        detail: '$count/10 Reading Time sessions completed',
        progress: (count / 10).clamp(0, 1).toDouble(),
      );
    }

    if (!earnedCodes.contains('word_wizard')) {
      final rows = await supabase
          .from('activity_attempts')
          .select('id, activity_sessions!inner(child_id)')
          .eq('activity_sessions.child_id', childId)
          .eq('was_correct', true)
          .not('target_text', 'is', null)
          .limit(50);
      final count = List<dynamic>.from(rows).length;
      return ParentMilestone(
        title: 'Word Wizard',
        detail: '$count/50 word items answered correctly',
        progress: (count / 50).clamp(0, 1).toDouble(),
      );
    }

    return const ParentMilestone(
      title: 'Keep Growing',
      detail: 'Continue practising to unlock more achievements',
      progress: 1,
    );
  }

  static ParentDashboardOverview _empty() => const ParentDashboardOverview(
        chart: [],
        activityTimes: [],
        strengths: [],
        needsAttention: [],
        achievements: [],
        milestone: ParentMilestone(
          title: 'Start Learning',
          detail: 'Complete activities to begin progress tracking',
          progress: 0,
        ),
        unreadNotifications: 0,
        totalHours: 0,
      );
}
