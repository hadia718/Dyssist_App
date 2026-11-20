// lib/services/sound_detective_storage_service.dart
//
// Storage service for the "Sound Detective" phonological-awareness
// activity. Mirrors SoundSmashStorageService's pattern (session ->
// attempts -> complete), centralizing all Supabase access here instead
// of inline calls in the widget — per the shared-schema doc's explicit
// instruction to route everything through a dedicated
// SoundDetectiveStorageService.
//
// Content shape, per the v3 design doc:
//   Level 1 (10 words): items 1-5 counting, items 6-10 isolation.
//     Single flat pool — both tasks are rule-derived from the same
//     word_phonemes data, no word needs special marking.
//   Level 2 (10 words): items 1-4 scanning, items 5-10 deletion
//     (final + blend-initial, mixed). Single flat pool — deletion
//     position is rule-derived (always last / always first).
//   Level 3 (10 words): items 1-2 structural scan, items 3-4 bridge
//     deletion, items 5-7 internal deletion, items 8-10 substitution.
//     THIS is where words are NOT interchangeable — internal deletion
//     needs a word with target_position set, substitution needs a word
//     with activity_word_options rows. Fetching 10 random rows from the
//     flat level-3 pool (the previous implementation's approach) can
//     hand an internal-deletion slot a word with no target_position, or
//     a substitution slot a word with no valid results — so level 3 is
//     fetched as three separate sub-pools and assembled in a fixed
//     order that matches the item plan built in the screen.

import 'package:flutter/foundation.dart';
import 'activity_progress_service.dart';
import 'activity_service.dart';
import 'skill_tags.dart';
import 'supabase_client.dart';
import 'activity_run_log.dart';

// ═══════════════════════════════════════════════════════════════════
// DATA MODELS
// ═══════════════════════════════════════════════════════════════════

class SdPhoneme {
  final int position; // 1-based order within the word
  final String graphemeText;
  final String ipaSymbol;
  final String? audioIsolatedUrl;
  final String? audioHeldUrl;
  final bool isElongatable;

  const SdPhoneme({
    required this.position,
    required this.graphemeText,
    required this.ipaSymbol,
    required this.audioIsolatedUrl,
    required this.audioHeldUrl,
    required this.isElongatable,
  });
}

/// One valid substitution result for a target word (e.g. for 'cat':
/// 'hat', 'bat', 'mat', 'rat' are each a separate row). All rows
/// fetched here are valid answers (is_correct = true) per the schema
/// doc's Sound-Detective convention for activity_word_options — there
/// are no decoys stored in the DB for this activity. Decoy *letters*
/// (not words) are generated at runtime by the screen from this data.
class SdSubstitutionOption {
  final String optionWordId;
  final String optionWordText;
  final String? audioNormalUrl;
  final int position;

  const SdSubstitutionOption({
    required this.optionWordId,
    required this.optionWordText,
    required this.audioNormalUrl,
    required this.position,
  });
}

class SdWord {
  final String activityWordId; // activity_words.id — the actual FK target
  // for activity_word_options, NOT word_id. (Using word_id here was a bug
  // in the previous implementation.)
  final String wordId; // words.id
  final String wordText;
  final String ipaTranscription;
  final String? audioNormalUrl;
  final String? imageUrl; // nullable — most words won't have one yet
  final int? targetPosition; // internal-deletion OR substitution target
  final List<SdPhoneme> phonemes; // ordered by position
  final List<SdSubstitutionOption> substitutionOptions;

  const SdWord({
    required this.activityWordId,
    required this.wordId,
    required this.wordText,
    required this.ipaTranscription,
    required this.audioNormalUrl,
    required this.imageUrl,
    required this.targetPosition,
    required this.phonemes,
    required this.substitutionOptions,
  });
}

class SoundDetectiveStorageService {
  static const String activityCode = 'sound_detective';

  /// Mirrors Sound Smash's convention: age_band reflects the level's
  /// designed target band, not the child's real age. Level unlock is
  /// skill-based (per-category thresholds), never age-gated.
  static String ageBandForLevel(int level) {
    switch (level) {
      case 1:
        return '5-6';
      case 2:
        return '7-8';
      case 3:
        return '9-10';
      default:
        return '5-6';
    }
  }

  static Future<String?> getActivityId() {
    return ActivityProgressService.getActivityId(activityCode);
  }

  // ═══════════════════════════════════════════════════════════════
  // FETCH WORDS FOR LEVEL
  // ═══════════════════════════════════════════════════════════════

  static Future<List<SdWord>> fetchLevelWords({
    required String childId,
    required String activityId,
    required int levelNumber,
  }) async {
    final excludedWordIds = await _getLastSessionWordIds(
      childId: childId,
      activityId: activityId,
      levelNumber: levelNumber,
    );

    final allWords = await _fetchRawWords(
      activityId: activityId,
      levelNumber: levelNumber,
    );

    if (allWords.isEmpty) return [];

    if (levelNumber != 3) {
      // Level 1 & 2: single flat pool, every task is rule-derived, so
      // any 10 words from the level's bank work for any item.
      return _pickPool(allWords, excludedWordIds, 10);
    }

    // Level 3: three content-distinct sub-pools.
    //  - substitution: has stored valid-result options
    //  - internal deletion: has a stored target_position, no options
    //  - general (scan + bridge deletion): neither
    final substitutionPool =
    allWords.where((w) => w.substitutionOptions.isNotEmpty).toList();
    final internalPool = allWords
        .where((w) => w.targetPosition != null && w.substitutionOptions.isEmpty)
        .toList();
    final generalPool = allWords
        .where((w) => w.targetPosition == null && w.substitutionOptions.isEmpty)
        .toList();

    // Order matters here: the screen consumes this list positionally —
    // [0,1] = structural scan, [2,3] = bridge deletion, [4,5,6] =
    // internal deletion, [7,8,9] = substitution.
    final general4 = _pickPool(generalPool, excludedWordIds, 4);
    final internal3 = _pickPool(internalPool, excludedWordIds, 3);
    final substitution3 = _pickPool(substitutionPool, excludedWordIds, 3);

    return [...general4, ...internal3, ...substitution3];
  }

  static List<SdWord> _pickPool(
      List<SdWord> pool,
      List<String> excludedWordIds,
      int count,
      ) {
    List<SdWord> candidates =
    pool.where((w) => !excludedWordIds.contains(w.wordId)).toList();

    // Fall back to the full (un-excluded) pool if excluding the last
    // session would leave too few words to fill the slot — same
    // fallback convention used in Sound Smash / Pattern Detective.
    if (candidates.length < count) {
      candidates = List.from(pool);
    }

    candidates.shuffle();

    if (candidates.length < count) {
      // Content pool for this sub-category is smaller than the item
      // count it needs to fill (shouldn't happen with the documented
      // 50/17/10-word banks, but never crash the round over it) — pad
      // by repeating words rather than leaving slots empty.
      final padded = <SdWord>[];
      int i = 0;
      while (padded.length < count && candidates.isNotEmpty) {
        padded.add(candidates[i % candidates.length]);
        i++;
      }
      return padded;
    }

    return candidates.take(count).toList();
  }

  static Future<List<String>> _getLastSessionWordIds({
    required String childId,
    required String activityId,
    required int levelNumber,
  }) async {
    try {
      final recentSessionRes = await supabase
          .from('activity_sessions')
          .select('id')
          .eq('child_id', childId)
          .eq('activity_id', activityId)
          .eq('level_number', levelNumber)
          .not('completed_at', 'is', null)
          .order('completed_at', ascending: false)
          .limit(1);

      if (recentSessionRes.isEmpty) return [];

      final sessionId = recentSessionRes[0]['id'].toString();

      final attempts = await supabase
          .from('activity_attempts')
          .select('word_id')
          .eq('session_id', sessionId);

      return (attempts as List)
          .map((a) => a['word_id']?.toString())
          .whereType<String>()
          .toList();
    } catch (e) {
      debugPrint('Error fetching last Sound Detective session word_ids: $e');
      return [];
    }
  }

  static Future<List<SdWord>> _fetchRawWords({
    required String activityId,
    required int levelNumber,
  }) async {
    List<Map<String, dynamic>> rows = [];
    try {
      final response = await supabase
          .from('activity_words')
          .select('''
            id,
            word_id,
            target_position,
            words:word_id (
              id,
              word_text,
              ipa_transcription,
              audio_normal_url,
              image_url,
              word_phonemes (
                position,
                grapheme_text,
                phonemes (
                  ipa_symbol,
                  audio_isolated_url,
                  audio_held_url,
                  is_elongatable
                )
              )
            )
          ''')
          .eq('activity_id', activityId)
          .eq('level_number', levelNumber);
      rows = (response as List).cast<Map<String, dynamic>>();
    } catch (e) {
      debugPrint('Error fetching Sound Detective level $levelNumber words: $e');
      return [];
    }

    if (rows.isEmpty) return [];

    // Batch-fetch substitution options for every row in ONE query
    // (keyed by activity_words.id, the correct FK — not word_id, which
    // is what the previous implementation incorrectly queried against).
    Map<String, List<SdSubstitutionOption>> optionsByActivityWordId = {};
    if (levelNumber == 3) {
      final activityWordIds = rows.map((r) => r['id'].toString()).toList();
      optionsByActivityWordId = await _fetchSubstitutionOptions(activityWordIds);
    }

    final List<SdWord> result = [];
    for (final row in rows) {
      final wordData = row['words'];
      if (wordData == null) continue;

      final String activityWordId = row['id'].toString();
      final String wordId = wordData['id'].toString();

      final rawPhonemes = List<dynamic>.from(
        (wordData['word_phonemes'] as List?) ?? [],
      );
      if (rawPhonemes.isEmpty) continue; // malformed content, skip defensively

      final phonemes = rawPhonemes.map((p) {
        final phonemeInfo = p['phonemes'] as Map<String, dynamic>?;
        return SdPhoneme(
          position: (p['position'] as num?)?.toInt() ?? 0,
          graphemeText: p['grapheme_text']?.toString() ?? '',
          ipaSymbol: phonemeInfo?['ipa_symbol']?.toString() ?? '',
          audioIsolatedUrl: phonemeInfo?['audio_isolated_url']?.toString(),
          audioHeldUrl: phonemeInfo?['audio_held_url']?.toString(),
          isElongatable: phonemeInfo?['is_elongatable'] as bool? ?? false,
        );
      }).toList()
        ..sort((a, b) => a.position.compareTo(b.position));

      result.add(SdWord(
        activityWordId: activityWordId,
        wordId: wordId,
        wordText: wordData['word_text']?.toString() ?? '',
        ipaTranscription: wordData['ipa_transcription']?.toString() ?? '',
        audioNormalUrl: wordData['audio_normal_url']?.toString(),
        imageUrl: wordData['image_url']?.toString(),
        targetPosition: row['target_position'] == null
            ? null
            : int.tryParse(row['target_position'].toString()),
        phonemes: phonemes,
        substitutionOptions: optionsByActivityWordId[activityWordId] ?? const [],
      ));
    }

    return result;
  }

  static Future<Map<String, List<SdSubstitutionOption>>> _fetchSubstitutionOptions(
      List<String> activityWordIds,
      ) async {
    if (activityWordIds.isEmpty) return {};
    try {
      final res = await supabase
          .from('activity_word_options')
          .select('''
            activity_word_id,
            position,
            option_word_id,
            is_correct,
            words:option_word_id (
              id,
              word_text,
              audio_normal_url
            )
          ''')
          .inFilter('activity_word_id', activityWordIds)
          .eq('is_correct', true); // Sound Detective's convention: only
      // valid results are ever stored for this activity (see schema
      // doc — unlike Sound Smash's decoy convention on the same table).

      final Map<String, List<SdSubstitutionOption>> grouped = {};
      for (final row in (res as List)) {
        final optWord = row['words'] as Map<String, dynamic>?;
        if (optWord == null) continue;
        final key = row['activity_word_id'].toString();
        grouped.putIfAbsent(key, () => []).add(SdSubstitutionOption(
          optionWordId: optWord['id'].toString(),
          optionWordText: optWord['word_text']?.toString() ?? '',
          audioNormalUrl: optWord['audio_normal_url']?.toString(),
          position: (row['position'] as num?)?.toInt() ?? 1,
        ));
      }
      for (final list in grouped.values) {
        list.sort((a, b) => a.position.compareTo(b.position));
      }
      return grouped;
    } catch (e) {
      debugPrint('Error fetching Sound Detective substitution options: $e');
      return {};
    }
  }

  // ═══════════════════════════════════════════════════════════════
  // SESSION LIFECYCLE
  // ═══════════════════════════════════════════════════════════════

  static Future<String?> startSession({
    required String? childId,
    required String activityId,
    required int levelNumber,
    required int totalRounds,
  }) async {
    if (childId == null || childId.isEmpty) return null;
    try {
      final response = await supabase
          .from('activity_sessions')
          .insert({
        'child_id': childId,
        'activity_id': activityId,
        'level_number': levelNumber,
        'age_band': ageBandForLevel(levelNumber),
        'started_at': DateTime.now().toUtc().toIso8601String(),
        'total_rounds': totalRounds,
      })
          .select('id')
          .single();
      final startedId = response['id'] as String?;
      ActivityRunLog.start(startedId);
      return startedId;
    } catch (e) {
      debugPrint('Error starting Sound Detective session: $e');
      return null;
    }
  }

  static Future<void> logAttempt({
    required String? sessionId,
    required String wordId,
    required String skillTag,
    required String targetText,
    required bool wasCorrect,
    required bool usedHint,
    String? selectedAnswer,
    int? responseTimeMs,
  }) async {
    if (sessionId == null) return;
    try {
      await ActivityService.logAttempt(
        sessionId: sessionId,
        wordId: wordId,
        skillTag: skillTag,
        targetText: targetText,
        wasCorrect: wasCorrect,
        selectedAnswer: selectedAnswer ?? '',
        responseTimeMs: responseTimeMs ?? 0,
        usedHint: usedHint,
      );
    } catch (e) {
      debugPrint('Error logging Sound Detective attempt: $e');
    }
  }

  /// [passed] must already reflect the per-category gating rule (every
  /// category clears its own threshold) — computed by the screen, since
  /// that's where the item plan and per-category tallies live. This
  /// method just persists the outcome; accuracy_percent/score are still
  /// stored for reference/display, exactly as the design doc specifies,
  /// but are NOT what gates level-unlock.
  static Future<void> completeSession({
    required String? sessionId,
    required int correctCount,
    required int totalRounds,
    required bool passed,
  }) async {
    if (sessionId == null) return;
    try {
      final accuracy = totalRounds > 0 ? (correctCount / totalRounds * 100) : 0.0;
      await supabase.from('activity_sessions').update({
        'completed_at': DateTime.now().toUtc().toIso8601String(),
        'correct_count': correctCount,
        'score': correctCount,
        'accuracy_percent': accuracy,
        'passed': passed,
      }).eq('id', sessionId);
    } catch (e) {
      debugPrint('Error completing Sound Detective session: $e');
    }
  }
}