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
// An assignment is "done" once the child has a completed session of that
// game after it was assigned — worked out on the server from
// activity_sessions rather than stored, so it matches what was played.

import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' as http;

import '../config/app_config.dart';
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
  });

  factory TeacherAssignment.fromJson(Map<String, dynamic> j) {
    final note = (j['note'] as String?)?.trim();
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
    );
  }

  String get activityName => activityDisplayName(activityCode);

  /// "Sound Smash, Level 2"
  String get activityLabel => '$activityName, Level $levelNumber';
}

/// One child's average accuracy per subject, from completed games.
/// A subject the child hasn't played is null.
class StudentSkills {
  static const List<String> subjects = ['Phonics', 'Reading', 'Spelling', 'Writing'];

  final String id;
  final String name;
  final int? age;
  final Map<String, int?> skills;
  final int? overall;
  final int gamesPlayed;
  final DateTime? lastActive;

  const StudentSkills({
    required this.id,
    required this.name,
    this.age,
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
      skills: {for (final s in subjects) s: (raw[s] as num?)?.toInt()},
      overall: (j['overall'] as num?)?.toInt(),
      gamesPlayed: (j['games_played'] as num?)?.toInt() ?? 0,
      lastActive: DateTime.tryParse(j['last_active']?.toString() ?? ''),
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

  /// Every child, for the teacher's picker (agreed: all children).
  static Future<List<Map<String, dynamic>>> allChildren() async {
    try {
      final r = await http
          .get(_uri('/assignments/children'), headers: _authHeaders)
          .timeout(_timeout);
      if (r.statusCode == 200) {
        return List<Map<String, dynamic>>.from(jsonDecode(r.body) as List);
      }
      debugPrint('[TeacherAssignments] children: ${_detail(r)}');
    } catch (e) {
      debugPrint('[TeacherAssignments] children load failed: $e');
    }
    return [];
  }

  /// One assignment per child. Throws with a readable message on failure.
  static Future<void> create({
    required List<String> childIds,
    required String activityCode,
    required int levelNumber,
    String? note,
    DateTime? dueDate,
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
          .get(_uri('/assignments/child/$childId'))
          .timeout(_timeout);
      if (r.statusCode == 200) {
        return [
          for (final j in jsonDecode(r.body) as List)
            TeacherAssignment.fromJson(j as Map<String, dynamic>),
        ].where((a) => a.activityCode.isNotEmpty).toList();
      }
      debugPrint('[TeacherAssignments] pending: ${_detail(r)}');
    } catch (e) {
      debugPrint('[TeacherAssignments] pending load failed: $e');
    }
    return const [];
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
      if (r.statusCode == 200) {
        return [
          for (final j in jsonDecode(r.body) as List)
            StudentSkills.fromJson(j as Map<String, dynamic>),
        ];
      }
      debugPrint('[TeacherAssignments] class skills: ${_detail(r)}');
    } catch (e) {
      debugPrint('[TeacherAssignments] class skills failed: $e');
    }
    return const [];
  }

  static Future<void> delete(String id) async {
    final r = await http
        .delete(_uri('/assignments/$id'), headers: _authHeaders)
        .timeout(_timeout);
    if (r.statusCode != 200) throw Exception(_detail(r));
  }
}
