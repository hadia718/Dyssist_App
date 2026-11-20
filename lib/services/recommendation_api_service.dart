// lib/services/recommendation_api_service.dart
//
// Client for the Recommendation Engine.
//
//   GET  /recommendation/{child_id}   what to practise next (cached row)
//   POST /recommendation/refresh      recompute, after a session completes
//   POST /explain                     the "Why?" text, on demand
//
// Follows the same shape as the RAN / Writing Helper clients: one static
// class, a base URL from AppConfig, a friendly message on every failure.
//
// Two rules from the shared contract are enforced here rather than left to
// each caller:
//
//   1. The app never computes a recommendation. It reads a row that the
//      backend computed on session completion. Opening a dashboard is not a
//      trigger.
//   2. Every number shown to a parent comes from `metrics` on that row. The
//      "Why?" popup is handed the same object the card was built from, so a
//      card can never disagree with its own explanation.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import 'skill_tags.dart';
import 'supabase_client.dart';

/// Display name for an `activities.code`. Mirrors ACTIVITY_NAMES in
/// ran_api/recommendation.py.
String activityDisplayName(String code) => switch (code) {
      'sound_smash' => 'Sound Smash',
      'sound_detective' => 'Sound Detective',
      'letter_trace' => 'Letter Trace',
      'pattern_detective' => 'Pattern Detective',
      'monster_names' => 'Monster Names',
      'beat_your_score' => 'Beat Your Score',
      'word_machine' => 'Word Machine',
      'word_vines' => 'Word Vines',
      'sound_to_spell' => 'Sound to Spell',
      'sight_word_flash' => 'Sight Word Flash',
      'rhyme_match' => 'Rhyme Match',
      'odd_one_out' => 'Odd One Out',
      'fill_the_blank' => 'Fill the Blank',
      'reading_time' => 'Reading Time',
      _ => code
          .split('_')
          .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
          .join(' '),
    };

/// The three states a recommendation can be in. All three are normal, and
/// all three need a real card — without that, a brand-new child sees either
/// an empty box or a false "needs practice" claim.
enum RecommendationStatus {
  /// A skill is below the practice threshold, with enough evidence behind it.
  ok,

  /// Not enough attempts on any one skill yet. A new child lands here.
  insufficientData,

  /// Nothing is below the mastery threshold. There is genuinely nothing to fix.
  allMastered;

  static RecommendationStatus parse(String? raw) => switch (raw) {
        'ok' => RecommendationStatus.ok,
        'all_mastered' => RecommendationStatus.allMastered,
        _ => RecommendationStatus.insufficientData,
      };
}

/// The numbers a recommendation was built from.
///
/// These travel with the recommendation on purpose. A bare "52%" invites
/// "out of what?", and the honest answer has to come from a stored figure
/// rather than from a model's guess.
class RecommendationMetrics {
  final int? accuracy;
  final int? masteryScore;
  final int? independentAccuracy;
  final int? hintRate;
  final int? trendDelta;
  final double confidence;
  final double priorityScore;
  final int attemptsCounted;

  /// Machine-readable window, e.g. 'last_20_attempts'.
  final String window;
  final DateTime? lastAttemptAt;

  /// The raw object, so the "Why?" popup can show exactly what the model saw.
  final Map<String, dynamic> raw;

  const RecommendationMetrics({
    this.accuracy,
    this.masteryScore,
    this.independentAccuracy,
    this.hintRate,
    this.trendDelta,
    this.confidence = 0,
    this.priorityScore = 0,
    this.attemptsCounted = 0,
    this.window = SkillBands.skillWindowLabel,
    this.lastAttemptAt,
    this.raw = const {},
  });

  factory RecommendationMetrics.fromJson(Map<String, dynamic>? j) {
    if (j == null) return const RecommendationMetrics();
    return RecommendationMetrics(
      accuracy: (j['accuracy'] as num?)?.toInt(),
      masteryScore: (j['mastery_score'] as num?)?.toInt(),
      independentAccuracy: (j['independent_accuracy'] as num?)?.toInt(),
      hintRate: (j['hint_rate'] as num?)?.toInt(),
      trendDelta: (j['trend_delta'] as num?)?.toInt(),
      confidence: (j['confidence'] as num?)?.toDouble() ?? 0,
      priorityScore: (j['priority_score'] as num?)?.toDouble() ?? 0,
      attemptsCounted: (j['attempts_counted'] as num?)?.toInt() ?? 0,
      window: j['window'] as String? ?? SkillBands.skillWindowLabel,
      lastAttemptAt: DateTime.tryParse(j['last_attempt_at']?.toString() ?? ''),
      raw: j,
    );
  }

  /// The window in words, for parent-facing copy: "their last 20 tries".
  String get windowPhrase {
    final n = attemptsCounted;
    if (n <= 0) return SkillBands.skillWindowPhrase;
    return 'their last $n ${n == 1 ? 'try' : 'tries'} at this skill';
  }

  /// "52% of their last 20 tries" — the only form a percentage should ever
  /// be shown in.
  String? get accuracySentence {
    final a = accuracy;
    if (a == null) return null;
    return '$a% of $windowPhrase';
  }
}

/// One game on the child's learning path, with the reason it is there.
///
/// Built by the backend from stored figures: weak skills first, then skills
/// still developing, then the most important skills not yet measured. The
/// [reason] is safe to show a parent verbatim.
class LearningPathStop {
  final String activityCode;
  final String activityName;
  final int levelNumber;
  final String? skillDisplay;

  /// 'needs_practice' | 'keep_practising' | 'core_skill' | 'daily_reading'
  final String kind;
  final int? accuracy;
  final int? masteryScore;
  final int? independentAccuracy;
  final int? hintRate;
  final int? trendDelta;
  final double confidence;
  final double priorityScore;
  final int attemptsCounted;
  final String reason;

  const LearningPathStop({
    required this.activityCode,
    required this.activityName,
    this.levelNumber = 1,
    this.skillDisplay,
    this.kind = 'core_skill',
    this.accuracy,
    this.masteryScore,
    this.independentAccuracy,
    this.hintRate,
    this.trendDelta,
    this.confidence = 0,
    this.priorityScore = 0,
    this.attemptsCounted = 0,
    this.reason = '',
  });

  factory LearningPathStop.fromJson(Map<String, dynamic> j) => LearningPathStop(
        activityCode: j['activity_code']?.toString() ?? '',
        activityName: j['activity_name']?.toString() ?? '',
        levelNumber: (j['level_number'] as num?)?.toInt() ?? 1,
        skillDisplay: j['skill_display'] as String?,
        kind: j['kind'] as String? ?? 'core_skill',
        accuracy: (j['accuracy'] as num?)?.toInt(),
        masteryScore: (j['mastery_score'] as num?)?.toInt(),
        independentAccuracy: (j['independent_accuracy'] as num?)?.toInt(),
        hintRate: (j['hint_rate'] as num?)?.toInt(),
        trendDelta: (j['trend_delta'] as num?)?.toInt(),
        confidence: (j['confidence'] as num?)?.toDouble() ?? 0,
        priorityScore: (j['priority_score'] as num?)?.toDouble() ?? 0,
        attemptsCounted: (j['attempts_counted'] as num?)?.toInt() ?? 0,
        reason: j['reason'] as String? ?? '',
      );

  bool get needsPractice => kind == 'needs_practice';

  /// Short tag for the parent list: "Needs practice", "Keep practising",
  /// "Core skill".
  String get kindLabel => switch (kind) {
        'needs_practice' => 'Needs practice',
        'keep_practising' => 'Keep practising',
        'daily_reading' => 'Reading time',
        _ => 'Core skill',
      };
}

/// One cached recommendation, exactly as the backend computed it.
class Recommendation {
  final String? id;
  final String childId;
  final RecommendationStatus status;

  /// Registry tag. Never rendered raw — use [skillDisplay].
  final String? skillTag;
  final String? skillDisplay;

  final String? activityCode;
  final String? activityName;
  final int? levelNumber;

  final String? reasonShort;
  final String? reasonDetail;
  final RecommendationMetrics metrics;
  final DateTime? computedAt;

  const Recommendation({
    this.id,
    required this.childId,
    required this.status,
    this.skillTag,
    this.skillDisplay,
    this.activityCode,
    this.activityName,
    this.levelNumber,
    this.reasonShort,
    this.reasonDetail,
    this.metrics = const RecommendationMetrics(),
    this.computedAt,
  });

  /// The empty state a child gets before they have played enough.
  factory Recommendation.insufficient(String childId) => Recommendation(
        childId: childId,
        status: RecommendationStatus.insufficientData,
        reasonShort: 'Not enough practice yet to suggest anything.',
      );

  factory Recommendation.fromJson(Map<String, dynamic> j) => Recommendation(
        id: j['id']?.toString(),
        childId: j['child_id']?.toString() ?? '',
        status: RecommendationStatus.parse(j['status'] as String?),
        skillTag: j['skill_tag'] as String?,
        // Resolved server-side from the registry; the local table is the
        // fallback for the direct-from-Supabase read below, which has no
        // display name to hand.
        skillDisplay: j['skill_display'] as String? ??
            (j['skill_tag'] == null
                ? null
                : SkillTags.displayName(j['skill_tag'] as String?)),
        activityCode: j['activity_code'] as String?,
        activityName: j['activity_name'] as String?,
        levelNumber: (j['level_number'] as num?)?.toInt(),
        reasonShort: j['reason_short'] as String?,
        reasonDetail: j['reason_detail'] as String?,
        metrics: RecommendationMetrics.fromJson(
            j['metrics'] as Map<String, dynamic>?),
        computedAt: DateTime.tryParse(j['computed_at']?.toString() ?? ''),
      );

  /// The ordered games for the child's learning path. Empty on rows
  /// computed before the path existed.
  List<LearningPathStop> get learningPath => [
        for (final p in (metrics.raw['learning_path'] as List? ?? const []))
          if (p is Map<String, dynamic>) LearningPathStop.fromJson(p),
      ].where((p) => p.activityCode.isNotEmpty).toList();

  bool get hasSuggestion =>
      status == RecommendationStatus.ok && activityCode != null;

  /// A row older than a week is still shown — with its date. Stale but
  /// honest beats blank.
  bool get isStale {
    final at = computedAt;
    if (at == null) return false;
    return DateTime.now().difference(at) > const Duration(days: 7);
  }

  /// "Sound Smash, Level 2"
  String get activityLabel {
    final name = activityName ?? activityCode ?? 'Practice';
    final level = levelNumber;
    return level == null ? name : '$name, Level $level';
  }
}

class RecommendationApiService {
  RecommendationApiService._();

  static String get _baseUrl => AppConfig.apiBaseUrl;

  /// The API requires the signed-in user's access token on every
  /// recommendation call (parent of the child, or a linked teacher).
  static Map<String, String> _authHeaders() => {
        'Content-Type': 'application/json',
        'Authorization':
            'Bearer ${supabase.auth.currentSession?.accessToken ?? ''}',
      };

  static const Duration _timeout = Duration(seconds: 30);
  static const Duration _refreshTimeout = Duration(seconds: 8);

  /// The child's current recommendation.
  ///
  /// Reads the cached row and never recomputes. If the API can't be reached
  /// — Render cold start, no signal — this falls back to reading the same
  /// cached row straight from Supabase, so a parent still sees the last
  /// known suggestion rather than an error. That is a read of the identical
  /// row, not a second calculation: nothing in the app ever recomputes a
  /// recommendation.
  static Future<Recommendation> fetch(String childId) async {
    if (childId.isEmpty) return Recommendation.insufficient(childId);

    try {
      final response = await http
          .get(
            Uri.parse('$_baseUrl/recommendation/$childId'),
            headers: _authHeaders(),
          )
          .timeout(_timeout);

      if (response.statusCode == 200) {
        return Recommendation.fromJson(
            jsonDecode(response.body) as Map<String, dynamic>);
      }
      debugPrint('[Recommendation] GET returned ${response.statusCode}');
    } catch (e) {
      debugPrint('[Recommendation] GET failed: $e');
    }

    return _fetchCachedFromSupabase(childId);
  }

  /// Direct read of `child_recommendations`. RLS limits this to the parent's
  /// own children, and the table is read-only from the app — the backend is
  /// its sole writer.
  static Future<Recommendation> _fetchCachedFromSupabase(String childId) async {
    try {
      final row = await supabase
          .from('child_recommendations')
          .select()
          .eq('child_id', childId)
          .maybeSingle();
      if (row == null) return Recommendation.insufficient(childId);
      return Recommendation.fromJson(row);
    } catch (e) {
      debugPrint('[Recommendation] cached read failed: $e');
      return Recommendation.insufficient(childId);
    }
  }

  /// Everything the AI Insights tab shows: every skill, practice habits,
  /// per-game results, assessments and achievements. Read-only, built by the
  /// backend from saved rows. Null when the API can't be reached.
  static Future<Map<String, dynamic>?> insights(String childId) async {
    if (childId.isEmpty) return null;
    try {
      final response = await http
          .get(
            Uri.parse('$_baseUrl/insights/$childId'),
            headers: _authHeaders(),
          )
          .timeout(_timeout);
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      debugPrint('[Insights] GET returned ${response.statusCode}');
    } catch (e) {
      debugPrint('[Insights] GET failed: $e');
    }
    return null;
  }

  /// Recompute after a session completes. Callers may await this so a dashboard
  /// opened immediately afterwards sees the freshly computed recommendation.
  ///
  /// Call this *after* Adaptive Difficulty has written unlocked_level, so
  /// the recommendation is never computed against a stale unlocked level.
  /// It never throws. A failed/slow backend leaves the previous cached
  /// recommendation available, while successful refreshes are visible immediately.
  static Future<void> refresh(String childId) async {
    if (childId.isEmpty) return;
    try {
      final response = await http
          .post(
            Uri.parse('$_baseUrl/recommendation/refresh'),
            headers: _authHeaders(),
            body: jsonEncode({'child_id': childId}),
          )
          .timeout(_refreshTimeout);
      if (response.statusCode != 200) {
        debugPrint('[Recommendation] refresh returned ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('[Recommendation] refresh failed (ignored): $e');
    }
  }

  /// The longer "Why?" text, optionally answering a parent's follow-up.
  ///
  /// This explains the stored row; it does not recompute anything. The
  /// returned [ExplainResult.metricsUsed] is the same metrics object the
  /// card was built from, which is what makes the explanation auditable.
  static Future<ExplainResult> explain({
    String? recommendationId,
    String? childId,
    String? question,
    String? activityCode,
    List<Map<String, String>> history = const [],
  }) async {
    assert(recommendationId != null || childId != null,
        'Provide recommendationId or childId');

    try {
      final response = await http
          .post(
            Uri.parse('$_baseUrl/explain'),
            headers: _authHeaders(),
            body: jsonEncode({
              'recommendation_id': recommendationId,
              'child_id': childId,
              'question': question,
              'activity_code': activityCode,
              // Earlier turns of the same popup, oldest first.
              'history': history,
            }),
          )
          .timeout(_timeout);

      if (response.statusCode == 200) {
        return ExplainResult.fromJson(
            jsonDecode(response.body) as Map<String, dynamic>);
      }
      throw RecommendationApiException(
        'Server returned ${response.statusCode}',
        statusCode: response.statusCode,
      );
    } on RecommendationApiException {
      rethrow;
    } catch (e) {
      throw RecommendationApiException('Network error: $e');
    }
  }
}

/// The teacher's class-level AI explanation and follow-up answers.
///
/// Same rule as [RecommendationApiService.explain]: the backend hands the
/// model only stored figures from every child's recommendation.
class ClassExplainService {
  ClassExplainService._();

  static Future<String> ask({
    String? question,
    List<Map<String, String>> history = const [],
    Set<String>? childIds,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse('${AppConfig.apiBaseUrl}/class-explain'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization':
                  'Bearer ${supabase.auth.currentSession?.accessToken ?? ''}',
            },
            body: jsonEncode({
              'question': question,
              'history': history,
              if (childIds != null) 'child_ids': childIds.toList(),
            }),
          )
          .timeout(const Duration(seconds: 45));
      if (response.statusCode == 200) {
        final j = jsonDecode(response.body) as Map<String, dynamic>;
        return j['explanation'] as String? ?? '';
      }
      throw RecommendationApiException(
        'Server returned ${response.statusCode}',
        statusCode: response.statusCode,
      );
    } on RecommendationApiException {
      rethrow;
    } catch (e) {
      throw RecommendationApiException('Network error: $e');
    }
  }
}

class ExplainResult {
  final String explanation;

  /// The exact figures the explanation was generated from. Anything shown
  /// alongside the text has to come from here.
  final Map<String, dynamic> metricsUsed;
  final RecommendationStatus status;

  const ExplainResult({
    required this.explanation,
    this.metricsUsed = const {},
    this.status = RecommendationStatus.ok,
  });

  factory ExplainResult.fromJson(Map<String, dynamic> j) => ExplainResult(
        explanation: j['explanation'] as String? ?? '',
        metricsUsed:
            (j['metrics_used'] as Map<String, dynamic>?) ?? const {},
        status: RecommendationStatus.parse(j['status'] as String?),
      );
}

class RecommendationApiException implements Exception {
  final String message;
  final int? statusCode;

  const RecommendationApiException(this.message, {this.statusCode});

  /// Safe to show directly in the UI.
  String get friendlyMessage {
    if (statusCode != null) {
      return "The explanation isn't available right now. Try again in a moment.";
    }
    return "Couldn't connect right now. Check your internet and try again.";
  }

  @override
  String toString() => 'RecommendationApiException: $message';
}
