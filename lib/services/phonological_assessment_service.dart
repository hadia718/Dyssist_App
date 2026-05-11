import 'dart:async';
import '../services/supabase_client.dart';
import '../services/auth_service.dart';
import 'assessment_models.dart';
import 'notification_service.dart';

// ── Service ───────────────────────────────────────────────────

class PhonologicalAssessmentService {

  static const _nPerCategory = 2;
  static const _normalResponseMs = 4000;

  static const _taskWeights = {
    'rhyme_detection': 1.0,
    'initial_sound': 1.0,
    'blending': 1.5,
    'segmentation': 1.5,
    'deletion': 2.0,
  };

  // ── Fetch questions ───────────────────────────────────────

  Future<List<AssessmentQuestion>> fetchSessionQuestions() async {
    final List<AssessmentQuestion> all = [];
    for (final cat in _taskWeights.keys) {
      final res = await supabase
          .from('assessment_questions')
          .select()
          .eq('task_category', cat)
          .limit(12);

      final rows = (res as List).map((e) {
        final q = AssessmentQuestion.fromMap(e as Map<String, dynamic>);
        return q;
      }).toList();

      rows.shuffle();
      all.addAll(rows.take(_nPerCategory));
    }
    all.shuffle();
    return all;
  }

// Add this public method:
  Future<Map<String, dynamic>?> getCurrentChild() async {
    final user = authService.currentUser;
    if (user == null) return null;
    return await supabase
        .from('children')
        .select()
        .eq('parent_id', user.id)
        .maybeSingle();
  }

  String? getAudioUrl(String? filename) {
    if (filename == null) return null;
    return supabase.storage
        .from('assessment-audio')
        .getPublicUrl(filename);
  }

  // ── Session lifecycle ─────────────────────────────────────

  Future<String> startSession() async {
    final child = await _getCurrentChild();

    final res = await supabase.from('assessment_sessions').insert({
      'child_name': child?['name'],
      'age': child?['age'],
      'child_id': child?['id'],
    }).select('id').single();

    return res['id'] as String;
  }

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

  Future<ScoreResult> completeSession({
    required String sessionId,
    required List<AssessmentResult> results,
  }) async {
    final score = _scoreSession(results);

    await supabase.from('assessment_sessions').update({
      'completed_at': DateTime.now().toIso8601String(),
      'total_score': score.totalScore,
      'risk_level': score.riskLevel,
      'score_breakdown': score.scoreBreakdown,
    }).eq('id', sessionId);

    // Fire-and-forget notification to parent + all teachers
    NotificationService.sendAssessmentNotification(
      assessmentType: 'Sound Games',
      score: score.totalScore.round(),
      riskLevel: score.riskLabel,
    );

    return score;
  }

  // ── Scoring engine (mirrors Python notebook) ──────────────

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
          final tFactor = t <= 1.0 ? 1.0 : (1.0 - (t - 1.0) * 0.15).clamp(0.5, 1.0);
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

  // ── Helper ────────────────────────────────────────────────

  Future<Map<String, dynamic>?> _getCurrentChild() async {
    final user = authService.currentUser;
    if (user == null) return null;
    return await supabase
        .from('children')
        .select()
        .eq('parent_id', user.id)
        .maybeSingle();
  }
}

final phonologicalAssessmentService = PhonologicalAssessmentService();