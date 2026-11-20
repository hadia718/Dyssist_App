import 'dart:async';
import '../services/supabase_client.dart';
import '../services/auth_service.dart';
import 'assessment_models.dart';

// ── Service ───────────────────────────────────────────────────

class PhonologicalAssessmentService {
  // 5 categories × 5 questions = 25 total questions
  static const _nPerCategory = 5;
  static const _normalResponseMs = 4000;

  static const _taskWeights = {
    'rhyme_detection': 1.0,
    'initial_sound': 1.0,
    'blending': 1.5,
    'segmentation': 1.5,
    'deletion': 2.0,
  };

  // ── Fetch questions ───────────────────────────────────────

  /// Fetches a randomized set of 25 questions (5 per category × 5 categories).
  Future<List<AssessmentQuestion>> fetchSessionQuestions() async {
    final List<AssessmentQuestion> all = [];

    for (final cat in _taskWeights.keys) {
      try {
        final res = await supabase
            .from('assessment_questions')
            .select()
            .eq('task_category', cat)
            .limit(15); // fetch extra pool to randomise from

        final rows = <AssessmentQuestion>[];
        for (final e in (res as List)) {
          try {
            rows.add(AssessmentQuestion.fromMap(e as Map<String, dynamic>));
          } catch (parseErr) {
            // Skip individual rows that have missing/null required fields
            // rather than crashing the whole load.
            // ignore: avoid_print
            print('[SoundGames] Skipping malformed row in "$cat": $parseErr');
          }
        }

        rows.shuffle();
        all.addAll(rows.take(_nPerCategory));
      } catch (fetchErr) {
        // Surface per-category failures so they're visible in logs,
        // but don't abort the entire session — remaining categories still load.
        // ignore: avoid_print
        print('[SoundGames] Failed to fetch category "$cat": $fetchErr');
      }
    }

    all.shuffle();

    if (all.isEmpty) {
      throw Exception(
        'No questions could be loaded. '
            'Check Supabase RLS policies on assessment_questions '
            'and ensure all 5 task categories have at least $_nPerCategory rows.',
      );
    }

    return all;
  }

  /// Gets the currently active child profile for the logged-in parent.
  Future<Map<String, dynamic>?> getCurrentChild() async {
    final user = authService.currentUser;
    if (user == null) return null;
    return await supabase
        .from('children')
        .select()
        .eq('parent_id', user.id)
        .maybeSingle();
  }

  /// Generates a public URL for audio assets stored in Supabase Storage.
  String? getAudioUrl(String? filename) {
    if (filename == null) return null;
    return supabase.storage
        .from('assessment-audio')
        .getPublicUrl(filename);
  }

  // ── Session lifecycle ─────────────────────────────────────

  /// Initializes a new assessment session record in Supabase.
  Future<String> startSession() async {
    final child = await getCurrentChild();

    final res = await supabase.from('assessment_sessions').insert({
      'child_name': child?['name'],
      'age': child?['age'],
      'child_id': child?['id'],
      'created_at': DateTime.now().toUtc().toIso8601String(),
    }).select('id').single();

    return res['id'] as String;
  }

  /// Saves an individual question response during the quiz.
  Future<void> saveResult({
    required String sessionId,
    required AssessmentResult result,
  }) async {
    await supabase.from('assessment_results').insert({
      'session_id': sessionId,
      'question_id': result.questionId,
      'task_category': result.taskCategory,
      'is_correct': result.isCorrect,
      'response_time_ms': result.responseTimeMs,
      'child_answer': result.childAnswer,
    });
  }

  /// Finalizes the session, calculates the score, and updates the record.
  Future<ScoreResult> completeSession({
    required String sessionId,
    required List<AssessmentResult> results,
    int? sessionDurationMs,
  }) async {
    final score = _scoreSession(results);

    await supabase.from('assessment_sessions').update({
      'completed_at': DateTime.now().toUtc().toIso8601String(),
      'total_score': score.totalScore,
      'risk_level': score.riskLevel,
      'score_breakdown': score.scoreBreakdown,
      'session_duration_ms': sessionDurationMs ?? 0,
    }).eq('id', sessionId);

    return score;
  }

  // ── Scoring engine ────────────────────────────────────────

  ScoreResult _scoreSession(List<AssessmentResult> results) {
    double weightedScore = 0;
    double maxScore = 0;
    final breakdown = <String, dynamic>{};

    for (final entry in _taskWeights.entries) {
      final cat = entry.key;
      final weight = entry.value;
      final catResults = results.where((r) => r.taskCategory == cat).toList();
      if (catResults.isEmpty) continue;

      int correct = 0;
      for (final r in catResults) {
        maxScore += weight * 100;
        if (r.isCorrect) {
          final t = r.responseTimeMs / _normalResponseMs;
          final tFactor =
          t <= 1.0 ? 1.0 : (1.0 - (t - 1.0) * 0.15).clamp(0.5, 1.0);
          weightedScore += weight * 100 * tFactor;
          correct++;
        }
      }

      breakdown[cat] = {
        'correct': correct,
        'total': catResults.length,
        'pct': (correct / catResults.length * 100).roundToDouble(),
      };
    }

    final pct = maxScore > 0
        ? double.parse((weightedScore / maxScore * 100).toStringAsFixed(1))
        : 0.0;

    return _getRiskBand(pct, breakdown);
  }

  ScoreResult _getRiskBand(double pct, Map<String, dynamic> breakdown) {
    if (pct >= 70) {
      return ScoreResult(
        totalScore: pct,
        riskLevel: 'low_risk',
        riskLabel: 'Low Risk',
        riskEmoji: '🟢',
        interpretation: 'Child shows age-appropriate phonological awareness.',
        scoreBreakdown: breakdown,
      );
    } else if (pct >= 40) {
      return ScoreResult(
        totalScore: pct,
        riskLevel: 'at_risk',
        riskLabel: 'At Risk',
        riskEmoji: '🟡',
        interpretation:
        'Some phonological awareness gaps. Monitor closely and provide targeted support.',
        scoreBreakdown: breakdown,
      );
    } else {
      return ScoreResult(
        totalScore: pct,
        riskLevel: 'high_risk',
        riskLabel: 'High Risk',
        riskEmoji: '🔴',
        interpretation:
        'Significant deficits detected. Strong dyslexia indicators. Recommend specialist evaluation.',
        scoreBreakdown: breakdown,
      );
    }
  }
}

final phonologicalAssessmentService = PhonologicalAssessmentService();