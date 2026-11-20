// lib/services/activity_service.dart
//
// Shared read/write layer for the 4-table activity schema used by every
// practice game (activities, activity_sessions, activity_attempts,
// activity_progress). New activities should import this instead of adding
// another bespoke *_storage_service.dart / another table.

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show debugPrint;

import 'recommendation_api_service.dart';
import 'skill_tags.dart';
import 'supabase_client.dart';
import 'activity_progress_service.dart';
import 'adaptive_difficulty_service.dart';
import 'activity_run_log.dart';

/// One sound inside a word, from `word_phonemes` joined to `phonemes`.
///
/// [grapheme] is the letter group that spells this sound *in this word*
/// ('c', 'sh', 'ck') — not simply the next letter, which is why the
/// breakdown is curated per word rather than derived from the spelling.
class WordSound {
  final int position;
  final String grapheme;
  final String ipaSymbol;
  final String displayLabel;

  /// Sounds that can be held (vowels, s, m, f...) have a stretched clip;
  /// stops and affricates (p, b, t, k) do not, and this is null for them.
  final bool isElongatable;
  final String? isolatedUrl;
  final String? heldUrl;

  const WordSound({
    required this.position,
    required this.grapheme,
    required this.ipaSymbol,
    required this.displayLabel,
    required this.isElongatable,
    this.isolatedUrl,
    this.heldUrl,
  });

  /// The clip to play for this sound: the stretched version when the sound
  /// can be held (easier to hear while blending), otherwise the plain one.
  String? get bestUrl {
    final held = heldUrl;
    if (isElongatable && held != null && held.isNotEmpty) return held;
    final iso = isolatedUrl;
    return (iso != null && iso.isNotEmpty) ? iso : null;
  }

  static String? _url(dynamic v) {
    final s = v as String?;
    return (s == null || s.isEmpty) ? null : s;
  }

  factory WordSound._fromRow(Map<String, dynamic> row) {
    final p = row['phonemes'] as Map<String, dynamic>?;
    return WordSound(
      position: (row['position'] as num?)?.toInt() ?? 0,
      grapheme: (row['grapheme_text'] as String?) ?? '',
      ipaSymbol: (p?['ipa_symbol'] as String?) ?? '',
      displayLabel: (p?['display_label'] as String?) ?? '',
      isElongatable: (p?['is_elongatable'] as bool?) ?? false,
      isolatedUrl: _url(p?['audio_isolated_url']),
      heldUrl: _url(p?['audio_held_url']),
    );
  }
}

/// A word from the shared bank, with everything needed to show AND sound it
/// out: the text, its whole-word recording, and its ordered sounds.
class BankWord {
  final String wordId;
  final String text;
  final String skillTag;

  /// Natural whole-word pronunciation. Null until the central batch audio
  /// step fills it in — the games treat that as "stay silent", never as an
  /// error.
  final String? audioUrl;

  /// The word's sounds in order. Empty when `word_phonemes` has no curated
  /// breakdown for this word yet.
  final List<WordSound> sounds;

  /// Elo-style difficulty rating, seeded by rung and updated after every
  /// attempt. Null for words not yet backfilled.
  final double? eloDifficulty;

  const BankWord({
    required this.wordId,
    required this.text,
    required this.skillTag,
    this.audioUrl,
    this.sounds = const [],
    this.eloDifficulty,
  });

  bool get hasWordAudio => audioUrl != null && audioUrl!.isNotEmpty;
  bool get hasSoundAudio => sounds.any((s) => s.bestUrl != null);

  /// Built from a `words` row fetched directly, rather than through an
  /// `activity_words` link (used for the words inside a passage).
  factory BankWord._fromWordRow(Map<String, dynamic> w) {
    final rawSounds = (w['word_phonemes'] as List?) ?? const [];
    final sounds = rawSounds
        .map((s) => WordSound._fromRow(s as Map<String, dynamic>))
        .toList()
      ..sort((a, b) => a.position.compareTo(b.position));
    return BankWord(
      wordId: w['id'] as String,
      text: (w['word_text'] as String?) ?? '',
      skillTag: '',
      audioUrl: WordSound._url(w['audio_normal_url']),
      sounds: sounds,
      eloDifficulty: (w['elo_difficulty'] as num?)?.toDouble(),
    );
  }

  factory BankWord._fromRow(Map<String, dynamic> r) {
    final w = r['words'] as Map<String, dynamic>?;
    final rawSounds = (w?['word_phonemes'] as List?) ?? const [];
    final sounds = rawSounds
        .map((s) => WordSound._fromRow(s as Map<String, dynamic>))
        .toList()
      ..sort((a, b) => a.position.compareTo(b.position));

    return BankWord(
      wordId: r['word_id'] as String,
      text: (w?['word_text'] as String?) ?? '',
      skillTag: (r['skill_tag'] as String?) ?? '',
      audioUrl: WordSound._url(w?['audio_normal_url']),
      sounds: sounds,
      eloDifficulty: (w?['elo_difficulty'] as num?)?.toDouble(),
    );
  }
}

/// A reading passage from the shared bank — a `words` row whose
/// `content_type` is 'sentence', linked to an activity and level.
class BankPassage {
  /// `words.id` — stored on each attempt so a replay can avoid repeating
  /// the same passage.
  final String wordId;

  /// The app-facing passage id carried on `activity_words.skill_tag`
  /// ('l2_p3'), kept so existing attempt history stays comparable.
  final String passageId;

  final String text;

  /// Whole-passage recording. Null until the central batch audio step runs.
  final String? audioUrl;

  /// `words.id` of each word in the passage, in reading order, straight from
  /// `word_sequence`.
  final List<String> wordIds;

  /// The same words resolved to their rows, with audio and sound breakdown.
  /// Empty until [ActivityService.fetchPassages] fills it in; entry i matches
  /// [words] entry i.
  final List<BankWord> wordRows;

  const BankPassage({
    required this.wordId,
    required this.passageId,
    required this.text,
    this.audioUrl,
    this.wordIds = const [],
    this.wordRows = const [],
  });

  /// Display/spoken word tokens, in order, punctuation kept for display.
  List<String> get words =>
      text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();

  /// The bank row for the [index]-th word of the passage, or null when the
  /// sequence doesn't line up (nothing seeded, or a partial link).
  BankWord? wordAt(int index) {
    if (index < 0 || index >= wordRows.length) return null;
    return wordRows[index];
  }

  BankPassage _withWords(Map<String, BankWord> byId) {
    final resolved = <BankWord>[];
    for (final id in wordIds) {
      final w = byId[id];
      if (w == null) return this; // partial link — don't half-fill it
      resolved.add(w);
    }
    // Only usable if it lines up 1:1 with the displayed words.
    if (resolved.length != words.length) return this;
    return BankPassage(
      wordId: wordId,
      passageId: passageId,
      text: text,
      audioUrl: audioUrl,
      wordIds: wordIds,
      wordRows: resolved,
    );
  }

  factory BankPassage._fromRow(Map<String, dynamic> r) {
    final w = r['words'] as Map<String, dynamic>?;
    final type = (w?['content_type'] as String?) ?? '';
    final seq = (w?['word_sequence'] as List?) ?? const [];
    return BankPassage(
      wordId: r['word_id'] as String,
      passageId: (r['skill_tag'] as String?) ?? '',
      // Guard against a row that links a plain word rather than a sentence.
      text: type == 'sentence' ? ((w?['word_text'] as String?) ?? '') : '',
      audioUrl: WordSound._url(w?['audio_normal_url']),
      wordIds: seq.map((e) => e.toString()).toList(),
    );
  }
}

/// Maps a level number (1-3) to its difficulty-tier label. This is the
/// single source of truth for the `age_band` value stored on sessions and
/// progress rows — levels are skill-gated (everyone starts at Level 1),
/// the band name only describes each level's content difficulty tier.
class AgeBand {
  AgeBand._();

  static String forLevel(int level) {
    switch (level) {
      case 1:
        return '5-6';
      case 2:
        return '7-8';
      case 3:
      default:
        return '9-10';
    }
  }
}

class ActivityService {
  ActivityService._();

  static const int maxLevel = 3;
  static const int passPercent = 70;

  /// Registers [code] in the shared `activities` catalog if it isn't there
  /// yet, and returns its `id`. Safe to call every time a game screen loads.
  static Future<String> ensureActivityRegistered({
    required String code,
    required String name,
    required String domain,
  }) async {
    final existing = await supabase
        .from('activities')
        .select('id')
        .eq('code', code)
        .maybeSingle();
    if (existing != null) return existing['id'] as String;

    final inserted = await supabase
        .from('activities')
        .insert({'code': code, 'name': name, 'domain': domain})
        .select('id')
        .single();
    return inserted['id'] as String;
  }

  /// The highest level [childId] has unlocked for [activityId]. Defaults to
  /// 1 (Level 1 is always available) when no progress row exists yet.
  static Future<int> getUnlockedLevel({
    required String childId,
    required String activityId,
  }) async {
    final row = await supabase
        .from('activity_progress')
        .select('unlocked_level')
        .eq('child_id', childId)
        .eq('activity_id', activityId)
        .maybeSingle();
    return (row?['unlocked_level'] as int?) ?? 1;
  }

  /// Like [getUnlockedLevel], but never throws: a failed read (offline, RLS,
  /// timeout) returns [fallback] instead, so a finished game's result screen
  /// still opens. Used right after finishSession, where the unlock has already
  /// been saved and only the on-screen number needs refreshing.
  static Future<int> getUnlockedLevelSafe({
    required String childId,
    required String activityId,
    required int fallback,
  }) async {
    try {
      return await getUnlockedLevel(childId: childId, activityId: activityId);
    } catch (e) {
      debugPrint('[ActivityService] getUnlockedLevelSafe failed, using $fallback: $e');
      return fallback;
    }
  }

  /// Starts a new playthrough and returns the new `activity_sessions.id`.
  static Future<String> startSession({
    required String childId,
    required String activityId,
    required int levelNumber,
    required int totalRounds,
  }) async {
    final row = await supabase
        .from('activity_sessions')
        .insert({
      'child_id': childId,
      'activity_id': activityId,
      'level_number': levelNumber,
      'age_band': AgeBand.forLevel(levelNumber),
      'started_at': DateTime.now().toUtc().toIso8601String(),
      'total_rounds': totalRounds,
    })
        .select('id')
        .single();
    final id = row['id'] as String;
    ActivityRunLog.start(id);
    return id;
  }

  /// Logs one answered round, linked back to [sessionId]. [wordId] links
  /// back to the shared `words` table (nullable column) — pass it whenever
  /// the question came from the shared word bank so no-repeat-last-session
  /// logic (see [recentWordIds]) can work.
  ///
  /// [skillTag] is normalised through [SkillTags.canonicalize] before it is
  /// stored, so the column only ever holds a value from the registry (or
  /// null). Callers may still pass whatever their content carries — several
  /// games derive the tag from `activity_words.skill_tag`, which doubles as
  /// content-linking machinery and cannot be renamed — and the canonical
  /// form lands here regardless. A tag that isn't a skill at all (a passage
  /// id, an event, an empty string) is stored as null, which makes it
  /// invisible to the Recommendation Engine rather than rankable as a
  /// weakness.
  static Future<void> logAttempt({
    required String sessionId,
    required String skillTag,
    required String targetText,
    required bool wasCorrect,
    required String selectedAnswer,
    required int responseTimeMs,
    String? wordId,
    bool usedHint = false,
    String? contentKey,
  }) async {
    // Noted before the insert so the results report has it even if this
    // write is still in flight (several games don't await it) or fails.
    ActivityRunLog.attempt(
      sessionId,
      skillTag: skillTag,
      target: targetText,
      answer: selectedAnswer,
      correct: wasCorrect,
      responseTimeMs: responseTimeMs,
      usedHint: usedHint,
    );
    await supabase.from('activity_attempts').insert({
      'session_id': sessionId,
      'skill_tag': SkillTags.canonicalize(skillTag),
      'target_text': targetText,
      'was_correct': wasCorrect,
      'selected_answer': selectedAnswer,
      'response_time_ms': responseTimeMs,
      'used_hint': usedHint,
      if (contentKey != null && contentKey.isNotEmpty) 'content_key': contentKey,
      'attempted_at': DateTime.now().toUtc().toIso8601String(),
      if (wordId != null) 'word_id': wordId,
    });
  }

  /// Updates the child's Elo ability and the word's Elo difficulty after
  /// one answered round. Call this alongside [logAttempt] whenever
  /// [wordId] is set and the activity is on the new adaptive-difficulty
  /// engine. Safe to skip for activities not migrated yet.
  static Future<void> updateEloAfterAttempt({
    required String childId,
    required String activityCode,
    required String wordId,
    required bool wasCorrect,
  }) async {
    try {
      final wordRow = await supabase
          .from('words')
          .select('elo_difficulty')
          .eq('id', wordId)
          .maybeSingle();
      final wordDifficulty =
          (wordRow?['elo_difficulty'] as num?)?.toDouble() ?? 1000;

      final childAbility = await ActivityProgressService.getEloAbility(
        childId: childId,
        activityCode: activityCode,
      );

      final (newChild, newWord) = AdaptiveDifficultyService.updateElo(
        childAbility: childAbility,
        wordDifficulty: wordDifficulty,
        correct: wasCorrect,
      );

      await ActivityProgressService.setEloAbility(
        childId: childId,
        activityCode: activityCode,
        eloAbility: newChild,
      );
      await supabase
          .from('words')
          .update({'elo_difficulty': newWord})
          .eq('id', wordId);
    } catch (e) {
      debugPrint('[ActivityService] Elo update failed: $e');
    }
  }

  /// Marks [sessionId] complete with its final tally. `duration_ms` is left
  /// untouched — the schema computes it automatically from started_at/
  /// completed_at. Returns (accuracyPercent, passed).
  ///
  /// [passedOverride] lets a game apply its own pass rule (e.g. Monster
  /// Names' 80%-overall-plus-tiered-subgroup rule) instead of the flat
  /// [passPercent] threshold used by simpler activities.
  static Future<(int, bool)> completeSession({
    required String sessionId,
    required int correctCount,
    required int totalRounds,
    required int score,
    bool? passedOverride,
  }) async {
    final accuracyPercent =
    totalRounds == 0 ? 0 : ((correctCount / totalRounds) * 100).round();
    final passed = passedOverride ?? (accuracyPercent >= passPercent);

    await supabase.from('activity_sessions').update({
      'completed_at': DateTime.now().toUtc().toIso8601String(),
      'correct_count': correctCount,
      'score': score,
      'accuracy_percent': accuracyPercent,
      'passed': passed,
    }).eq('id', sessionId);

    return (accuracyPercent, passed);
  }

  /// Flips an already-completed session's `passed` flag to true, without
  /// touching its recorded accuracy. Used when a game lets a later attempt
  /// at the same content count as a pass (e.g. Beat Your Score's second
  /// read) while keeping the first attempt's score as the baseline.
  static Future<void> markSessionPassed({required String sessionId}) async {
    await supabase
        .from('activity_sessions')
        .update({'passed': true})
        .eq('id', sessionId);
  }

  /// If [levelNumber] was just passed, unlocks [levelNumber] + 1 for
  /// [childId] (a no-op if that level is already unlocked or the level
  /// wasn't passed). Passing [maxLevel] stores [maxLevel] + 1 — there's no
  /// playable level there, it's the "all levels cleared" signal the UI
  /// uses to show the castle as reached.
  static Future<void> unlockNextLevelIfPassed({
    required String childId,
    required String activityId,
    required int levelNumber,
    required bool passed,
  }) async {
    if (!passed) return;

    final current =
    await getUnlockedLevel(childId: childId, activityId: activityId);
    final nextLevel = levelNumber + 1;
    if (nextLevel <= current) return;

    final existing = await supabase
        .from('activity_progress')
        .select('id')
        .eq('child_id', childId)
        .eq('activity_id', activityId)
        .maybeSingle();

    final payload = {
      'child_id': childId,
      'activity_id': activityId,
      'unlocked_level': nextLevel,
      'age_band': AgeBand.forLevel(nextLevel),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };

    if (existing == null) {
      await supabase.from('activity_progress').insert(payload);
    } else {
      await supabase
          .from('activity_progress')
          .update(payload)
          .eq('id', existing['id']);
    }
  }

  /// Finalizes the shared adaptive/recommendation sequence after a game has
  /// already completed its `activity_sessions` row.
  ///
  /// Visible Level 1-3 is UI/content grouping. Adaptive Difficulty owns the
  /// five-rung internal ladder and decides promotion/demotion from rolling
  /// session evidence. Recommendation is refreshed only after that state is
  /// persisted, so the next suggestion sees the newest difficulty state.
  ///
  /// [passed] is retained for call-site compatibility and game-specific UI;
  /// rung movement deliberately uses rolling history rather than one pass flag.
  static Future<void> finishSession({
    required String childId,
    required String activityId,
    required int levelNumber,
    required bool passed,
  }) async {
    // Elo (child ability + word difficulty) is applied server-side for every
    // activity inside the recommendation refresh below: `words` is read-only
    // for app users under RLS, so it cannot be updated from here.
    await AdaptiveDifficultyService.evaluateRungChange(
      childId: childId,
      activityId: activityId,
      visibleLevelNumber: levelNumber,
    );
    await RecommendationApiService.refresh(childId);
  }

  /// Every activity in the catalogue with the level this child has reached,
  /// for the learning map and the home-screen path preview.
  ///
  /// Read-only: it reports `unlocked_level`, it never sets it. Adaptive
  /// Difficulty is the sole writer of that column.
  ///
  /// An activity the child has never opened has no progress row, so it comes
  /// back at level 1 — Level 1 is always available, and that is not the same
  /// as "locked".
  static Future<List<ActivityProgressSummary>> progressOverview({
    required String childId,
  }) async {
    try {
      final activities =
      await supabase.from('activities').select('id, code, name, domain');

      final progressRows = await supabase
          .from('activity_progress')
          .select('activity_id, unlocked_level, updated_at')
          .eq('child_id', childId);

      final byActivity = <String, Map<String, dynamic>>{
        for (final r in (progressRows as List))
          (r as Map<String, dynamic>)['activity_id'] as String: r,
      };

      return (activities as List).map((a) {
        final row = a as Map<String, dynamic>;
        final progress = byActivity[row['id'] as String];
        return ActivityProgressSummary(
          activityId: row['id'] as String,
          code: (row['code'] as String?) ?? '',
          name: (row['name'] as String?) ?? '',
          domain: (row['domain'] as String?) ?? '',
          unlockedLevel: (progress?['unlocked_level'] as num?)?.toInt() ?? 1,
          startedAt: progress == null
              ? null
              : DateTime.tryParse(progress['updated_at']?.toString() ?? ''),
        );
      }).toList();
    } catch (e) {
      debugPrint('[ActivityService] progressOverview failed: $e');
      return const [];
    }
  }

  // ── Shared word bank (phoneme/word schema update) ────────────────
  //
  // Word content now lives in the shared `words` table, linked per
  // activity+level via `activity_words` — see
  // supabase_scripts/monster_names_word_bank_seed.sql for how Monster
  // Names' bank was seeded. Any activity can reuse these same methods
  // instead of keeping its own hardcoded word list.

  /// The full word bank for [activityId] at [levelNumber] (e.g. all 50
  /// entries for a level), with each word's whole-word audio and its ordered
  /// sound sequence.
  ///
  /// One request walks activity_words → words → word_phonemes → phonemes, so
  /// a level's words, their audio and every individual sound arrive together.
  /// Audio URLs are nullable by design: a word that hasn't been recorded yet
  /// simply comes back with nulls and the game stays silent for it rather
  /// than breaking.
  static Future<List<BankWord>> fetchWordBank({
    required String activityId,
    required int levelNumber,
  }) async {
    final rows = await supabase
        .from('activity_words')
        .select(
      'word_id, skill_tag, '
          'words(word_text, audio_normal_url, elo_difficulty, '
          'word_phonemes(position, grapheme_text, '
          'phonemes(ipa_symbol, display_label, is_elongatable, '
          'audio_isolated_url, audio_held_url)))',
    )
        .eq('activity_id', activityId)
        .eq('level_number', levelNumber);

    final bank = (rows as List)
        .map((r) => BankWord._fromRow(r as Map<String, dynamic>))
        .where((w) => w.text.isNotEmpty)
        .toList();

    // Without this it's impossible to tell "no audio recorded" from "the
    // query didn't return the audio", which look identical from the UI.
    final withWordAudio = bank.where((w) => w.hasWordAudio).length;
    final withSounds = bank.where((w) => w.sounds.isNotEmpty).length;
    final withSoundAudio = bank.where((w) => w.hasSoundAudio).length;
    debugPrint('[WordBank] level $levelNumber: ${bank.length} words, '
        '$withWordAudio with word audio, $withSounds with a phoneme '
        'breakdown, $withSoundAudio with playable sound clips');
    if (bank.isNotEmpty) {
      final w = bank.first;
      debugPrint('[WordBank] sample "${w.text}": audio=${w.audioUrl}, '
          'sounds=${w.sounds.map((s) => '${s.grapheme}:${s.ipaSymbol}'
          ':${s.bestUrl ?? "NO-AUDIO"}').join(' | ')}');
    }

    return bank;
  }

  /// The 44-sound phoneme inventory, keyed by IPA symbol with the slashes
  /// stripped ('/k/' and 'k' both look up as 'k'), cached for the session.
  ///
  /// Used to sound a word out letter by letter when it has no curated
  /// `word_phonemes` breakdown — see LetterSounds.
  static Map<String, WordSound>? _phonemeCache;

  static Future<Map<String, WordSound>> fetchPhonemes() async {
    final cached = _phonemeCache;
    if (cached != null) return cached;
    try {
      final rows = await supabase.from('phonemes').select(
        'ipa_symbol, display_label, is_elongatable, '
            'audio_isolated_url, audio_held_url',
      );
      final map = <String, WordSound>{};
      for (final r in (rows as List)) {
        final m = r as Map<String, dynamic>;
        final sym = (m['ipa_symbol'] as String?) ?? '';
        if (sym.isEmpty) continue;
        map[normalizeIpa(sym)] = WordSound(
          position: 0,
          grapheme: '',
          ipaSymbol: sym,
          displayLabel: (m['display_label'] as String?) ?? '',
          isElongatable: (m['is_elongatable'] as bool?) ?? false,
          isolatedUrl: WordSound._url(m['audio_isolated_url']),
          heldUrl: WordSound._url(m['audio_held_url']),
        );
      }
      debugPrint('[Phonemes] loaded ${map.length}: ${map.keys.join(" ")}');
      _phonemeCache = map;
      return map;
    } catch (e) {
      debugPrint('[Phonemes] fetch failed: $e');
      return const {};
    }
  }

  /// Strips the conventional slashes so '/æ/' and 'æ' match.
  static String normalizeIpa(String s) =>
      s.replaceAll('/', '').replaceAll('ˈ', '').trim();

  /// Every passage linked to [activityId] at [levelNumber].
  ///
  /// Sentences live in the same `words` table as single words, told apart by
  /// `content_type = 'sentence'` — see the developer instructions. The
  /// passage id the app uses ('l2_p3') is carried on `activity_words.skill_tag`.
  ///
  /// Returns an empty list rather than throwing when nothing is seeded yet,
  /// so a caller can fall back to local content.
  static Future<List<BankPassage>> fetchPassages({
    required String activityId,
    required int levelNumber,
  }) async {
    try {
      final rows = await supabase
          .from('activity_words')
          .select('word_id, skill_tag, '
          'words(word_text, content_type, audio_normal_url, word_sequence)')
          .eq('activity_id', activityId)
          .eq('level_number', levelNumber);

      var passages = (rows as List)
          .map((r) => BankPassage._fromRow(r as Map<String, dynamic>))
          .where((p) => p.text.isNotEmpty)
          .toList();

      // Pull every word these passages are built from, with its recording and
      // its sound breakdown, so the game can sound a word out when a child
      // gets it wrong. word_sequence is in reading order, so entry i lines up
      // with the passage's i-th word without any text matching.
      final ids = <String>{for (final p in passages) ...p.wordIds};
      if (ids.isNotEmpty) {
        final wordRows = await supabase.from('words').select(
          'id, word_text, audio_normal_url, syllable_count, '
              'word_phonemes(position, grapheme_text, '
              'phonemes(ipa_symbol, display_label, is_elongatable, '
              'audio_isolated_url, audio_held_url))',
        ).inFilter('id', ids.toList());

        final byId = <String, BankWord>{};
        for (final r in (wordRows as List)) {
          final m = r as Map<String, dynamic>;
          byId[m['id'] as String] = BankWord._fromWordRow(m);
        }
        passages = passages.map((p) => p._withWords(byId)).toList();
      }

      final withAudio =
          passages.expand((p) => p.wordRows).where((w) => w.hasWordAudio).length;
      final withSounds = passages
          .expand((p) => p.wordRows)
          .where((w) => w.hasSoundAudio)
          .length;
      final total = passages.fold<int>(0, (n, p) => n + p.wordRows.length);
      debugPrint('[Passages] level $levelNumber: ${passages.length} passages, '
          '$total words linked, $withAudio with word audio, '
          '$withSounds with playable sounds');
      return passages;
    } catch (e) {
      debugPrint('[Passages] fetch failed: $e');
      return const [];
    }
  }

  /// `word_id`s the child was asked in their most recent *completed*
  /// session for this activity+level — used to keep a replay from
  /// repeating the exact same round.
  static Future<Set<String>> recentWordIds({
    required String childId,
    required String activityId,
    required int levelNumber,
  }) async {
    final lastSession = await supabase
        .from('activity_sessions')
        .select('id')
        .eq('child_id', childId)
        .eq('activity_id', activityId)
        .eq('level_number', levelNumber)
        .not('completed_at', 'is', null)
        .order('completed_at', ascending: false)
        .limit(1)
        .maybeSingle();
    if (lastSession == null) return {};

    final attempts = await supabase
        .from('activity_attempts')
        .select('word_id')
        .eq('session_id', lastSession['id'] as String)
        .not('word_id', 'is', null);

    return (attempts as List)
        .map((a) => a['word_id'] as String)
        .toSet();
  }

  /// Picks [count] words for a fresh round: the level's full bank minus
  /// whatever the child was asked last time they played this level, so a
  /// replay (win or lose) doesn't repeat the same round. Falls back to the
  /// full bank if excluding the last session would leave too few words.
  static Future<List<BankWord>> pickSessionWords({
    required String activityId,
    required String childId,
    required int levelNumber,
    required int count,
    double? childAbility,
  }) async {
    final bank = await fetchWordBank(
      activityId: activityId,
      levelNumber: levelNumber,
    );
    final recent = await recentWordIds(
      childId: childId,
      activityId: activityId,
      levelNumber: levelNumber,
    );

    var pool = bank.where((w) => !recent.contains(w.wordId)).toList();
    if (pool.length < count) pool = bank;

    // Callers no longer need to pass an ability: load it here so every game
    // that picks words through this method is Elo-adaptive.
    final ability = childAbility ??
        (await ActivityProgressService.getAdaptiveStateByActivityId(
          childId: childId,
          activityId: activityId,
        ))
            .eloAbility;

    // A little jitter (+/-40 Elo) stops the same nearest words coming back
    // every round while still keeping the round centred on the child.
    final rand = math.Random();
    final jitter = <String, double>{
      for (final w in pool) w.wordId: (rand.nextDouble() - 0.5) * 80,
    };
    double distance(BankWord w) =>
        ((w.eloDifficulty ?? ability) - ability).abs() + (jitter[w.wordId] ?? 0);
    pool.shuffle();
    pool.sort((a, b) => distance(a).compareTo(distance(b)));
    return pool.take(count).toList();
  }

  // ── Rolling-window progression (Beat Your Score and similar) ─────
  //
  // Some activities gate level-up on a rolling history rather than a
  // single session's score (e.g. "95%+ on at least 3 of your last 5
  // passages"). This reuses activity_sessions.accuracy_percent — no new
  // columns needed.

  /// The child's accuracy on their last [limit] *completed* sessions at this
  /// activity and level, newest first.
  ///
  /// Lets a game adapt to how the child is actually doing — Star Catcher
  /// uses it to tighten or loosen its catch window between rounds — without
  /// needing a new column to remember difficulty in.
  static Future<List<int>> recentAccuracies({
    required String childId,
    required String activityId,
    required int levelNumber,
    int limit = 5,
    DateTime? since,
  }) async {
    try {
      var query = supabase
          .from('activity_sessions')
          .select('accuracy_percent')
          .eq('child_id', childId)
          .eq('activity_id', activityId)
          .eq('level_number', levelNumber)
          .not('completed_at', 'is', null);
      if (since != null) {
        query = query.gt('completed_at', since.toUtc().toIso8601String());
      }
      final rows = await query
          .order('completed_at', ascending: false)
          .limit(limit);

      return (rows as List)
          .map((r) => (r['accuracy_percent'] as num?)?.toInt() ?? 0)
          .toList();
    } catch (e) {
      debugPrint('[ActivityService] recentAccuracies failed: $e');
      return const [];
    }
  }

  /// True if at least [requiredPasses] of the child's last [lookback]
  /// *completed* sessions for this activity+level scored at or above
  /// [accuracyThreshold].
  static Future<bool> rollingThresholdMet({
    required String childId,
    required String activityId,
    required int levelNumber,
    required double accuracyThreshold,
    required int requiredPasses,
    required int lookback,
    DateTime? since,
  }) async {
    var query = supabase
        .from('activity_sessions')
        .select('accuracy_percent')
        .eq('child_id', childId)
        .eq('activity_id', activityId)
        .eq('level_number', levelNumber)
        .not('completed_at', 'is', null);
    if (since != null) {
      query = query.gt('completed_at', since.toUtc().toIso8601String());
    }
    final rows = await query
        .order('completed_at', ascending: false)
        .limit(lookback);

    final passes = (rows as List)
        .where((r) => (r['accuracy_percent'] as num? ?? 0) >= accuracyThreshold)
        .length;
    return passes >= requiredPasses;
  }

  /// The `skill_tag` shared by every attempt in the child's most recent
  /// *completed* session for this activity+level — useful when a game
  /// tags all of one session's attempts with a shared identifier (e.g. a
  /// passage id) and wants to avoid repeating it next time.
  static Future<String?> recentSkillTag({
    required String childId,
    required String activityId,
    required int levelNumber,
  }) async {
    final lastSession = await supabase
        .from('activity_sessions')
        .select('id')
        .eq('child_id', childId)
        .eq('activity_id', activityId)
        .eq('level_number', levelNumber)
        .not('completed_at', 'is', null)
        .order('completed_at', ascending: false)
        .limit(1)
        .maybeSingle();
    if (lastSession == null) return null;

    final attempt = await supabase
        .from('activity_attempts')
        .select('skill_tag')
        .eq('session_id', lastSession['id'] as String)
        .limit(1)
        .maybeSingle();
    return attempt?['skill_tag'] as String?;
  }

  // ── The two shared accuracy numbers ─────────────────────────────
  //
  // Adaptive Difficulty and the Recommendation Engine both form an opinion
  // about what a child is good and bad at. If each defined that opinion
  // separately the app would contradict itself in front of a parent — one
  // screen saying "Level 2 unlocked, well done" while another says "needs
  // practice on the 'sh' sound", off the same data on the same day.
  //
  // So there are exactly two numbers, with two different jobs, each defined
  // once, here. The Python backend mirrors both in ran_api/recommendation.py.
  // If a window or a formula changes, it changes in both places and nowhere
  // else — neither feature keeps a private variant.
  //
  //                  levelAccuracy()              skillAccuracy()
  //   Answers        "ready for the next level     "what is this child worst
  //                   of THIS activity?"            at, across everything?"
  //   Owned by       Adaptive Difficulty           Recommendation Engine
  //   Grain          child x activity x level      child x skill_tag
  //   Reads          sessions.accuracy_percent     attempts.was_correct
  //   Window         last 5 completed sessions     last 20 attempts

  /// Mean accuracy over the child's last [SkillBands.levelWindow] *completed*
  /// sessions at this activity and level, or null when they haven't finished
  /// any yet.
  ///
  /// This is the number the level up/down rules are allowed to use. It is a
  /// whole-session figure and therefore mixes several skills together, which
  /// is exactly why it cannot answer "which skill is weakest" — see
  /// [skillAccuracy] for that.
  static Future<int?> levelAccuracy({
    required String childId,
    required String activityId,
    required int levelNumber,
  }) async {
    final accuracies = await recentAccuracies(
      childId: childId,
      activityId: activityId,
      levelNumber: levelNumber,
      limit: SkillBands.levelWindow,
    );
    if (accuracies.isEmpty) return null;
    final sum = accuracies.fold<int>(0, (a, b) => a + b);
    return (sum / accuracies.length).round();
  }

  /// How the child is doing at one skill, across every activity that
  /// teaches it, over their last [SkillBands.skillWindow] attempts.
  ///
  /// Returns null — meaning `insufficient_data`, not 0% — when there are
  /// fewer than [SkillBands.minAttempts] attempts to go on. A skill below
  /// that bar is never called weak and never called mastered.
  ///
  /// Deliberate choices, each of which has to hold for the "Why?" popup to
  /// be defensible to a parent:
  ///
  /// * **Attempts, not sessions.** `activity_sessions.accuracy_percent` is a
  ///   whole-session number and one session mixes several skills, so per-skill
  ///   accuracy cannot be derived from it. Reusing it would produce confident,
  ///   wrong recommendations.
  /// * **Completed sessions only.** An abandoned session is not evidence.
  /// * **Unweighted mean.** The window is already recent-only, and a decayed
  ///   score cannot be explained honestly — "72%, from the last 20 tries" is
  ///   something a parent can check; a weighted score is not.
  /// * **20 attempts, not N sessions**, because sessions vary in length and a
  ///   child may meet a skill 3 times in one game and 30 in another.
  /// * **Across all activities.** A skill belongs to the child, not to the
  ///   game they met it in: the 'sh' sound practised in Sound Smash and in
  ///   Monster Names is the same skill.
  static Future<SkillAccuracy> skillAccuracy({
    required String childId,
    required String skillTag,
  }) async {
    try {
      final rows = await supabase
          .from('activity_attempts')
          .select('was_correct, attempted_at, '
          'activity_sessions!inner(child_id, completed_at)')
          .eq('skill_tag', skillTag)
          .eq('activity_sessions.child_id', childId)
          .not('activity_sessions.completed_at', 'is', null)
          .order('attempted_at', ascending: false)
          .limit(SkillBands.skillWindow);

      final attempts = (rows as List).cast<Map<String, dynamic>>();
      if (attempts.length < SkillBands.minAttempts) {
        return SkillAccuracy.insufficient(skillTag, attempts.length);
      }

      final correct =
          attempts.where((a) => (a['was_correct'] as bool?) ?? false).length;
      final accuracy = (100 * correct / attempts.length).round();

      return SkillAccuracy(
        skillTag: skillTag,
        accuracyPercent: accuracy,
        attemptsCounted: attempts.length,
        lastAttemptAt:
        DateTime.tryParse(attempts.first['attempted_at']?.toString() ?? ''),
      );
    } catch (e) {
      debugPrint('[ActivityService] skillAccuracy($skillTag) failed: $e');
      return SkillAccuracy.insufficient(skillTag, 0);
    }
  }
}

/// The result of [ActivityService.skillAccuracy] — the accuracy together
/// with the evidence it rests on.
///
/// The count and the date travel with the percentage on purpose. A bare
/// "52%" invites "out of what?", and the "Why?" popup has to be able to
/// answer that from stored numbers rather than by asking a model to guess.
class SkillAccuracy {
  final String skillTag;

  /// Null when there wasn't enough evidence to say anything.
  final int? accuracyPercent;
  final int attemptsCounted;
  final DateTime? lastAttemptAt;

  const SkillAccuracy({
    required this.skillTag,
    required this.accuracyPercent,
    required this.attemptsCounted,
    this.lastAttemptAt,
  });

  const SkillAccuracy.insufficient(this.skillTag, this.attemptsCounted)
      : accuracyPercent = null,
        lastAttemptAt = null;

  bool get hasEnoughData => accuracyPercent != null;

  /// One of [SkillBands.bandStruggling], [SkillBands.bandDeveloping],
  /// [SkillBands.bandMastered] or [SkillBands.bandNoData].
  String get band =>
      SkillBands.bandFor(accuracyPercent ?? 0, attemptsCounted);

  bool get isStruggling => band == SkillBands.bandStruggling;
  bool get isMastered => band == SkillBands.bandMastered;

  /// Parent-facing name for the skill. The raw tag is never shown.
  String get displayName => SkillTags.displayName(skillTag);

  /// The shape stored in `child_recommendations.metrics` and echoed by the
  /// API, so a card and its own explanation can never disagree.
  Map<String, dynamic> toMetrics() => {
    'accuracy': accuracyPercent,
    'attempts_counted': attemptsCounted,
    'window': SkillBands.skillWindowLabel,
    'last_attempt_at': lastAttemptAt?.toUtc().toIso8601String(),
  };
}

/// One activity and how far this child has got in it.
class ActivityProgressSummary {
  final String activityId;
  final String code;
  final String name;
  final String domain;

  /// Highest level reached. Clearing the last level stores
  /// [ActivityService.maxLevel] + 1 as the "all cleared" signal — there is
  /// no level 4 to play, so [isFullyCleared] is how to read that.
  final int unlockedLevel;

  /// When progress was last written, or null if the child hasn't played it.
  final DateTime? startedAt;

  const ActivityProgressSummary({
    required this.activityId,
    required this.code,
    required this.name,
    required this.domain,
    required this.unlockedLevel,
    this.startedAt,
  });

  bool get isFullyCleared => unlockedLevel > ActivityService.maxLevel;
  bool get hasStarted => startedAt != null;

  /// The level to actually open: never above [ActivityService.maxLevel].
  int get playableLevel =>
      unlockedLevel > ActivityService.maxLevel
          ? ActivityService.maxLevel
          : unlockedLevel;
}