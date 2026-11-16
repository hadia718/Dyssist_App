// lib/services/teacher_assignment_service.dart
//
// Teacher-assigned games, the first source for a child's Today's Challenge.
// With nothing pending from a teacher, the challenge falls back to the
// Recommendation Engine (see child_dashboard_screen.dart).
//
// No table of its own: the backend (ran_api/assignments.py) stores each
// assignment in the existing `notifications` table, addressed to the
// child's parent, so the parent is notified too. Teacher calls send the
// signed-in user's access token; the server checks the teacher role.
//
// A game assignment is "done" once the child has a completed session of that
// game after it was assigned — worked out on the server from
// activity_sessions rather than stored, so it matches what was played.
// A file/link assignment with no game is done once the child taps
// "Mark as completed" ([TeacherAssignmentService.markDone]). One that asks
// for a submission is done once the child uploads their work
// ([TeacherAssignmentService.submit]); the teacher can then open it.

import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' as http;
// AFTER
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../config/app_config.dart';
import 'assignment_report_notifier.dart';
import 'recommendation_api_service.dart' show activityDisplayName;
import 'supabase_client.dart';

class TeacherAssignment {
  final String id;
  final String childId;
  final String activityCode;
  final int levelNumber;
  final String? note;
  final DateTime? dueDate;
  final DateTime createdAt;
  final String? childName;
  final bool isDone;
  final String? title;
  final String? link;
  final int? points;
  final String? fileUrl;
  final String? fileName;

  /// The teacher asked the child to hand in a file.
  final bool requiresSubmission;
  final String? submissionUrl;
  final String? submissionName;
  final DateTime? submittedAt;
  final DateTime? completedAt;
  final String? teacherName;

  const TeacherAssignment({
    required this.id,
    required this.childId,
    required this.activityCode,
    this.levelNumber = 1,
    this.note,
    this.dueDate,
    required this.createdAt,
    this.childName,
    this.isDone = false,
    this.title,
    this.link,
    this.points,
    this.fileUrl,
    this.fileName,
    this.requiresSubmission = false,
    this.submissionUrl,
    this.submissionName,
    this.submittedAt,
    this.completedAt,
    this.teacherName,
  });

  factory TeacherAssignment.fromJson(Map<String, dynamic> j) {
    final note = (j['note'] as String?)?.trim();
    final title = (j['title'] as String?)?.trim();
    final link = (j['link'] as String?)?.trim();
    return TeacherAssignment(
      id: j['id'].toString(),
      childId: j['child_id']?.toString() ?? '',
      activityCode: j['activity_code']?.toString() ?? '',
      levelNumber: (j['level_number'] as num?)?.toInt() ?? 1,
      note: note == null || note.isEmpty ? null : note,
      dueDate: DateTime.tryParse(j['due_date']?.toString() ?? ''),
      createdAt:
          DateTime.tryParse(j['created_at']?.toString() ?? '') ?? DateTime.now(),
      childName: j['child_name']?.toString(),
      isDone: j['is_done'] == true,
      title: title == null || title.isEmpty ? null : title,
      link: link == null || link.isEmpty ? null : link,
      points: (j['points'] as num?)?.toInt(),
      fileUrl: j['file_url']?.toString(),
      fileName: j['file_name']?.toString(),
      requiresSubmission: j['requires_submission'] == true,
      submissionUrl: j['submission_url']?.toString(),
      submissionName: j['submission_name']?.toString(),
      submittedAt: DateTime.tryParse(j['submitted_at']?.toString() ?? ''),
      completedAt: DateTime.tryParse(j['completed_at']?.toString() ?? ''),
      teacherName: j['teacher_name']?.toString(),
    );
  }

  /// Only a file and/or link to work through, no game to play.
  bool get isMaterialOnly => activityCode.isEmpty;

  String get activityName => activityDisplayName(activityCode);

  /// "Sound Smash, Level 2", or what to open for a file/link assignment.
  String get activityLabel {
    if (!isMaterialOnly) return '$activityName, Level $levelNumber';
    if (fileUrl != null) return fileName ?? 'File';
    if (link != null) return 'Link';
    return 'Hand in your work';
  }

  /// The teacher's title if they gave one, else the game and level.
  String get displayTitle => title ?? activityLabel;

  /// Past its due date (end of that day) and still not done.
  bool get isOverdue {
    final d = dueDate;
    if (isDone || d == null) return false;
    final endOfDay = DateTime(d.year, d.month, d.day, 23, 59, 59);
    return DateTime.now().isAfter(endOfDay);
  }
}

/// One finished game, for a student's Recent Activity.
class RecentActivity {
  final String activityName;
  final int? accuracy;
  final DateTime completedAt;

  /// `activity_sessions.id`, for downloading this game's report. Null from
  /// an older API that didn't send it.
  final String? sessionId;

  const RecentActivity({
    required this.activityName,
    this.accuracy,
    required this.completedAt,
    this.sessionId,
  });

  factory RecentActivity.fromJson(Map<String, dynamic> j) => RecentActivity(
        activityName: j['activity_name']?.toString() ?? 'Game',
        accuracy: (j['accuracy'] as num?)?.round(),
        completedAt:
            DateTime.tryParse(j['completed_at']?.toString() ?? '') ?? DateTime.now(),
        sessionId: j['session_id']?.toString(),
      );
}

/// One child's average accuracy per subject, from completed games.
/// A subject the child hasn't played is null.
class StudentSkills {
  static const List<String> subjects = ['Phonics', 'Reading', 'Spelling', 'Writing'];

  final String id;
  final String name;
  final int? age;
  final int? grade;
  final Map<String, int?> skills;
  final int? overall;
  final int gamesPlayed;
  final DateTime? lastActive;

  const StudentSkills({
    required this.id,
    required this.name,
    this.age,
    this.grade,
    required this.skills,
    this.overall,
    this.gamesPlayed = 0,
    this.lastActive,
  });

  factory StudentSkills.fromJson(Map<String, dynamic> j) {
    final raw = (j['skills'] as Map?) ?? const {};
    return StudentSkills(
      id: j['id'].toString(),
      name: j['name']?.toString() ?? 'Student',
      age: (j['age'] as num?)?.toInt(),
      grade: int.tryParse(j['grade']?.toString() ?? ''),
      skills: {for (final s in subjects) s: (raw[s] as num?)?.toInt()},
      overall: (j['overall'] as num?)?.toInt(),
      gamesPlayed: (j['games_played'] as num?)?.toInt() ?? 0,
      lastActive: DateTime.tryParse(j['last_active']?.toString() ?? ''),
    );
  }
}

/// Class-wide numbers for the teacher's Analytics tab. Nulls mean
/// "nothing played yet", not zero.
class ClassAnalytics {
  final int totalStudents;
  final int? classAverage;
  final int scoredStudents;
  final int gamesStarted;
  final int gamesFinished;
  final int? completionRate;
  final int activeThisWeek;
  final int minutesThisWeek;

  /// Last 4 weeks, oldest first: subject -> average accuracy or null.
  final List<Map<String, int?>> weekly;

  const ClassAnalytics({
    required this.totalStudents,
    this.classAverage,
    this.scoredStudents = 0,
    this.gamesStarted = 0,
    this.gamesFinished = 0,
    this.completionRate,
    this.activeThisWeek = 0,
    this.minutesThisWeek = 0,
    this.weekly = const [],
  });

  factory ClassAnalytics.fromJson(Map<String, dynamic> j) {
    int? n(Object? v) => (v as num?)?.toInt();
    return ClassAnalytics(
      totalStudents: n(j['total_students']) ?? 0,
      classAverage: n(j['class_average']),
      scoredStudents: n(j['scored_students']) ?? 0,
      gamesStarted: n(j['games_started']) ?? 0,
      gamesFinished: n(j['games_finished']) ?? 0,
      completionRate: n(j['completion_rate']),
      activeThisWeek: n(j['active_this_week']) ?? 0,
      minutesThisWeek: n(j['minutes_this_week']) ?? 0,
      weekly: [
        for (final w in (j['weekly'] as List? ?? const []))
          {for (final s in StudentSkills.subjects) s: n((w as Map)[s])},
      ],
    );
  }
}

class TeacherAssignmentService {
  TeacherAssignmentService._();

  static const Duration _timeout = Duration(seconds: 30);

  /// Games a teacher can assign, in the order the picker shows them.
  static const List<String> assignableActivities = [
    'sound_smash',
    'sound_detective',
    'rhyme_match',
    'sound_to_spell',
    'sight_word_flash',
    'monster_names',
    'pattern_detective',
    'word_machine',
    'word_vines',
    'fill_the_blank',
    'odd_one_out',
    'letter_trace',
    'beat_your_score',
    'reading_time',
  ];

  static Uri _uri(String path) => Uri.parse('${AppConfig.apiBaseUrl}$path');

  static Map<String, String> get _authHeaders => {
        'Content-Type': 'application/json',
        'Authorization':
            'Bearer ${supabase.auth.currentSession?.accessToken ?? ''}',
      };

  /// Pulls the server's message out of an error response.
  static String _detail(http.Response r) {
    try {
      return (jsonDecode(r.body) as Map)['detail']?.toString() ??
          'Server returned ${r.statusCode}';
    } catch (_) {
      return 'Server returned ${r.statusCode}';
    }
  }

 // AFTER
  /// Children linked to the signed-in teacher (accepted links only), from the
  /// get_my_students() database function. Throws on failure, so a teacher
  /// never briefly sees children they are not linked to.
  static Future<Set<String>> linkedChildIds() async {
    final rows = await supabase.rpc('get_my_students');
    return {for (final r in (rows as List)) (r as Map)['child_id'].toString()};
  }

  /// The teacher's linked children, for the picker.
  /// Throws with a readable message on failure, so the picker can say why
  /// it is empty.
  static Future<List<Map<String, dynamic>>> allChildren() async {
    final r = await http
        .get(_uri('/assignments/children'), headers: _authHeaders)
        .timeout(_timeout);
    if (r.statusCode != 200) {
      debugPrint('[TeacherAssignments] children: ${_detail(r)}');
      throw Exception(_detail(r));
    }// AFTER
    final linked = await linkedChildIds();
    return List<Map<String, dynamic>>.from(jsonDecode(r.body) as List)
        .where((c) => linked.contains(c['id'].toString()))
        .toList();
  }

  /// Uploads a teacher's attachment; returns (url, name). Throws with a
  /// readable message on failure.
  static Future<({String url, String name})> uploadFile(
      String filename, List<int> bytes) async {
    final req = http.MultipartRequest('POST', _uri('/assignments/upload'))
      ..headers['Authorization'] = _authHeaders['Authorization']!
      ..files.add(http.MultipartFile.fromBytes('file', bytes, filename: filename));
    final r = await http.Response.fromStream(
        await req.send().timeout(const Duration(seconds: 90)));
    if (r.statusCode != 200) throw Exception(_detail(r));
    final j = jsonDecode(r.body) as Map<String, dynamic>;
    return (url: j['url'].toString(), name: j['name']?.toString() ?? filename);
  }

  /// One assignment per child. Throws with a readable message on failure.
  static Future<void> create({
    required List<String> childIds,
    String? activityCode,
    required int levelNumber,
    String? note,
    DateTime? dueDate,
    String? title,
    String? link,
    int? points,
    String? fileUrl,
    String? fileName,
    bool requiresSubmission = false,
  }) async {
    final r = await http
        .post(
          _uri('/assignments'),
          headers: _authHeaders,
          body: jsonEncode({
            'child_ids': childIds,
            'activity_code': activityCode,
            'level_number': levelNumber,
            'note': note,
            'due_date': dueDate?.toIso8601String().substring(0, 10),
            'title': title,
            'link': link,
            'points': points,
            'file_url': fileUrl,
            'file_name': fileName,
            'requires_submission': requiresSubmission,
          }),
        )
        .timeout(_timeout);
    if (r.statusCode != 200) throw Exception(_detail(r));
  }

  /// Oldest not-yet-played assignment first, so a child works through a
  /// teacher's list in the order it was set. Empty on any failure, which
  /// sends the challenge to the Recommendation Engine instead of an error.
  static Future<List<TeacherAssignment>> pendingForChild(String childId) async {
    if (childId.isEmpty) return const [];
    try {
      final r = await http
          .get(_uri('/assignments/child/$childId'), headers: _authHeaders)
          .timeout(_timeout);
      if (r.statusCode == 200) {
        return [
          for (final j in jsonDecode(r.body) as List)
            TeacherAssignment.fromJson(j as Map<String, dynamic>),
        ]
            .where((a) =>
                !a.isMaterialOnly || a.fileUrl != null || a.link != null || a.requiresSubmission)
            .toList();
      }
      debugPrint('[TeacherAssignments] pending: ${_detail(r)}');
    } catch (e) {
      debugPrint('[TeacherAssignments] pending load failed: $e');
    }
    return const [];
  }

  /// Every assignment for a child, pending AND done, newest first. This
  /// is the parent's tracker. Throws a readable message on failure so the
  /// screen can show an error instead of looking empty.
  static Future<List<TeacherAssignment>> allForChild(String childId) async {
    final r = await http
        .get(_uri('/assignments/parent/$childId'), headers: _authHeaders)
        .timeout(_timeout);
    if (r.statusCode != 200) {
      debugPrint('[TeacherAssignments] parent list: ${_detail(r)}');
      throw Exception(_detail(r));
    }
    return [
      for (final j in jsonDecode(r.body) as List)
        TeacherAssignment.fromJson(j as Map<String, dynamic>),
    ];
  }

  /// One assignment by id (a notification's id), for deep links. Null if
  /// it was deleted or the caller may not see it.
  static Future<TeacherAssignment?> byId(String assignmentId) async {
    try {
      final r = await http
          .get(_uri('/assignments/detail/$assignmentId'), headers: _authHeaders)
          .timeout(_timeout);
      if (r.statusCode == 200) {
        return TeacherAssignment.fromJson(jsonDecode(r.body) as Map<String, dynamic>);
      }
      debugPrint('[TeacherAssignments] detail: ${_detail(r)}');
    } catch (e) {
      debugPrint('[TeacherAssignments] detail failed: $e');
    }
    return null;
  }

  /// The child's "Mark as completed" for a file/link assignment.
  static Future<void> markDone(String assignmentId, String childId) async {
    final r = await http
        .post(
          _uri('/assignments/$assignmentId/complete'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'child_id': childId}),
        )
        .timeout(_timeout);
    if (r.statusCode != 200) throw Exception(_detail(r));
    // Tell the parent and teacher, with the report attached.
    await AssignmentReportNotifier.materialFinished(
        assignmentId: assignmentId, childId: childId);
  }

  /// The child hands in a file; the assignment then counts as done.
  static Future<void> submit(
      String assignmentId, String childId, String filename, List<int> bytes) async {
    final req = http.MultipartRequest('POST', _uri('/assignments/$assignmentId/submit'))
      ..fields['child_id'] = childId
      ..files.add(http.MultipartFile.fromBytes('file', bytes, filename: filename));
    final r = await http.Response.fromStream(
        await req.send().timeout(const Duration(seconds: 90)));
    if (r.statusCode != 200) throw Exception(_detail(r));
    await AssignmentReportNotifier.materialFinished(
        assignmentId: assignmentId, childId: childId, submissionName: filename);
  }

  /// The teacher's own assignments, newest first, with done/not done.
  static Future<List<TeacherAssignment>> mine() async {
    try {
      final r = await http
          .get(_uri('/assignments/mine'), headers: _authHeaders)
          .timeout(_timeout);
      if (r.statusCode == 200) {
        return [
          for (final j in jsonDecode(r.body) as List)
            TeacherAssignment.fromJson(j as Map<String, dynamic>),
        ];
      }
      debugPrint('[TeacherAssignments] mine: ${_detail(r)}');
    } catch (e) {
      debugPrint('[TeacherAssignments] teacher list failed: $e');
    }
    return const [];
  }

  /// Every child with their per-subject scores, for the teacher's Class
  /// Skill Spread chart and Student Details.
  static Future<List<StudentSkills>> classSkills() async {
    try {
      final r = await http
          .get(_uri('/teacher/class-skills'), headers: _authHeaders)
          .timeout(_timeout);
    // AFTER
      if (r.statusCode == 200) {
        final linked = await linkedChildIds();
        return [
          for (final j in jsonDecode(r.body) as List)
            StudentSkills.fromJson(j as Map<String, dynamic>),
        ].where((s) => linked.contains(s.id)).toList();
      }
      debugPrint('[TeacherAssignments] class skills: ${_detail(r)}');
    } catch (e) {
      debugPrint('[TeacherAssignments] class skills failed: $e');
    }
    return const [];
  }

  /// A child's latest finished games, newest first. Empty on any failure.
  static Future<List<RecentActivity>> recentActivity(String childId) async {
    try {
      final r = await http
          .get(_uri('/teacher/student/$childId/recent'), headers: _authHeaders)
          .timeout(_timeout);
      if (r.statusCode == 200) {
        return [
          for (final j in jsonDecode(r.body) as List)
            RecentActivity.fromJson(j as Map<String, dynamic>),
        ];
      }
      debugPrint('[TeacherAssignments] recent activity: ${_detail(r)}');
    } catch (e) {
      debugPrint('[TeacherAssignments] recent activity failed: $e');
    }
    return const [];
  }

  /// The same list as [recentActivity], for the child's own parent as well
  /// as a linked teacher. Null when the server could not be reached, so the
  /// caller can fall back to its own read.
  static Future<List<RecentActivity>?> childRecentActivity(String childId, {int limit = 5}) async {
    try {
      final r = await http
          .get(_uri('/child/$childId/recent?limit=$limit'), headers: _authHeaders)
          .timeout(_timeout);
      if (r.statusCode == 200) {
        return [
          for (final j in jsonDecode(r.body) as List)
            RecentActivity.fromJson(j as Map<String, dynamic>),
        ];
      }
      debugPrint('[TeacherAssignments] child recent activity: ${_detail(r)}');
    } catch (e) {
      debugPrint('[TeacherAssignments] child recent activity failed: $e');
    }
    return null;
  }

  /// Every finished assessment of a child, newest first, read by the server
  /// (the tables only let the parent read them directly). Same row shape as
  /// DashboardDataService.getChildActivityHistory's assessment rows. Null
  /// when the server could not be reached.
  static Future<List<Map<String, dynamic>>?> childAssessments(String childId, {int limit = 1000}) async {
    try {
      final r = await http
          .get(_uri('/child/$childId/assessments?limit=$limit'), headers: _authHeaders)
          .timeout(_timeout);
      if (r.statusCode == 200) {
        return [
          for (final j in jsonDecode(r.body) as List) Map<String, dynamic>.from(j as Map),
        ];
      }
      debugPrint('[TeacherAssignments] child assessments: ${_detail(r)}');
    } catch (e) {
      debugPrint('[TeacherAssignments] child assessments failed: $e');
    }
    return null;
  }

  /// One finished game session with its answers, for the teacher's report
  /// download: `{session, attempts, child_name}`. Null on any failure.
  static Future<Map<String, dynamic>?> sessionReport(String sessionId) async {
    try {
      final r = await http
          .get(_uri('/teacher/session/$sessionId/report'), headers: _authHeaders)
          .timeout(_timeout);
      if (r.statusCode == 200) {
        return Map<String, dynamic>.from(jsonDecode(r.body) as Map);
      }
      debugPrint('[TeacherAssignments] session report: ${_detail(r)}');
    } catch (e) {
      debugPrint('[TeacherAssignments] session report failed: $e');
    }
    return null;
  }
  /// The same as [sessionReport], for the child's own parent as well as a
  /// linked teacher: `{session, attempts, child_name}`. Null on any failure.
  static Future<Map<String, dynamic>?> childSessionReport(String sessionId) async {
    try {
      final r = await http
          .get(_uri('/session/$sessionId/report'), headers: _authHeaders)
          .timeout(_timeout);
      if (r.statusCode == 200) {
        return Map<String, dynamic>.from(jsonDecode(r.body) as Map);
      }
      debugPrint('[TeacherAssignments] child session report: ${_detail(r)}');
    } catch (e) {
      debugPrint('[TeacherAssignments] child session report failed: $e');
    }
    return null;
  }


  /// Class-wide numbers for the Analytics tab; null on any failure.
  static Future<ClassAnalytics?> classAnalytics({Set<String>? childIds}) async {
    try {
      var uri = _uri('/teacher/class-analytics');
      if (childIds != null && childIds.isNotEmpty) {
        uri = uri.replace(queryParameters: {'child_ids': childIds.join(',')});
      }
      final r = await http
          .get(uri, headers: _authHeaders)
          .timeout(_timeout);
      if (r.statusCode == 200) {
        return ClassAnalytics.fromJson(jsonDecode(r.body) as Map<String, dynamic>);
      }
      debugPrint('[TeacherAssignments] class analytics: ${_detail(r)}');
    } catch (e) {
      debugPrint('[TeacherAssignments] class analytics failed: $e');
    }
    return null;
  }
// AFTER// AFTER
  static Future<void> delete(String id) async {
    final r = await http
        .delete(_uri('/assignments/$id'), headers: _authHeaders)
        .timeout(_timeout);
    if (r.statusCode != 200) throw Exception(_detail(r));
  }
}

// ─── Teacher groups ──────────────────────────────────────────────────────────

/// A teacher's own group of students. A child can be in several groups.
class TeacherGroup {
  final String id;
  final String name;

  /// Hex without '#', e.g. 'A5B4FC'.
  final String colorHex;
  final Set<String> childIds;

  const TeacherGroup({
    required this.id,
    required this.name,
    required this.colorHex,
    required this.childIds,
  });

  factory TeacherGroup.fromJson(Map<String, dynamic> j) => TeacherGroup(
        id: j['id'].toString(),
        name: j['name']?.toString() ?? 'Group',
        colorHex: j['color']?.toString() ?? 'A5B4FC',
        childIds: {
          for (final m in (j['teacher_group_members'] as List? ?? const []))
            (m as Map)['child_id'].toString(),
        },
      );
}

/// Reads and writes teacher_groups / teacher_group_members directly through
/// Supabase. Row-level security limits a teacher to their own groups.
class TeacherGroupService {
  TeacherGroupService._();

  static const List<String> _palette = [
    'A5B4FC', 'A7F3D0', 'FDE68A', 'FBCFE8', 'BFDBFE', 'FDBA74',
  ];

  static String _friendly(Object e) {
    if (e is PostgrestException) {
      if (e.code == '23505') return 'You already have a group with that name.';
      if (e.code == '42P01') {
        return 'Groups are not set up yet. Run the groups SQL in Supabase first.';
      }
      return e.message;
    }
    return e.toString().replaceFirst('Exception: ', '');
  }

  /// The signed-in teacher's groups, oldest first. Empty on any failure.
  static Future<List<TeacherGroup>> mine() async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return const [];
    try {
      final rows = await supabase
          .from('teacher_groups')
          .select('id, name, color, teacher_group_members(child_id)')
          .eq('teacher_id', uid)
          .order('created_at');
      return [for (final j in rows) TeacherGroup.fromJson(j)];
    } catch (e) {
      debugPrint('[TeacherGroups] load failed: $e');
      return const [];
    }
  }

  /// Makes a group and adds [childIds] to it. Throws a readable message.
  static Future<TeacherGroup> create(
    String name,
    Set<String> childIds, {
    required int existingCount,
  }) async {
    try {
      final row = await supabase
          .from('teacher_groups')
          .insert({
            'name': name.trim(),
            'color': _palette[existingCount % _palette.length],
          })
          .select('id, name, color')
          .single();
      final id = row['id'].toString();
      if (childIds.isNotEmpty) {
        await supabase.from('teacher_group_members').insert([
          for (final c in childIds) {'group_id': id, 'child_id': c},
        ]);
      }
      return TeacherGroup(
        id: id,
        name: row['name'].toString(),
        colorHex: row['color'].toString(),
        childIds: Set.of(childIds),
      );
    } catch (e) {
      throw Exception(_friendly(e));
    }
  }

  /// Renames [old] if needed and adds/removes only the students that changed.
  static Future<void> save(
    TeacherGroup old,
    String name,
    Set<String> childIds,
  ) async {
    try {
      if (name.trim() != old.name) {
        await supabase
            .from('teacher_groups')
            .update({'name': name.trim()})
            .eq('id', old.id);
      }
      final add = childIds.difference(old.childIds);
      final remove = old.childIds.difference(childIds);
      if (add.isNotEmpty) {
        await supabase.from('teacher_group_members').insert([
          for (final c in add) {'group_id': old.id, 'child_id': c},
        ]);
      }
      if (remove.isNotEmpty) {
        await supabase
            .from('teacher_group_members')
            .delete()
            .eq('group_id', old.id)
            .inFilter('child_id', remove.toList());
      }
    } catch (e) {
      throw Exception(_friendly(e));
    }
  }

  /// Deletes the group (its memberships go with it; students are untouched).
  static Future<void> delete(String groupId) async {
    try {
      await supabase.from('teacher_groups').delete().eq('id', groupId);
    } catch (e) {
      throw Exception(_friendly(e));
    }
  }
}


