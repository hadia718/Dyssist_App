import 'package:flutter/foundation.dart';
import 'supabase_client.dart';

class ActivityReportItem {
  final String activityId;
  final String name;
  final String code;
  final String status; // complete | in-progress | incomplete
  final DateTime? lastStartedAt;
  final DateTime? lastCompletedAt;
  final int durationMs;
  final int points;
  final int progress;
  final int sessions;

  /// The most recent finished session, for downloading its report.
  final String? lastSessionId;

  const ActivityReportItem({
    required this.activityId,
    required this.name,
    required this.code,
    required this.status,
    required this.lastStartedAt,
    required this.lastCompletedAt,
    required this.durationMs,
    required this.points,
    required this.progress,
    required this.sessions,
    this.lastSessionId,
  });
}

class ActivityReportSummary {
  final List<ActivityReportItem> items;
  final int total;
  final int complete;
  final int inProgress;
  final int incomplete;
  final int totalPoints;

  const ActivityReportSummary({
    required this.items,
    required this.total,
    required this.complete,
    required this.inProgress,
    required this.incomplete,
    required this.totalPoints,
  });

  static const empty = ActivityReportSummary(
    items: [], total: 0, complete: 0, inProgress: 0, incomplete: 0, totalPoints: 0,
  );
}

class ActivityReportService {
  ActivityReportService._();

  static Future<ActivityReportSummary> fetch(String childId) async {
    if (childId.isEmpty) return ActivityReportSummary.empty;
    try {
      final results = await Future.wait<dynamic>([
        supabase.from('activities').select('id, code, name'),
        supabase
            .from('activity_sessions')
            .select('id, activity_id, started_at, completed_at, duration_ms, points_earned, correct_count, total_rounds, accuracy_percent')
            .eq('child_id', childId)
            .order('started_at', ascending: false),
      ]);

      final activities = List<Map<String, dynamic>>.from(results[0]);
      final sessions = List<Map<String, dynamic>>.from(results[1]);
      final byActivity = <String, List<Map<String, dynamic>>>{};
      for (final s in sessions) {
        final id = s['activity_id']?.toString();
        if (id == null) continue;
        byActivity.putIfAbsent(id, () => []).add(s);
      }

      final items = <ActivityReportItem>[];
      var totalPoints = 0;
      for (final a in activities) {
        final id = a['id']?.toString() ?? '';
        final rows = byActivity[id] ?? const <Map<String, dynamic>>[];
        DateTime? lastStarted;
        DateTime? lastCompleted;
        String? lastSessionId;
        var duration = 0;
        var points = 0;
        var completedSessions = 0;
        var hasOpenSession = false;
        var bestProgress = 0;

        for (final s in rows) {
          final started = DateTime.tryParse(s['started_at']?.toString() ?? '')?.toLocal();
          final completed = DateTime.tryParse(s['completed_at']?.toString() ?? '')?.toLocal();
          if (started != null && (lastStarted == null || started.isAfter(lastStarted))) lastStarted = started;
          if (completed != null && (lastCompleted == null || completed.isAfter(lastCompleted))) {
            lastCompleted = completed;
            lastSessionId = s['id']?.toString();
          }
          if (completed == null) hasOpenSession = true;
          if (completed != null) {
            completedSessions++;
            duration += (s['duration_ms'] as num?)?.toInt() ?? 0;
            final stored = (s['points_earned'] as num?)?.toInt() ?? 0;
            final fallback = ((s['correct_count'] as num?)?.toInt() ?? 0) * 10;
            points += stored > 0 ? stored : fallback;
            final accuracy = (s['accuracy_percent'] as num?)?.round();
            final correct = (s['correct_count'] as num?)?.toInt() ?? 0;
            final rounds = (s['total_rounds'] as num?)?.toInt() ?? 0;
            final progress = accuracy ?? (rounds > 0 ? ((correct / rounds) * 100).round() : 100);
            if (progress > bestProgress) bestProgress = progress;
          }
        }

        final status = completedSessions > 0
            ? 'complete'
            : hasOpenSession
                ? 'in-progress'
                : 'incomplete';
        totalPoints += points;
        items.add(ActivityReportItem(
          activityId: id,
          name: a['name']?.toString() ?? a['code']?.toString() ?? 'Activity',
          code: a['code']?.toString() ?? '',
          status: status,
          lastStartedAt: lastStarted,
          lastCompletedAt: lastCompleted,
          durationMs: duration,
          points: points,
          progress: status == 'complete' ? 100 : bestProgress,
          sessions: rows.length,
          lastSessionId: lastSessionId,
        ));
      }

      // Started/completed activities first, then untouched ones.
      items.sort((a, b) {
        final da = a.lastStartedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final db = b.lastStartedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return db.compareTo(da);
      });

      return ActivityReportSummary(
        items: items,
        total: items.length,
        complete: items.where((e) => e.status == 'complete').length,
        inProgress: items.where((e) => e.status == 'in-progress').length,
        incomplete: items.where((e) => e.status == 'incomplete').length,
        totalPoints: totalPoints,
      );
    } catch (e) {
      debugPrint('[ActivityReportService] fetch failed: $e');
      return ActivityReportSummary.empty;
    }
  }
}
