import 'dart:convert';
// lib/services/session_report_loader.dart
//
// Builds the full activity report for one finished game session, for the
// download buttons in the parent's Activity History and the teacher's Recent
// Activity.
//
// The parent's account can read its child's sessions directly. A teacher may
// not be allowed to (row-level security), so when the direct read comes back
// empty the Dyssist API is asked instead; it checks the teacher is linked to
// the child.

import 'package:flutter/foundation.dart';

import 'activity_report.dart';
import 'recommendation_api_service.dart' show activityDisplayName;
import 'supabase_client.dart';
import 'teacher_assignment_service.dart';

class SessionReportLoader {
  SessionReportLoader._();

  static Future<ActivityReportData?> load(String sessionId,
      {String? childName}) async {
    try {
      final session = await supabase
          .from('activity_sessions')
          .select('id, child_id, level_number, started_at, completed_at, '
          'accuracy_percent, correct_count, total_rounds, activities(code, name)')
          .eq('id', sessionId)
          .maybeSingle();
      if (session != null) {
        final attempts = await supabase
            .from('activity_attempts')
            .select('skill_tag, target_text, selected_answer, was_correct, '
            'response_time_ms, used_hint')
            .eq('session_id', sessionId)
            .order('attempted_at');
        var name = childName;
        if (name == null || name.isEmpty) {
          final child = await supabase
              .from('children')
              .select('name')
              .eq('id', session['child_id'])
              .maybeSingle();
          name = child?['name']?.toString();
        }
        final row = Map<String, dynamic>.from(session);
        var answers = List<Map<String, dynamic>>.from(attempts as List);
        // The parent's account may not be allowed to read the answers
        // (row-level security), which left its report without the
        // question-by-question list the teacher sees. The server reads them
        // for the child's own parent the same way it does for the teacher.
        if (answers.isEmpty) {
          final api = await TeacherAssignmentService.childSessionReport(
              sessionId);
          final fromApi = api?['attempts'];
          if (fromApi is List && fromApi.isNotEmpty) {
            answers = fromApi
                .map((e) => Map<String, dynamic>.from(e as Map))
                .toList();
          }
        }
        return _withSaved(fromRows(row, answers, name), row);
      }
    } catch (e) {
      debugPrint('[SessionReport] direct read failed: $e');
    }

    final api = await TeacherAssignmentService.sessionReport(sessionId) ??
        await TeacherAssignmentService.childSessionReport(sessionId);
    if (api == null) return null;
    final row = Map<String, dynamic>.from(api['session'] as Map);
    row['id'] ??= sessionId;
    return _withSaved(
      fromRows(
        row,
        List<Map<String, dynamic>>.from(
            (api['attempts'] as List? ?? const []).map((e) =>
            Map<String, dynamic>.from(e as Map))),
        childName ?? api['child_name']?.toString(),
      ),
      row,
    );
  }

  // ── The full saved report ──────────────────────────────────────────
  //
  // When a session completed a teacher's assignment, the complete report —
  // every answer exactly as the game recorded it, plus the assignment
  // details — was saved in the 'assignment_complete' notification sent to
  // both the parent and the teacher. The teacher's notifications show that
  // report; the activity lists use it too, so both see the same thing.

  static const _matchWindow = Duration(minutes: 15);

  static Future<ActivityReportData> _withSaved(ActivityReportData fromDb,
      Map<String, dynamic> session) async {
    try {
      final saved = await _savedReport(fromDb, session);
      return saved == null ? fromDb : merge(fromDb, saved);
    } catch (e) {
      debugPrint('[SessionReport] saved report unavailable: $e');
      return fromDb;
    }
  }

  static Future<ActivityReportData?> _savedReport(ActivityReportData fromDb,
      Map<String, dynamic> session) async {
    final me = supabase.auth.currentUser?.id;
    final sessionId = session['id']?.toString();
    if (me == null) return null;

    // Reports that name their session.
    if (sessionId != null && sessionId.isNotEmpty) {
      final rows = await supabase
          .from('notifications')
          .select('metadata')
          .eq('type', 'assignment_complete')
          .eq('recipient_id', me)
          .eq('metadata->>session_id', sessionId)
          .limit(1);
      for (final r in rows as List) {
        final report = _reportOf(r);
        if (report != null) return report;
      }
    }

    // Older reports: same child and game, finished at about the same time.
    final childId = session['child_id']?.toString();
    final activity = session['activities'];
    final code = activity is Map ? activity['code']?.toString() : null;
    if (childId == null || code == null || code.isEmpty) return null;
    final rows = await supabase
        .from('notifications')
        .select('metadata')
        .eq('type', 'assignment_complete')
        .eq('recipient_id', me)
        .eq('metadata->>child_id', childId)
        .eq('metadata->>activity_code', code);
    ActivityReportData? best;
    Duration? bestGap;
    for (final r in rows as List) {
      final report = _reportOf(r);
      if (report == null) continue;
      if (report.sessionId != null && report.sessionId != sessionId) continue;
      final gap = report.completedAt.difference(fromDb.completedAt).abs();
      if (gap > _matchWindow) continue;
      if (bestGap == null || gap < bestGap) {
        best = report;
        bestGap = gap;
      }
    }
    return best;
  }

  static ActivityReportData? _reportOf(Object? row) {
    if (row is! Map || row['metadata'] is! Map) return null;
    return ActivityReportData.tryFromJson((row['metadata'] as Map)['report']);
  }

  /// The database report filled in from the saved one: the saved answers
  /// when they are the fuller record, and the assignment details.
  @visibleForTesting
  static ActivityReportData merge(ActivityReportData fromDb,
      ActivityReportData saved) {
    final useSaved = saved.attempts.length >= fromDb.attempts.length;
    final named = fromDb.childName != 'Your child' ? fromDb.childName : saved
        .childName;
    return ActivityReportData(
      activityName: saved.activityName.isNotEmpty ? saved.activityName : fromDb
          .activityName,
      childName: named,
      levelNumber: fromDb.levelNumber ?? saved.levelNumber,
      scored: saved.scored,
      accuracyOverride: useSaved
          ? (saved.accuracyOverride ?? fromDb.accuracyOverride)
          : (fromDb.accuracyOverride ?? saved.accuracyOverride),
      fallbackCorrect: saved.fallbackCorrect ?? fromDb.fallbackCorrect,
      fallbackTotal: saved.fallbackTotal ?? fromDb.fallbackTotal,
      startedAt: saved.startedAt ?? fromDb.startedAt,
      completedAt: saved.completedAt,
      attempts: useSaved ? saved.attempts : fromDb.attempts,
      assignment: saved.assignment ?? fromDb.assignment,
      riskLevel: saved.riskLevel ?? fromDb.riskLevel,
      sessionId: fromDb.sessionId ?? saved.sessionId,
      notes: saved.notes.isNotEmpty ? saved.notes : fromDb.notes,
    );
  }

  /// [session] is an `activity_sessions` row with `activities(code, name)`;
  /// [attempts] are its `activity_attempts` rows in order.
  static ActivityReportData fromRows(Map<String, dynamic> session,
      List<Map<String, dynamic>> attempts,
      String? childName,) {
    final activity = session['activities'] is Map
        ? Map<String, dynamic>.from(session['activities'] as Map)
        : const <String, dynamic>{};
    final code = activity['code']?.toString() ?? '';
    return ActivityReportData(
      activityName: code.isNotEmpty
          ? activityDisplayName(code)
          : (activity['name']?.toString() ?? 'Activity'),
      childName: (childName == null || childName
          .trim()
          .isEmpty) ? 'Your child' : childName.trim(),
      levelNumber: (session['level_number'] as num?)?.toInt(),
      // Reading Time is deliberately not marked.
      scored: code != 'reading_time',
      accuracyOverride: (session['accuracy_percent'] as num?)?.round(),
      fallbackCorrect: (session['correct_count'] as num?)?.toInt(),
      fallbackTotal: (session['total_rounds'] as num?)?.toInt(),
      startedAt: DateTime.tryParse('${session['started_at']}')?.toLocal(),
      completedAt: DateTime.tryParse('${session['completed_at']}')?.toLocal() ??
          DateTime.tryParse('${session['started_at']}')?.toLocal() ??
          DateTime.now(),
      notes: session['completed_at'] == null
          ? const [
        'This game was not finished — the result covers the answers given before leaving.'
      ]
          : const [],
      sessionId: session['id']?.toString(),
      attempts: [
        for (final r in attempts)
          ReportAttempt(
            skill: ReportAttempt.skillName(r['skill_tag'] as String?),
            target: '${r['target_text'] ?? ''}',
            answer: '${r['selected_answer'] ?? ''}',
            correct: r['was_correct'] == true,
            responseMs: (r['response_time_ms'] as num?)?.toInt() ?? 0,
            usedHint: r['used_hint'] == true,
          ),
      ],
    );
  }

  // ── Assessments (Sound Games, Writing Quest, Reading Fun, Quick Naming) ──

  static const _soundCategories = {
    'rhyme_detection': 'Rhyme detection',
    'initial_sound': 'Initial sound',
    'blending': 'Blending',
    'segmentation': 'Segmentation',
    'deletion': 'Deletion',
  };

  /// The report for one assessment row from the activity history
  /// (DashboardDataService.getChildActivityHistory). Sound Games has every
  /// answer stored, so its report is question by question; the others give
  /// their result, risk level and timing.
  static Future<ActivityReportData?> loadAssessment(Map<String, dynamic> row, {
    String? childName,
  }) async {
    final name = (childName == null || childName
        .trim()
        .isEmpty) ? 'Your child' : childName.trim();
    final completed = DateTime.tryParse(
        '${row['completed_at'] ?? row['created_at']}')?.toLocal() ??
        DateTime.now();
    final durationMs = (row['session_duration_ms'] as num?)?.toInt() ?? 0;
    final score = (row['total_score'] as num?)?.round();

    var attempts = <ReportAttempt>[];
    // Answers the server already sent (a teacher can't read them directly).
    final sent = row['answers'];
    if (sent is List && sent.isNotEmpty) {
      attempts = [
        for (final r in sent.whereType<Map>())
          ReportAttempt(
            skill: _soundCategories[r['task_category']] ??
                '${r['task_category'] ?? 'General'}',
            target: () {
              if (r['instruction_text'] == null)
                return 'Question ${r['question_id'] ?? ''}'.trim();
              final answer = r['correct_answer']?.toString();
              return '${r['instruction_text']}'
                  '${answer == null || answer.isEmpty
                  ? ''
                  : ' (answer: $answer)'}';
            }(),
            answer: '${r['child_answer'] ?? ''}',
            correct: r['is_correct'] == true,
            responseMs: (r['response_time_ms'] as num?)?.toInt() ?? 0,
            usedHint: false,
          ),
      ];
    }
    if (attempts.isEmpty && row['source'] == 'assessment_sessions' &&
        row['id'] != null) {
      try {
        final results = List<Map<String, dynamic>>.from(await supabase
            .from('assessment_results')
            .select(
            'question_id, task_category, is_correct, response_time_ms, child_answer')
            .eq('session_id', row['id']) as List);
        final ids = results
            .map((r) => r['question_id'])
            .whereType<Object>()
            .toSet()
            .toList();
        final questions = <String, Map<String, dynamic>>{};
        if (ids.isNotEmpty) {
          final qs = await supabase
              .from('assessment_questions')
              .select('id, instruction_text, correct_answer')
              .inFilter('id', ids);
          for (final q in qs as List) {
            questions['${q['id']}'] = Map<String, dynamic>.from(q as Map);
          }
        }
        attempts = [
          for (final r in results)
            ReportAttempt(
              skill: _soundCategories[r['task_category']] ??
                  '${r['task_category'] ?? 'General'}',
              target: () {
                final q = questions['${r['question_id']}'];
                if (q == null)
                  return 'Question ${r['question_id'] ?? ''}'.trim();
                final answer = q['correct_answer']?.toString();
                return '${q['instruction_text'] ?? ''}'
                    '${answer == null || answer.isEmpty
                    ? ''
                    : ' (answer: $answer)'}';
              }(),
              answer: '${r['child_answer'] ?? ''}',
              correct: r['is_correct'] == true,
              responseMs: (r['response_time_ms'] as num?)?.toInt() ?? 0,
              usedHint: false,
            ),
        ];
      } catch (e) {
        debugPrint('[SessionReport] Sound Games answers unavailable: $e');
      }
    }

    // Quick Naming keeps every named item in raw_result.item_results.
    if (attempts.isEmpty && row['raw_result'] != null) {
      try {
        var raw = row['raw_result'];
        if (raw is String) raw = jsonDecode(raw);
        final items = raw is Map ? raw['item_results'] : null;
        if (items is List) {
          attempts = [
            for (final it in items.whereType<Map>())
              ReportAttempt(
                skill: 'Rapid naming',
                target: 'Item ${it['position'] ?? ''}: ${it['expected'] ?? ''}'
                    .trim(),
                answer: () {
                  final said = '${it['spoken'] ?? it['raw_word'] ?? ''}'.trim();
                  return said.isEmpty || said == 'nothing'
                      ? '(no answer)'
                      : said;
                }(),
                correct: it['correct'] == true,
                responseMs: (it['articulation_ms'] as num?)?.toInt() ?? 0,
                usedHint: false,
              ),
          ];
        }
      } catch (e) {
        debugPrint('[SessionReport] Quick Naming items unavailable: $e');
      }
    }

    // Writing Quest: what the handwriting check found.
    final notes = <String>[];
    if (row['source'] == 'writing_assessments' && row['writing'] == null) {
      final summary = row['summary']?.toString().trim() ?? '';
      if (summary.isNotEmpty) notes.add(summary);
      final p = (row['dyslexia_probability'] as num?)?.toDouble();
      if (p != null) {
        notes.add('Likelihood of dyslexia-type writing signs: ${((p <= 1
            ? p * 100
            : p)).round()}%.');
      }
      final flags = row['feature_flags'];
      if (flags is Map) {
        final flagged = [
          for (final e in flags.entries)
            if (e.value == true) '${e.key}'.replaceAll('_', ' '),
        ];
        notes.add(flagged.isEmpty
            ? 'No writing features were flagged.'
            : 'Flagged (${flagged.length} of ${flags.length}): ${flagged.join(
            ', ')}.');
      }
    }

    // Quick Naming: the score is out of 100 and made of four stored parts.
    final ran = row['ran'];
    // Reading Fun reuses the same holder class (_RanDetails).
    final ph = row['phonics'];
    final phCorrect =
    ph is Map ? (ph['correct_answers'] as num?)?.toInt() : null;
    final phTotal =
    ph is Map ? (ph['total_questions'] as num?)?.toInt() : null;
    final sg = row['sound'];
    final wr = row['writing'];
    final ranReport = ran is Map
        ? _ranDetails(Map<String, dynamic>.from(ran), name)
        : ph is Map
        ? _phonicsDetails(Map<String, dynamic>.from(ph), name)
        : sg is Map
        ? _soundDetails(Map<String, dynamic>.from(sg), name)
        : wr is Map
        ? _writingDetails(Map<String, dynamic>.from(wr), name)
        : null;
    if (ranReport != null) notes.addAll(ranReport.notes);

    return ActivityReportData(
      scoreText: ranReport?.scoreText,
      scoreCaption: ranReport?.scoreCaption,
      summaryText: ranReport?.summary,
      sections: ranReport?.sections ?? const [],
      strengths: ranReport?.strengths ?? const [],
      focusAreas: ranReport?.focusAreas ?? const [],
      notes: notes,
      activityName: '${row['task_category'] ?? 'Assessment'}',
      childName: name,
      fallbackCorrect: phCorrect,
      fallbackTotal: phTotal,
      // Writing Quest reports a risk result rather than a score.
      scored: score != null || attempts.isNotEmpty,
      accuracyOverride: score,
      startedAt: durationMs > 0 ? completed.subtract(
          Duration(milliseconds: durationMs)) : null,
      completedAt: completed,
      attempts: attempts,
      riskLevel: _riskLabel(row['risk_level']?.toString()),
    );
  }

  // ── Quick Naming details ────────────────────────────────────────────

  static String _plural(int n, String one, String many) => n == 1 ? one : many;

  static String _sec(num? ms) =>
      ms == null ? 'not recorded' : '${(ms / 1000).toStringAsFixed(1)} s';

  static _RanDetails _ranDetails(Map<String, dynamic> r, String name) {
    int pts(String k) => (r[k] as num?)?.round() ?? 0;
    final score = (r['ran_score'] as num?)?.round();
    final correct = (r['accuracy_count'] as num?)?.round();
    final accPts = (r['accuracy_pts'] as num?)?.round() ?? (correct ?? 0) * 8;
    final z = (r['z_score'] as num?)?.toDouble();
    final naming = (r['naming_time_s'] as num?)?.toDouble();
    final normMean = (r['norm_mean_s'] as num?)?.toDouble();
    final lower = (r['norm_lower_s'] as num?)?.toDouble();
    final upper = (r['norm_upper_s'] as num?)?.toDouble();
    final age = (r['student_age'] as num?)?.round();
    final hesitations = (r['hesitation_count'] as num?)?.round() ?? 0;
    final status = r['norm_status']?.toString();
    final statusLower = status?.toLowerCase() ?? '';
    final risk = r['risk_level']?.toString();

    // Per-item detail and error types are kept in raw_result.
    var items = <Map<String, dynamic>>[];
    var errorTypes = <String, int>{};
    try {
      var raw = r['raw_result'];
      if (raw is String) raw = jsonDecode(raw);
      if (raw is Map) {
        final list = raw['item_results'];
        if (list is List) {
          items =
          [for (final i in list.whereType<Map>()) Map<String, dynamic>.from(i)];
        }
        final et = raw['error_types'];
        if (et is Map) {
          errorTypes = {
            for (final e in et.entries) '${e.key}': (e.value as num?)
                ?.round() ?? 0
          };
        }
      }
    } catch (e) {
      debugPrint('[SessionReport] Quick Naming details unavailable: $e');
    }
    final totalItems = items.isEmpty ? 5 : items.length;
    bool isErr(Map<String, dynamic> i, String t) => i['error_type'] == t;
    final substitutions =
        errorTypes['substitution'] ?? items
            .where((i) => isErr(i, 'substitution'))
            .length;
    final omissions = errorTypes['omission'] ?? items
        .where((i) => isErr(i, 'omission'))
        .length;
    final perseverations =
        errorTypes['perseveration'] ?? items
            .where((i) => isErr(i, 'perseveration'))
            .length;
    // How many of the items were actually heard.
    final heard = items
        .where((i) => i['spoken'] != null && i['spoken'] != 'nothing')
        .length;

    final rangeText = (lower != null && upper != null)
        ? 'Typical range ${lower.toStringAsFixed(1)}-${upper.toStringAsFixed(
        1)} s'
        : null;
    final fewHeard = items.isNotEmpty && heard < totalItems;
    final speedNote = (naming != null && normMean != null)
        ? '30 points if within the typical range, 15 if slightly slow, 0 if slower. '
        'Named the items in ${naming.toStringAsFixed(
        1)} s. Typical for age ${age ?? ''} is about '
        '${normMean.toStringAsFixed(1)} s.${status == null ? '' : ' $status.'}'
        '${fewHeard
        ? ' Only $heard of $totalItems items were heard, so this time covers fewer items than a full attempt and looks faster than it really was.'
        : ''}'
        : 'Timing was not recorded for this attempt.';
    final errNote = 'Starts at 15 and loses 5 for each item not said or repeated '
        '(${omissions + perseverations} counted). '
        'Wrong words ($substitutions) do not lose points in this part.';

    final sections = <ReportSection>[
      ReportSection('🧮 How the score was worked out', [
        ReportRow('Accuracy', '$accPts / 40',
            '8 points for each correct item: '
                '${correct ?? 0} of $totalItems named correctly'),
        ReportRow('Speed vs age norm', '${pts('speed_pts')} / 30', speedNote),
        ReportRow('Hesitations', '${pts('hesit_pts')} / 15',
            '$hesitations long ${_plural(
                hesitations, 'pause', 'pauses')} between items'),
        ReportRow('Error pattern', '${pts('error_pts')} / 15', errNote),
        ReportRow('Total', '${score ?? '-'} / 100',
            risk == null
                ? null
                : 'Risk level: $risk (75 and above Low Risk, 50-74 Moderate Risk, below 50 High Risk)'),
      ]),
      ReportSection('⏱️ Speed and timing', [
        ReportRow('Total naming time',
            naming == null ? 'not recorded' : '${naming.toStringAsFixed(1)} s'),
        if (normMean != null)
          ReportRow('Typical for age ${age ?? ''}'.trim(),
              '${normMean.toStringAsFixed(1)} s',
              rangeText),
        if (z != null)
          ReportRow('Compared with the norm', 'z = ${z.toStringAsFixed(2)}',
              'How many standard deviations from the typical time for this age. Higher is slower.'),
        ReportRow(
            'Average pause between items', _sec(r['mean_pause_ms'] as num?)),
        ReportRow(
            'Average time to say each item', _sec(r['mean_artic_ms'] as num?)),
      ]),
      if (items.isNotEmpty)
        ReportSection('🔎 Item-by-item timing', [
          for (final i in items)
            ReportRow(
              'Item ${i['position']}: ${i['expected']}',
              isErr(i, 'substitution')
                  ? 'Wrong word'
                  : isErr(i, 'omission')
                  ? 'No answer'
                  : (i['correct'] == true ? 'Correct' : '${i['error_type'] ??
                  ''}'),
              [
                if (i['spoken'] != null &&
                    i['spoken'] != 'nothing') 'said: ${i['spoken']}',
                if (i['articulation_ms'] != null)
                  'took ${_sec(i['articulation_ms'] as num?)} to say',
                if (i['pause_before_ms'] != null)
                  'paused ${_sec(i['pause_before_ms'] as num?)} before',
                if (i['hesitation'] == true) 'long pause',
              ].join(' · '),
            ),
        ]),
    ];

    // Strengths and focus areas, straight from the stored results.
    final rightItems = [
      for (final i in items)
        if (i['correct'] == true) '${i['expected']}'
    ];
    final strengths = <String>[
      if (correct != null && correct == totalItems)
        'Named all $totalItems items correctly.'
      else
        if (correct != null && correct > 0)
          'Named $correct of $totalItems items correctly'
              '${rightItems.isEmpty ? '' : ' (${rightItems.join(', ')})'}.',
      if (statusLower.contains('within'))
        'Naming speed is within the typical range for this age.',
      if (hesitations == 0 && items.any((i) => i['pause_before_ms'] != null))
        'No long pauses between items.',
    ];
    final omittedNames = [
      for (final i in items)
        if (isErr(i, 'omission')) 'Item ${i['position']} (${i['expected']})'
    ];
    final hesitatedNames = [
      for (final i in items)
        if (i['hesitation'] == true) 'Item ${i['position']}'
    ];
    final focus = <String>[
      for (final i in items)
        if (isErr(i, 'substitution'))
          'Item ${i['position']} (${i['expected']}) was named as ${i['spoken']}.',
      if (omissions > 0)
        '$omissions ${_plural(omissions, 'item was', 'items were')} not said: '
            '${omittedNames.join(', ')}.',
      if (statusLower.isNotEmpty &&
          !statusLower.contains('within') &&
          !statusLower.contains('unavailable'))
        'Naming speed was slower than the typical range for this age.',
      if (hesitations > 0)
        '$hesitations long ${_plural(hesitations, 'pause', 'pauses')} before: '
            '${hesitatedNames.join(', ')}.',
    ];

    final noAccuracyNote = (correct == 0 && (score ?? 0) > 0)
        ? ' No items were named correctly, so this score comes entirely from the speed, pause and error-pattern points.'
        : '';
    final summary =
        '$name scored ${score ??
        '-'} out of 100. Quick Naming is not only about accuracy: '
        '8 points per correct item (up to 40), up to 30 for speed against the typical time for this age, '
        'up to 15 for few long pauses and up to 15 for few missed or repeated items.$noAccuracyNote';

    return _RanDetails(
      scoreText: '${score ?? '-'}/100',
      scoreCaption: 'Overall Quick Naming score (accuracy + speed + pauses + error pattern)',
      summary: summary,
      sections: sections,
      strengths: strengths,
      focusAreas: focus,
      notes: const [
        'Answers are marked from speech recognition, so a wrong or missing item can also mean the microphone did not catch it. If most items show "no answer", try again in a quiet room.',
        'Quick Naming is a screening aid, not a diagnosis. If you are concerned, share this report with your child\'s teacher or a specialist.',
      ],
    );
  }

  // ── Reading Fun details ─────────────────────────────────────────

  static const _phonicsModes = {
    'letterRecognition': 'Letter Recognition',
    'letterSound': 'Letter-Sound',
    'simpleWord': 'Simple Word Reading',
    'nonsenseWord': 'Nonsense Words',
  };

  /// How a wrong word differs from the word that was shown.
  static String _phonicsMistake(String want, String said) {
    final w = want.toLowerCase().trim();
    var s = said.toLowerCase().trim();
    final parts = s.split(RegExp(r'\s+'));
    if (parts
        .toSet()
        .length == 1) s = parts.first;
    if (s.isEmpty) return 'none';
    if (w.length == s.length && w.length > 2) {
      if (w.substring(1) == s.substring(1)) return 'first';
      final sameEnds = w[0] == s[0] && w[w.length - 1] == s[s.length - 1];
      if (sameEnds) return 'vowel';
    }
    return 'other';
  }

  static _RanDetails _phonicsDetails(Map<String, dynamic> p, String name) {
    final total = (p['total_questions'] as num?)?.round() ?? 0;
    final correct = (p['correct_answers'] as num?)?.round() ?? 0;
    final pct = (p['accuracy_percent'] as num?)?.round();
    final ms = (p['session_duration_ms'] as num?)?.toInt() ?? 0;
    final mode = '${p['mode'] ?? ''}';
    final modeName = _phonicsModes[mode] ?? 'Reading Fun';
    final isWords = mode == 'simpleWord' || mode == 'nonsenseWord';

    var items = <Map<String, dynamic>>[];
    try {
      var raw = p['question_breakdown'];
      if (raw is String) raw = jsonDecode(raw);
      if (raw is List) {
        items = [
          for (final i in raw.whereType<Map>()) Map<String, dynamic>.from(i)
        ];
      }
    } catch (e) {
      debugPrint('[SessionReport] Reading Fun answers unavailable: $e');
    }
    final wrong = [
      for (final i in items)
        if (i['correct'] != true) i
    ];
    String want(Map<String, dynamic> i) => '${i['prompt'] ?? ''}';
    String heard(Map<String, dynamic> i) => '${i['spoken'] ?? ''}'.trim();
    List<String> byKind(String k) =>
        [
          for (final i in wrong)
            if (_phonicsMistake(want(i), heard(i)) == k)
              '${want(i)} (said ${heard(i)})',
        ];
    final firstSound = isWords ? byKind('first') : <String>[];
    final vowel = isWords ? byKind('vowel') : <String>[];
    final other = isWords ? byKind('other') : <String>[];
    final silent = isWords ? byKind('none') : <String>[];
    final missed = [
      for (final i in wrong) '${want(i)} (said ${heard(i)})'
    ];

    final pctText = pct == null ? '' : ' ($pct%)';
    final pctPhrase = pct == null ? '' : ', an accuracy of $pct%';

    final sections = <ReportSection>[
      ReportSection('🧮 How the score was worked out', [
        ReportRow('Activity', modeName),
        ReportRow('Correct answers', '$correct / $total',
            'Each correct answer counts once.'),
        ReportRow('Accuracy', '${pct ?? '-'}%',
            '$correct out of $total, as a percentage.'),
      ]),
      if (ms > 0)
        ReportSection('⏱️ Time', [
          ReportRow('Total time', _sec(ms)),
          if (total > 0) ReportRow('Average per question', _sec(ms / total)),
        ]),
      if (items.isNotEmpty)
        ReportSection('🔎 Question by question', [
          for (var n = 0; n < items.length; n++)
            ReportRow(
              '${n + 1}. ${want(items[n])}',
              items[n]['correct'] == true ? 'Correct' : 'Not correct',
              heard(items[n]).isEmpty
                  ? 'no answer heard'
                  : 'said: ${heard(items[n])}',
            ),
        ]),
    ];

    final strengths = <String>[
      if (correct > 0 && total > 0)
        'Read $correct of $total correctly$pctText.',
      if (pct != null && pct >= 80) 'Accuracy is 80% or above.',
    ];
    final focus = <String>[
      if (firstSound.isNotEmpty)
        'The first sound changed in ${firstSound.length}: '
            '${firstSound.join(', ')}.',
      if (vowel.isNotEmpty)
        'The middle vowel changed in ${vowel.length}: '
            '${vowel.join(', ')}.',
      if (other.isNotEmpty)
        '${other.length} read as a different word: ${other.join(', ')}.',
      if (silent.isNotEmpty)
        '${silent.length} had no answer: ${silent.join(', ')}.',
      if (!isWords && missed.isNotEmpty)
        'Missed ${missed.length}: ${missed.join(', ')}.',
      if (items.isEmpty && total > correct)
        '${total - correct} of $total were not correct.',
      if (pct != null && pct < 60)
        'Accuracy is below 60%. More practice would help.',
    ];

    final summary = '$name read $correct of $total correctly in '
        '$modeName$pctPhrase. The Reading Fun score is the share of '
        'answers marked correct.';

    return _RanDetails(
      scoreText: '${pct ?? '-'}%',
      scoreCaption: '$correct of $total correct · $modeName',
      summary: summary,
      sections: sections,
      strengths: strengths,
      focusAreas: focus,
      notes: const [
        'Answers are marked from speech recognition, so a word the '
            'microphone did not catch can show as wrong.',
        'Reading Fun is a screening aid, not a diagnosis. If you are '
            'concerned, share this report with your child\'s teacher or a '
            'specialist.',
      ],
    );
  }

// ── Sound Games details ─────────────────────────────────────────

// Same weights as phonological_assessment_service.dart.
  static const _soundWeights = {
    'rhyme_detection': 1.0,
    'initial_sound': 1.0,
    'blending': 1.5,
    'segmentation': 1.5,
    'deletion': 2.0,
  };

  static String? _riskLabel(String? r) {
    if (r == null || !r.contains('_')) return r;
    return r
        .split('_')
        .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
        .join(' ');
  }

  static _RanDetails _soundDetails(Map<String, dynamic> s, String name) {
    final score = (s['total_score'] as num?)?.toDouble();
    final risk = _riskLabel(s['risk_level']?.toString());
    var bd = s['score_breakdown'];
    if (bd is String) {
      try {
        bd = jsonDecode(bd);
      } catch (_) {
        bd = null;
      }
    }
    final cats = <String, Map<String, dynamic>>{};
    if (bd is Map) {
      for (final key in _soundWeights.keys) {
        final d = bd[key];
        if (d is Map) cats[key] = Map<String, dynamic>.from(d);
      }
    }
    int ok(String k) => (cats[k]?['correct'] as num?)?.toInt() ?? 0;
    int n(String k) => (cats[k]?['total'] as num?)?.toInt() ?? 0;
    String label(String k) => _soundCategories[k] ?? k;
    String weightText(String k) {
      final w = _soundWeights[k] ?? 1.0;
      return w == w.roundToDouble() ? '${w.toInt()}x' : '${w}x';
    }

    var right = 0,
        count = 0;
    var got = 0.0,
        most = 0.0;
    for (final k in cats.keys) {
      final w = _soundWeights[k] ?? 1.0;
      right += ok(k);
      count += n(k);
      got += ok(k) * w;
      most += n(k) * w;
    }
    final noSpeed = most > 0 ? got / most * 100 : null;
    final scoreTxt = score == null ? '-' : score.toStringAsFixed(1);

    final sections = <ReportSection>[
      if (cats.isNotEmpty)
        ReportSection('🧮 How the score was worked out', [
          for (final k in cats.keys)
            ReportRow(label(k), '${ok(k)} / ${n(k)}',
                'Counts ${weightText(k)} in the score'),
          ReportRow('Correct answers', '$right / $count'),
          if (noSpeed != null)
            ReportRow(
                'Score if speed were ignored',
                '${noSpeed.toStringAsFixed(1)}%',
                'Rhyme and initial sound count 1x, blending and '
                    'segmentation 1.5x, deletion 2x.'),
          ReportRow('Final score', '$scoreTxt%',
              'A correct answer slower than 4 seconds earns fewer '
                  'points, down to half. Wrong answers earn none.'),
          if (risk != null)
            ReportRow('Risk level', risk,
                '70% and above Low Risk, 40-69% At Risk, '
                    'below 40% High Risk'),
        ]),
    ];

    final strengths = <String>[
      for (final k in cats.keys)
        if (((cats[k]?['pct'] as num?) ?? 0) >= 80)
          '${label(k)}: ${ok(k)} of ${n(k)} correct.',
    ];
    final focus = <String>[
      for (final k in cats.keys)
        if (((cats[k]?['pct'] as num?) ?? 100) < 60)
          '${label(k)}: ${ok(k)} of ${n(k)} correct.',
    ];

    final summary = '$name scored $scoreTxt% in Sound Games. This is not '
        'simple accuracy: harder skills count more and slow correct '
        'answers earn fewer points.';

    return _RanDetails(
      scoreText: '${score?.round() ?? '-'}%',
      scoreCaption: 'Weighted by skill and answer speed',
      summary: summary,
      sections: sections,
      strengths: strengths,
      focusAreas: focus,
      notes: const [
        'Sound Games is a screening aid, not a diagnosis. If you are '
            'concerned, share this report with your child\'s teacher or a '
            'specialist.',
      ],
    );
  }

// ── Writing Quest details ───────────────────────────────────────

// Names from ran_api/writing_v2.py and ran_api/writing_v3.py (FEATURE_META).
  static const _writingLabels = {
    'h_cv': 'Letter Size Consistency',
    'h_p90_p10': 'Letter Size Range',
    'w_cv': 'Letter Width Consistency',
    'aspect_cv': 'Letter Shape Consistency',
    'baseline_wobble': 'Line Steadiness',
    'line_slope_abs': 'Line Slope',
    'line_slope_std': 'Line Slope Variation',
    'line_pitch_cv': 'Line Spacing',
    'gap_cv_small': 'Letter Spacing',
    'gap_cv_big': 'Word Spacing Regularity',
    'gap_big_frac': 'Word Gaps',
    'overlap_frac': 'Touching Letters',
    'slant_std': 'Slant Consistency',
    'slant_mean': 'Writing Slant',
    'stroke_w_mean': 'Pen Pressure (Stroke Width)',
    'stroke_w_cv': 'Pen Control',
    'endpoints_per_len': 'Stroke Endings',
    'junctions_per_len': 'Stroke Crossings',
    'speck_frac': 'Broken / Tiny Marks',
    'heavy_ink_frac': 'Heavy Ink Patches',
    'strike_per_line': 'Crossed-Out Words',
    'left_margin_cv': 'Margin Alignment',
    'right_edge_cv': 'Right Edge Alignment',
    'line_len_cv': 'Line Length',
    'wer': 'Word Errors',
    'word_acc': 'Words Correct',
    'omit_rate': 'Missing Words',
    'insert_rate': 'Extra Words',
    'merged_word_rate': 'Run-Together Words',
    'split_word_rate': 'Split Words',
    'char_sub_rate': 'Letter Swaps',
    'char_del_rate': 'Missing Letters',
    'char_ins_rate': 'Extra Letters',
    'reversal_conf_rate': 'Letter Reversals (b/d, p/q)',
    'transposition_rate': 'Swapped Letter Order',
    'case_inside_word_rate': 'Capitals Inside Words',
    'case_mid_sentence_rate': 'Capitals Mid-Sentence',
    // model v3 (ran_api/writing_v3.py)
    'baseline_cv': 'Line Steadiness',
    'spacing_cv': 'Letter Spacing',
    'height_cv': 'Letter Size Consistency',
    'width_cv': 'Letter Width Consistency',
    'aspect_ratio_std': 'Letter Shape Consistency',
    'stroke_cv': 'Pen Control',
    'margin_cv': 'Margin Alignment',
    'line_straightness': 'Line Straightness',
    'words_per_line_std': 'Words per Line',
    'text_density': 'Amount of Ink',
    'reversal_mean_symmetry': 'Letter Symmetry',
    'reversal_high_sym_ratio': 'Mirror-Like Letters',
    'erasure_smudge_ratio': 'Smudges',
    'erasure_blob_count': 'Erasure Marks',
    'letter_overlap_mean': 'Touching Letters',
    'letter_overlap_max': 'Most Crowded Letters',
    'fragment_ratio': 'Broken / Tiny Marks',
    'word_gap_std': 'Word Spacing Regularity',
    'word_gap_mean': 'Word Gap Size',
    'line_count': 'Number of Lines',
    'line_spacing_std': 'Line Spacing',
  };

  /// A parent-friendly name for a stored writing factor.
  static String writingLabel(String key, [String? fallback]) =>
      _writingLabels[key] ?? fallback ?? key.replaceAll('_', ' ');

  static _RanDetails _writingDetails(Map<String, dynamic> w, String name) {
    final p = (w['dyslexia_probability'] as num?)?.toDouble();
    final pct = p == null ? null : (p <= 1 ? p * 100 : p).round();
    final risk = w['risk_level']?.toString();
    final quality = w['image_quality']?.toString().trim() ?? '';
    final summary = w['summary']?.toString().trim() ?? '';
    var flags = w['feature_flags'];
    if (flags is String) {
      try {
        flags = jsonDecode(flags);
      } catch (_) {
        flags = null;
      }
    }
    final stood = <String>[];
    final typical = <String>[];
    if (flags is Map) {
      for (final e in flags.entries) {
        final label = writingLabel('${e.key}');
        (e.value == true ? stood : typical).add(label);
      }
    }
    final total = stood.length + typical.length;

    final sections = <ReportSection>[
      ReportSection('🖊️ How the result was worked out', [
        if (pct != null)
          ReportRow('Likelihood of dyslexia-type writing signs', '$pct%',
              '70% and above High Risk, 50-69% Moderate Risk, '
                  'below 50% Low Risk'),
        if (total > 0)
          ReportRow('Factors that stood out', '${stood.length} of $total',
              'The $total factors that influenced the result most. '
                  'A factor can stand out because it is higher or lower '
                  'than in typical samples.'),
        if (quality.isNotEmpty) ReportRow('Photo quality', quality),
      ]),
      if (total > 0)
        ReportSection('🔎 Writing factors', [
          for (final e in (flags as Map).entries)
            ReportRow(writingLabel('${e.key}'),
                e.value == true ? 'Stood out' : 'Looks typical'),
        ]),
    ];

    return _RanDetails(
      scoreText: risk ?? '-',
      scoreCaption: 'Likelihood of dyslexia-type writing signs',
      summary: '$name\'s writing sample was checked against typical samples.',
      sections: sections,
      strengths: [for (final l in typical) '$l looks typical.'],
      focusAreas: [
        for (final l in stood) '$l stood out compared with typical samples.'
      ],
      notes: [
        if (summary.isNotEmpty) summary,
        'Writing Quest is a screening aid, not a diagnosis. If you are '
            'concerned, share this report with your child\'s teacher or a '
            'specialist.',
      ],
    );
  }
}

class _RanDetails {
  final String scoreText, scoreCaption, summary;
  final List<ReportSection> sections;
  final List<String> strengths, focusAreas, notes;
  const _RanDetails({
    required this.scoreText,
    required this.scoreCaption,
    required this.summary,
    required this.sections,
    required this.strengths,
    required this.focusAreas,
    required this.notes,
  });
}
