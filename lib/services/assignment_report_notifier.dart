// lib/services/assignment_report_notifier.dart
//
// Tells the parent and the teacher when a child completes a teacher's
// assignment, with the full activity report attached so either of them can
// download it as a PDF from the notification.
//
// Assignments live in the `notifications` table, addressed to the child's
// parent (see teacher_assignment_service.dart). The child plays on the
// parent's account, so this runs as the parent: it can read those rows —
// including the assigning teacher's id — and writes one 'assignment_complete'
// notification to the parent and one to that teacher.
//
// A game assignment completes the first time the child finishes that game
// after it was assigned (the same rule the server uses for "done"). A
// file/link assignment completes on "Mark as completed" or on handing in a
// file. Each assignment is only ever reported once.

import 'package:flutter/foundation.dart';

import 'activity_progress_service.dart';
import 'activity_report.dart';
import 'child_service.dart';
import 'supabase_client.dart';

class AssignmentReportNotifier {
  AssignmentReportNotifier._();

  static const type = 'assignment_complete';

  /// Report name → `activities.code`, as used by assignments.
  static const _codes = {
    'Sound Smash': 'sound_smash',
    'Sound Detective': 'sound_detective',
    'Letter Trace': 'letter_trace',
    'Reading Time': 'reading_time',
    'Pattern Detective': 'pattern_detective',
    'Word Vines': 'word_vines',
    'Fill the Blank': 'fill_the_blank',
    'Rhyme Match': 'rhyme_match',
    'Odd One Out': 'odd_one_out',
    'Monster Names': 'monster_names',
    'Beat Your Score': 'beat_your_score',
    'Word Machine': 'word_machine',
    'Sound to Spell': 'sound_to_spell',
    'Star Catcher': 'sight_word_flash',
  };

  /// Called when the child finishes a game. Never throws.
  static Future<void> activityFinished(ActivityReportData data) async {
    final code = _codes[data.activityName];
    final childId = childService.currentChild?['id']?.toString();
    final parentId = supabase.auth.currentUser?.id;
    if (code == null || childId == null || parentId == null) return;

    try {
      final rows = await _assignmentRows(parentId, childId);
      final playedFrom = data.startedAt ?? data.completedAt;
      for (final row in rows) {
        final m = _meta(row);
        if (m['activity_code'] != code) continue;
        final wantedLevel = (m['level_number'] as num?)?.toInt() ?? 1;
        // The teacher picked a level: finishing a different one doesn't count.
        if (data.levelNumber != null && data.levelNumber != wantedLevel) continue;
        final assignedAt = DateTime.tryParse('${row['created_at']}');
        if (assignedAt == null || !assignedAt.isBefore(playedFrom)) continue;
        if (await _alreadyReported(parentId, row['id'].toString())) continue;
        // Finished this game earlier, after it was assigned: that earlier
        // session already completed the assignment.
        if (await _playedBetween(childId, code, assignedAt, playedFrom, wantedLevel)) continue;

        await _send(row, data, parentId);
      }
    } catch (e) {
      debugPrint('[AssignmentReport] could not check assignments: $e');
    }
  }

  /// Called when a file/link assignment is marked done or a file is handed
  /// in. Never throws.
  static Future<void> materialFinished({
    required String assignmentId,
    required String childId,
    String? submissionName,
  }) async {
    final parentId = supabase.auth.currentUser?.id;
    if (parentId == null) return;
    try {
      final row = await supabase
          .from('notifications')
          .select('id, created_at, metadata')
          .eq('id', assignmentId)
          .maybeSingle();
      if (row == null) return;
      if (await _alreadyReported(parentId, assignmentId)) return;
      final m = _meta(row);
      final name = childService.currentChild?['name']?.toString().trim();
      final data = ActivityReportData(
        activityName: m['title']?.toString() ?? 'Assignment',
        childName: (name == null || name.isEmpty)
            ? (m['child_name']?.toString() ?? 'Your child')
            : name,
        scored: false,
        completedAt: DateTime.now(),
      );
      await _send(row, data, parentId, submissionName: submissionName);
    } catch (e) {
      debugPrint('[AssignmentReport] could not report material assignment: $e');
    }
  }

  // ── Internals ─────────────────────────────────────────────────────

  static Map<String, dynamic> _meta(Map row) =>
      row['metadata'] is Map ? Map<String, dynamic>.from(row['metadata'] as Map) : {};

  static Future<List<Map<String, dynamic>>> _assignmentRows(
      String parentId, String childId) async {
    final rows = await supabase
        .from('notifications')
        .select('id, created_at, metadata')
        .eq('type', 'assignment')
        .eq('recipient_id', parentId)
        .eq('metadata->>child_id', childId);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  static Future<bool> _alreadyReported(String parentId, String assignmentId) async {
    final rows = await supabase
        .from('notifications')
        .select('id')
        .eq('type', type)
        .eq('recipient_id', parentId)
        .eq('metadata->>assignment_id', assignmentId)
        .limit(1);
    return (rows as List).isNotEmpty;
  }

  static Future<bool> _playedBetween(
      String childId, String code, DateTime from, DateTime to, int level) async {
    final activityId = await ActivityProgressService.getActivityId(code);
    if (activityId == null) return false;
    final rows = await supabase
        .from('activity_sessions')
        .select('id')
        .eq('child_id', childId)
        .eq('activity_id', activityId)
        .eq('level_number', level)
        .gte('completed_at', from.toUtc().toIso8601String())
        .lt('completed_at', to.toUtc().toIso8601String())
        .limit(1);
    return (rows as List).isNotEmpty;
  }

  static Future<void> _send(
    Map<String, dynamic> row,
    ActivityReportData data,
    String parentId, {
    String? submissionName,
  }) async {
    final m = _meta(row);
    final assignmentId = row['id'].toString();
    final level = (m['level_number'] as num?)?.toInt();
    final title = (m['title']?.toString().trim().isNotEmpty ?? false)
        ? m['title'].toString().trim()
        : level == null
            ? data.activityName
            : '${data.activityName}, Level $level';
    final report = data.withAssignment(ReportAssignment(
      title: title,
      teacherName: m['teacher_name']?.toString(),
      assignedAt: DateTime.tryParse('${row['created_at']}')?.toLocal(),
      dueDate: DateTime.tryParse('${m['due_date']}'),
      submissionName: submissionName,
    ));

    final took = ActivityReportData.formatDuration(report.timeTaken);
    final body = report.scored
        ? 'Score: ${report.percent}% · ${report.band.label} · '
            'finished ${report.dateText}, ${report.timeText}'
            '${report.timeTaken == null ? '' : ' · took $took'}'
        : 'Finished ${report.dateText}, ${report.timeText}'
            '${report.timeTaken == null ? '' : ' · took $took'}';
    final payload = {
      'type': type,
      'title': '${report.childName} completed "$title"',
      'body': body,
      'is_read': false,
      'metadata': {
        'assignment_id': assignmentId,
        'child_id': m['child_id'],
        'child_name': report.childName,
        'activity_code': m['activity_code'],
        if (report.sessionId != null) 'session_id': report.sessionId,
        if (report.scored) 'score': report.percent,
        'report': report.toJson(),
      },
    };

    try {
      await supabase.from('notifications').insert({...payload, 'recipient_id': parentId});
    } catch (e) {
      debugPrint('[AssignmentReport] parent notification failed: $e');
    }
    final teacherId = m['teacher_id']?.toString();
    if (teacherId != null && teacherId.isNotEmpty && teacherId != parentId) {
      try {
        await supabase.from('notifications').insert({...payload, 'recipient_id': teacherId});
      } catch (e) {
        debugPrint('[AssignmentReport] teacher notification failed: $e');
      }
    }
  }
}
