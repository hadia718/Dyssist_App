import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'activity_progress_service.dart';
import 'activity_service.dart';
import 'skill_tags.dart';
import 'supabase_client.dart';
import 'activity_run_log.dart';

// ═══════════════════════════════════════════════════════════════════════
// CONTENT MODELS
// ═══════════════════════════════════════════════════════════════════════

/// One stroke of a letterform (a single continuous pen-down movement),
/// as an ordered list of normalized (0..1) points within the letter's own
/// bounding box.
class LetterStroke {
  final int order;
  final List<Offset01> points;
  const LetterStroke({required this.order, required this.points});
}

/// Lightweight stand-in for `dart:ui`'s Offset, kept in the service layer
/// so this file has no Flutter UI dependency beyond foundation.dart.
class Offset01 {
  final double x;
  final double y;
  const Offset01(this.x, this.y);
}

/// One sound within a word/letter, in order, with the letter(s) that spell
/// it — the same shape `word_phonemes` already uses for every other activity.
class WordPhoneme {
  final int position;
  final String graphemeText;
  final String ipaSymbol;
  final String? audioIsolatedUrl;
  final String? audioHeldUrl;
  final bool isElongatable;

  const WordPhoneme({
    required this.position,
    required this.graphemeText,
    required this.ipaSymbol,
    required this.audioIsolatedUrl,
    required this.audioHeldUrl,
    required this.isElongatable,
  });
}

/// A single `words` row — could be a bare letter, a whole word, or a
/// sentence, distinguished by [contentType] exactly as the word-bank
/// developer instructions describe.
class LetterTraceContent {
  final String wordId;
  final String text;
  final String contentType; // 'letter' | 'word' | 'sentence'
  final List<WordPhoneme> phonemes; // ordered sounds/graphemes
  final List<LetterStroke> strokes; // only meaningful for content_type='letter'
  final List<String>? wordSequence; // sentence only: ordered child word_ids

  const LetterTraceContent({
    required this.wordId,
    required this.text,
    required this.contentType,
    required this.phonemes,
    required this.strokes,
    this.wordSequence,
  });
}

/// One playable item in a session: a letter, a word, or a sentence, tagged
/// with which scoring category it belongs to (see design doc Section 5).
class LetterTraceItem {
  final String activityWordId;
  final String skillTag; // exact activity_words.skill_tag value
  final LetterTraceContent content;

  /// Tricky pairs only: the mirror-image letter shown as a static visual
  /// distractor alongside the real trace target. Never traceable itself.
  final LetterTraceContent? mirrorDistractor;

  /// Sentences only: the resolved child word rows, in order.
  final List<LetterTraceContent>? sentenceWords;

  const LetterTraceItem({
    required this.activityWordId,
    required this.skillTag,
    required this.content,
    this.mirrorDistractor,
    this.sentenceWords,
  });
}

/// Everything needed to run one level: items grouped by category, already
/// filtered to no-repeat-last-session and capped at each category's target
/// count (see design doc Section 5's item counts per category).
class LevelSessionPlan {
  final List<LetterTraceItem> items; // final, ordered, ready-to-play queue
  /// Every known single-character letterform, keyed by its literal text
  /// (case-sensitive, e.g. 'b' and 'B' are separate keys) — used to trace
  /// the individual letters inside a word or sentence grapheme-by-grapheme.
  final Map<String, List<LetterStroke>> letterShapeMap;
  const LevelSessionPlan(this.items, [this.letterShapeMap = const {}]);
  bool get isEmpty => items.isEmpty;
}

// ═══════════════════════════════════════════════════════════════════════
// SERVICE
// ═══════════════════════════════════════════════════════════════════════

class LetterTraceStorageService {
  static const String activityCode = 'letter_trace';

  /// Category item-count targets per level, per design doc Section 5.
  /// skillTag -> needed count. Order here also defines play order.
  static const Map<int, Map<String, int>> categoryTargets = {
    1: {
      'capital_formation': 8,
      'word_bridge': 2,
    },
    2: {
      'lowercase_formation': 4,
      'tricky_pair': 3,
      'word_writing': 3,
    },
    3: {
      'harder_letter': 3,
      'joining': 1,
      'sentence_writing': 2, // 2 sentences ≈ 6 scored words, per the doc
    },
  };

  /// Per-category pass thresholds, design doc Section 5. Level 3's
  /// "harder letters + joining" is one combined scoring category even
  /// though it's linked via two skill_tags ('harder_letter' / 'joining'),
  /// exactly as the doc's table shows it as a single row.
  static const Map<int, Map<String, double>> categoryPassThresholds = {
    1: {'capital_formation': 7 / 8, 'word_bridge': 1.0},
    2: {
      'lowercase_formation': 3 / 4,
      'tricky_pair': 2 / 3,
      'word_writing': 2 / 3
    },
    3: {'level3_letters': 3 / 4, 'sentence_writing': 5 / 6},
  };

  /// Maps a raw skill_tag to the scoring-category key used above.
  static String scoreCategoryFor(String skillTag) {
    if (skillTag == 'harder_letter' || skillTag == 'joining')
      return 'level3_letters';
    return skillTag;
  }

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

  static Future<String?> getActivityId() =>
      ActivityProgressService.getActivityId(activityCode);

  // ── Session lifecycle (identical shape to SoundSmashStorageService) ────

  static Future<String?> startSession({
    required String? childId,
    required int levelNumber,
    required int totalRounds,
  }) async {
    if (childId == null || childId.isEmpty) return null;
    try {
      final activityId = await getActivityId();
      if (activityId == null) return null;

      final response = await supabase
          .from('activity_sessions')
          .insert({
        'child_id': childId,
        'activity_id': activityId,
        'level_number': levelNumber,
        'started_at': DateTime.now().toUtc().toIso8601String(),
        'total_rounds': totalRounds,
        'age_band': ageBandForLevel(levelNumber),
      })
          .select('id')
          .single();

      final startedId = response['id'] as String?;
      ActivityRunLog.start(startedId);
      return startedId;
    } catch (e) {
      debugPrint('Error starting Letter Trace session: $e');
      return null;
    }
  }

  /// [usedHint] mirrors Sound Smash's convention: true if the slow-motion
  /// "watch me trace it" replay was triggered before this attempt succeeded.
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
      debugPrint('Error logging Letter Trace attempt: $e');
    }
  }

  static Future<void> completeSession({
    required String? sessionId,
    required int correctCount,
    required int totalRounds,
    required bool passed,
  }) async {
    if (sessionId == null) return;
    try {
      final accuracy =
      totalRounds > 0 ? (correctCount / totalRounds * 100) : 0.0;
      await supabase.from('activity_sessions').update({
        'completed_at': DateTime.now().toUtc().toIso8601String(),
        'correct_count': correctCount,
        'score': correctCount,
        'accuracy_percent': accuracy,
        'passed': passed,
      }).eq('id', sessionId);
    } catch (e) {
      debugPrint('Error completing Letter Trace session: $e');
    }
  }

  /// Same no-repeat-last-session query pattern used by Sound Smash /
  /// Pattern Detective, reused rather than re-derived.
  static Future<List<String>> getLastSessionWordIds({
    required String? childId,
    required int levelNumber,
  }) async {
    if (childId == null || childId.isEmpty) return [];
    try {
      final activityId = await getActivityId();
      if (activityId == null) return [];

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

      if (lastSession == null || lastSession['id'] == null) return [];

      final prevAttempts = await supabase
          .from('activity_attempts')
          .select('word_id')
          .eq('session_id', lastSession['id'] as String);

      return (prevAttempts as List)
          .map((a) => a['word_id']?.toString())
          .whereType<String>()
          .toList();
    } catch (e) {
      debugPrint('Error fetching last Letter Trace session word_ids: $e');
      return [];
    }
  }

  // ── Content loading ─────────────────────────────────────────────────

  /// Builds the full, ready-to-play item queue for [levelNumber]: fetches
  /// every activity_words row for this level, groups by skill_tag category,
  /// applies no-repeat-last-session exclusion per category (falling back to
  /// allowing repeats only if a category's bank is too small to avoid it —
  /// see design doc Section 5's note on this same tradeoff), then hydrates
  /// each chosen item with its phonemes/strokes/mirror-distractor.
  /// activity_words.skill_tag holds the canonical registry names
  /// ('handwriting_capital_formation'), while the level plan and the screen
  /// work with short category names ('capital_formation'). Map DB -> short,
  /// per level, because 'handwriting_word_writing' means word_bridge at
  /// Level 1 and word_writing at Level 2.
  static String _shortCategory(int level, String? dbTag) {
    final t = (dbTag ?? '').trim();
    final bare = t.startsWith('handwriting_') ? t.substring(12) : t;
    if (bare == 'word_writing' && level == 1) return 'word_bridge';
    return bare;
  }
  static Future<LevelSessionPlan> buildSessionPlan({
    required String? childId,
    required int levelNumber,
  }) async {
    try {
      final activityId = await getActivityId();
      if (activityId == null) return const LevelSessionPlan([]);

      final targets = categoryTargets[levelNumber] ?? {};
      if (targets.isEmpty) return const LevelSessionPlan([]);

      final rows = await supabase
          .from('activity_words')
          .select(
        'id, word_id, skill_tag, position, '
            'words!word_id ( id, word_text, content_type, word_sequence )',
      )
          .eq('activity_id', activityId)
          .eq('level_number', levelNumber);

      final allRows = (rows as List).cast<Map<String, dynamic>>();
      if (allRows.isEmpty) return const LevelSessionPlan([]);

      final lastSessionWordIds = (await getLastSessionWordIds(
        childId: childId,
        levelNumber: levelNumber,
      ))
          .toSet();

      final rand = Random();
      final chosen = <Map<String, dynamic>>[];

      for (final entry in targets.entries) {
        final category = entry.key;
        final needed = entry.value;
        final pool = allRows
            .where((r) =>
        _shortCategory(levelNumber, r['skill_tag'] as String?) ==
            category)
            .toList();
        if (pool.isEmpty) continue;

        final fresh = pool
            .where((r) => !lastSessionWordIds.contains(r['word_id']))
            .toList();
        final usableFirst = fresh.length >= needed ? fresh : pool;
        usableFirst.shuffle(rand);
        chosen.addAll(usableFirst.take(needed));
      }

      debugPrint('LetterTrace L$levelNumber: chosen ${chosen.length} rows, '
          'targets $targets, pool sizes: '
          '${targets.keys.map((k) => '$k=${allRows.where((r) => _shortCategory(levelNumber, r['skill_tag'] as String?) == k).length}').join(', ')}');

      // Hydrate each chosen activity_words row into a full LetterTraceItem.
      final itemFutures = chosen.map((row) async {
        final wordRow = row['words'] as Map<String, dynamic>?;
        if (wordRow == null) return null;
        final content = await _hydrateContent(wordRow);
        if (content == null) return null; // no usable stroke/phoneme data yet

        LetterTraceContent? mirror;
        List<LetterTraceContent>? sentenceWords;

        if (_shortCategory(levelNumber, row['skill_tag'] as String?) ==
            'tricky_pair') {
          mirror = await _fetchMirrorDistractor(row['id'] as String);
        }
        if (content.contentType == 'sentence') {
          sentenceWords =
          await _hydrateSentenceWords(content.wordSequence ?? []);
          if (sentenceWords.isEmpty)
            return null; // can't play a sentence with no words
        }

        return LetterTraceItem(
          activityWordId: row['id'] as String,
          skillTag: _shortCategory(levelNumber, row['skill_tag'] as String?),
          content: content,
          mirrorDistractor: mirror,
          sentenceWords: sentenceWords,
        );
      });

      final shapeMapFuture = fetchLetterShapeMap();
      final itemsFuture = Future.wait(itemFutures);

      final results = await Future.wait([itemsFuture, shapeMapFuture]);
      final itemsList =
      (results[0] as List).whereType<LetterTraceItem>().toList();

      debugPrint('LetterTrace L$levelNumber: ${itemsList.length}/${chosen.length} hydrated');

      final shapeMap = results[1] as Map<String, List<LetterStroke>>;

      itemsList.shuffle(rand);
      return LevelSessionPlan(itemsList, shapeMap);
    } catch (e) {
      debugPrint('Error building Letter Trace session plan: $e');
      return const LevelSessionPlan([]);
    }
  }

  static Map<String, List<LetterStroke>>? _shapeMapCache;
  static Future<Map<String, List<LetterStroke>>>? _shapeMapInFlight;

  /// Every content_type='letter' row's stroke shape, keyed by its bare
  /// letter ('A', 'b'). Cached for the app session: pass forceRefresh after
  /// editing letterforms in the database.
  static Future<Map<String, List<LetterStroke>>> fetchLetterShapeMap(
      {bool forceRefresh = false}) {
    if (forceRefresh) {
      _shapeMapCache = null;
      _shapeMapInFlight = null;
    }
    final cached = _shapeMapCache;
    if (cached != null) return Future.value(cached);
    return _shapeMapInFlight ??= _loadLetterShapeMap().then((result) {
      _shapeMapInFlight = null;
      if (result.$2) _shapeMapCache = result.$1; // only cache a good load
      return result.$1;
    });
  }

  static Future<(Map<String, List<LetterStroke>>, bool)>
  _loadLetterShapeMap() async {
    final map = <String, List<LetterStroke>>{};
    var ok = true;
    try {
      final rows = await supabase
          .from('words')
          .select('id, word_text')
          .eq('content_type', 'letter');

      final futures = (rows as List).map((r) async {
        final id = r['id'] as String?;
        final text = r['word_text'] as String?;
        if (id == null || text == null) return null;
        final strokes = await fetchStrokes(id, text);
        if (strokes.isNotEmpty) return MapEntry(bareLetter(text), strokes);
        return null;
      });

      final results = await Future.wait(futures);
      for (final r in results) {
        if (r != null) map[r.key] = r.value;
      }
    } catch (e) {
      ok = false; // don't cache a failed load; the next call retries
      debugPrint('Error building letter shape map: $e');
    }
    for (final entry in devPlaceholderCapitalStrokes.entries) {
      map.putIfAbsent(entry.key, () => entry.value);
    }
    return (map, ok);
  }

  static Future<LetterTraceContent?> _hydrateContent(
      Map<String, dynamic> wordRow) async {
    final wordId = wordRow['id'] as String?;
    if (wordId == null) return null;
    final contentType = (wordRow['content_type'] as String?) ?? 'word';
    final text = (wordRow['word_text'] as String?) ?? '';

    final phonemesFuture = _fetchPhonemes(wordId);
    final strokesFuture = contentType == 'letter'
        ? fetchStrokes(wordId, text)
        : Future.value(const <LetterStroke>[]);

    final results = await Future.wait([phonemesFuture, strokesFuture]);
    final phonemes = results[0] as List<WordPhoneme>;
    final strokes = results[1] as List<LetterStroke>;

    // A bare letter with neither a real stroke path nor a placeholder
    // fallback can't be traced — drop it rather than show a broken shape.
    if (contentType == 'letter' && strokes.isEmpty) return null;

    List<String>? wordSequence;
    final rawSeq = wordRow['word_sequence'];
    if (rawSeq is List) {
      wordSequence = rawSeq.map((e) => e.toString()).toList();
    }

    return LetterTraceContent(
      wordId: wordId,
      text: text,
      contentType: contentType,
      phonemes: phonemes,
      strokes: strokes,
      wordSequence: wordSequence,
    );
  }

  static Future<List<LetterTraceContent>> _hydrateSentenceWords(
      List<String> wordIds) async {
    final futures = wordIds.map((id) async {
      try {
        final row = await supabase
            .from('words')
            .select('id, word_text, content_type')
            .eq('id', id)
            .maybeSingle();
        if (row == null) return null;
        return await _hydrateContent(row);
      } catch (e) {
        debugPrint('Error hydrating sentence word $id: $e');
        return null;
      }
    });

    final results = await Future.wait(futures);
    return results.whereType<LetterTraceContent>().toList();
  }

  static Future<List<WordPhoneme>> _fetchPhonemes(String wordId) async {
    try {
      final rows = await supabase
          .from('word_phonemes')
          .select(
        'position, grapheme_text, '
            'phonemes!phoneme_id ( ipa_symbol, audio_isolated_url, audio_held_url, is_elongatable )',
      )
          .eq('word_id', wordId)
          .order('position', ascending: true);

      final phonemes = (rows as List).map((r) {
        final p = r['phonemes'] as Map<String, dynamic>?;
        return WordPhoneme(
          position: r['position'] as int,
          graphemeText: r['grapheme_text'] as String,
          ipaSymbol: p?['ipa_symbol'] as String? ?? '',
          audioIsolatedUrl: p?['audio_isolated_url'] as String?,
          audioHeldUrl: p?['audio_held_url'] as String?,
          isElongatable: p?['is_elongatable'] as bool? ?? false,
        );
      }).toList();

      // Don't rely on the server-side .order() alone — sort explicitly
      // here as a guaranteed safety net. Your word_phonemes.position
      // values are correct in the DB, but ordering can silently not
      // apply as expected once a query has an embedded relation
      // (phonemes!phoneme_id(...) above) mixed in.
      phonemes.sort((a, b) => a.position.compareTo(b.position));
      return phonemes;
    } catch (e) {
      debugPrint('Error fetching phonemes for $wordId: $e');
      return [];
    }
  }

  /// Real stroke data from `letterforms`, falling back to a small built-in
  /// placeholder set for capital A-Z ONLY so Level 1 is testable before the
  /// real stroke-recording task (design doc Section 6/7) is done. Every
  /// other letter with no DB row is left with an empty list, which
  /// `_hydrateContent` treats as "not ready" and filters out.
  /// The stroke-recording tool's canvas is 400x400 and `letterforms
  /// .stroke_path` stores raw canvas coordinates in that space, e.g.
  /// "M 200,70 L 260,330" — NOT normalized 0..1. This divides every
  /// coordinate down into the 0..1 space the rest of this pipeline (and
  /// `_SandTracePainter`'s `_denorm`) expects.
  static const double _letterformCoordSpace = 400.0;

  /// Parses one `letterforms.stroke_path` value into normalized points.
  /// Primary format is an SVG-style path string ("M x,y L x,y L x,y ...").
  /// A plain JSON array of [x,y] pairs is also accepted for back-compat,
  /// in case any row ever gets authored that way instead.
  static List<Offset01> _parseStrokePath(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return const [];

    if (trimmed.startsWith('[')) {
      try {
        final decoded = jsonDecode(trimmed) as List;
        return decoded
            .map((p) => Offset01(
          (p[0] as num).toDouble() / _letterformCoordSpace,
          (p[1] as num).toDouble() / _letterformCoordSpace,
        ))
            .toList();
      } catch (_) {
        // Not valid JSON after all — fall through to SVG-path parsing.
      }
    }

    final segments = trimmed
        .replaceAll('M', '')
        .split('L')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty);

    final points = <Offset01>[];
    for (final seg in segments) {
      final parts = seg.split(',');
      if (parts.length != 2) continue;
      final x = double.tryParse(parts[0].trim());
      final y = double.tryParse(parts[1].trim());
      if (x == null || y == null) continue;
      points.add(
          Offset01(x / _letterformCoordSpace, y / _letterformCoordSpace));
    }
    return points;
  }

  /// Extracts the "bare letter" placeholder-lookup key from a `word_text`
  /// value, regardless of naming convention. The real DB now stores
  /// letters as 'A_upper' / 'b_lower' (not bare 'A' / 'b'), but
  /// `devPlaceholderCapitalStrokes` below is keyed by the bare capital
  /// letter only ('A'..'Z'). Without this, EVERY capital_formation and
  /// lowercase_formation item silently fails to hydrate (fetchStrokes
  /// returns empty because `devPlaceholderCapitalStrokes['A_upper']`
  /// doesn't exist), even though the real intent was clearly a fallback
  /// for plain 'A' — this was quietly dropping most single-letter items
  /// from every session.
  static String bareLetter(String t) {
    final m = RegExp(r'^([A-Za-z])_(upper|lower)$').firstMatch(t);
    if (m == null) return t;
    return m.group(2) == 'upper'
        ? m.group(1)!.toUpperCase()
        : m.group(1)!.toLowerCase();
  }
  static String _placeholderKeyFor(String wordText) {
    final upperMatch = RegExp(r'^([A-Za-z])_upper$').firstMatch(wordText);
    if (upperMatch != null) return upperMatch.group(1)!.toUpperCase();
    final lowerMatch = RegExp(r'^([A-Za-z])_lower$').firstMatch(wordText);
    if (lowerMatch != null) return '_none_'; // no placeholder for lowercase: skip, don't fake
    // Already a bare letter (or some other convention) — use as-is,
    // uppercased, since the placeholder map only has capital keys.
    return wordText.toUpperCase();
  }

  static Future<List<LetterStroke>> fetchStrokes(
      String wordId, String text) async {
    try {
      final rows = await supabase
          .from('letterforms')
          .select('stroke_order, stroke_path, start_x, start_y')
          .eq('word_id', wordId)
          .order('stroke_order');

      if ((rows as List).isNotEmpty) {
        final strokes = <LetterStroke>[];
        for (final r in rows) {
          final points = _parseStrokePath(r['stroke_path'] as String? ?? '');
          if (points.length < 2) continue; // unusable — skip this stroke
          strokes.add(
              LetterStroke(order: r['stroke_order'] as int, points: points));
        }
        if (strokes.isNotEmpty) return strokes;
      }
    } catch (e) {
      debugPrint('Error fetching letterforms for $wordId: $e');
    }

    return devPlaceholderCapitalStrokes[_placeholderKeyFor(text)] ?? const [];
  }

  static Future<LetterTraceContent?> _fetchMirrorDistractor(
      String activityWordId) async {
    try {
      final row = await supabase
          .from('activity_word_options')
          .select(
          'option_word_id, words!option_word_id ( id, word_text, content_type )')
          .eq('activity_word_id', activityWordId)
          .eq('is_correct', false)
          .maybeSingle();
      final wordRow = row?['words'] as Map<String, dynamic>?;
      if (wordRow == null) return null;
      // Mirror is visual-only: no strokes needed, just its display text.
      return LetterTraceContent(
        wordId: wordRow['id'] as String,
        text: wordRow['word_text'] as String? ?? '',
        contentType: 'letter',
        phonemes: const [],
        strokes: const [],
      );
    } catch (e) {
      debugPrint('Error fetching tricky-pair mirror for $activityWordId: $e');
      return null;
    }
  }

  // ── TEMPORARY dev-only placeholder strokes ──────────────────────────
  //
  // Simple block-letter approximations for capital A-Z, normalized 0..1,
  // used ONLY when `letterforms` has no row yet. These are NOT accurate
  // handwriting-formation data and must never be treated as production
  // content — they exist purely so Level 1 can be play-tested before the
  // real stroke-recording task (design doc Section 6/7) is complete.
  // Delete entries here as real `letterforms` rows are added; the DB
  // always takes priority (see `fetchStrokes` above).
  static final Map<String, List<LetterStroke>> devPlaceholderCapitalStrokes = {
    'A': [
      LetterStroke(order: 1, points: const [
        Offset01(0.1, 0.9),
        Offset01(0.5, 0.1),
        Offset01(0.9, 0.9)
      ]),
      LetterStroke(
          order: 2, points: const [Offset01(0.28, 0.6), Offset01(0.72, 0.6)]),
    ],
    'B': [
      LetterStroke(
          order: 1, points: const [Offset01(0.2, 0.1), Offset01(0.2, 0.9)]),
      LetterStroke(order: 2, points: const [
        Offset01(0.2, 0.1),
        Offset01(0.65, 0.1),
        Offset01(0.75, 0.28),
        Offset01(0.65, 0.5),
        Offset01(0.2, 0.5),
      ]),
      LetterStroke(order: 3, points: const [
        Offset01(0.2, 0.5),
        Offset01(0.7, 0.5),
        Offset01(0.8, 0.7),
        Offset01(0.7, 0.9),
        Offset01(0.2, 0.9),
      ]),
    ],
    'C': [
      LetterStroke(order: 1, points: const [
        Offset01(0.85, 0.22),
        Offset01(0.55, 0.1),
        Offset01(0.2, 0.3),
        Offset01(0.2, 0.7),
        Offset01(0.55, 0.9),
        Offset01(0.85, 0.78),
      ]),
    ],
    'D': [
      LetterStroke(
          order: 1, points: const [Offset01(0.2, 0.1), Offset01(0.2, 0.9)]),
      LetterStroke(order: 2, points: const [
        Offset01(0.2, 0.1),
        Offset01(0.6, 0.1),
        Offset01(0.85, 0.5),
        Offset01(0.6, 0.9),
        Offset01(0.2, 0.9),
      ]),
    ],
    'E': [
      LetterStroke(order: 1, points: const [
        Offset01(0.75, 0.1),
        Offset01(0.25, 0.1),
        Offset01(0.25, 0.9),
        Offset01(0.75, 0.9)
      ]),
      LetterStroke(
          order: 2, points: const [Offset01(0.25, 0.5), Offset01(0.65, 0.5)]),
    ],
    'F': [
      LetterStroke(order: 1, points: const [
        Offset01(0.75, 0.1),
        Offset01(0.25, 0.1),
        Offset01(0.25, 0.9)
      ]),
      LetterStroke(
          order: 2, points: const [Offset01(0.25, 0.5), Offset01(0.65, 0.5)]),
    ],
    'G': [
      LetterStroke(order: 1, points: const [
        Offset01(0.85, 0.22),
        Offset01(0.55, 0.1),
        Offset01(0.2, 0.3),
        Offset01(0.2, 0.7),
        Offset01(0.55, 0.9),
        Offset01(0.85, 0.75),
        Offset01(0.85, 0.55),
        Offset01(0.55, 0.55),
      ]),
    ],
    'H': [
      LetterStroke(
          order: 1, points: const [Offset01(0.22, 0.1), Offset01(0.22, 0.9)]),
      LetterStroke(
          order: 2, points: const [Offset01(0.78, 0.1), Offset01(0.78, 0.9)]),
      LetterStroke(
          order: 3, points: const [Offset01(0.22, 0.5), Offset01(0.78, 0.5)]),
    ],
    'I': [
      LetterStroke(
          order: 1, points: const [Offset01(0.5, 0.1), Offset01(0.5, 0.9)]),
    ],
    'J': [
      LetterStroke(order: 1, points: const [
        Offset01(0.7, 0.1),
        Offset01(0.7, 0.7),
        Offset01(0.5, 0.9),
        Offset01(0.3, 0.75),
      ]),
    ],
    'K': [
      LetterStroke(
          order: 1, points: const [Offset01(0.22, 0.1), Offset01(0.22, 0.9)]),
      LetterStroke(order: 2, points: const [
        Offset01(0.78, 0.1),
        Offset01(0.22, 0.5),
        Offset01(0.78, 0.9)
      ]),
    ],
    'L': [
      LetterStroke(order: 1, points: const [
        Offset01(0.25, 0.1),
        Offset01(0.25, 0.9),
        Offset01(0.75, 0.9)
      ]),
    ],
    'M': [
      LetterStroke(order: 1, points: const [
        Offset01(0.15, 0.9),
        Offset01(0.15, 0.1),
        Offset01(0.5, 0.55),
        Offset01(0.85, 0.1),
        Offset01(0.85, 0.9),
      ]),
    ],
    'N': [
      LetterStroke(order: 1, points: const [
        Offset01(0.2, 0.9),
        Offset01(0.2, 0.1),
        Offset01(0.8, 0.9),
        Offset01(0.8, 0.1),
      ]),
    ],
    'O': [
      LetterStroke(order: 1, points: const [
        Offset01(0.5, 0.1),
        Offset01(0.85, 0.5),
        Offset01(0.5, 0.9),
        Offset01(0.15, 0.5),
        Offset01(0.5, 0.1),
      ]),
    ],
    'P': [
      LetterStroke(
          order: 1, points: const [Offset01(0.22, 0.1), Offset01(0.22, 0.9)]),
      LetterStroke(order: 2, points: const [
        Offset01(0.22, 0.1),
        Offset01(0.65, 0.1),
        Offset01(0.78, 0.3),
        Offset01(0.65, 0.5),
        Offset01(0.22, 0.5),
      ]),
    ],
    'Q': [
      LetterStroke(order: 1, points: const [
        Offset01(0.5, 0.1),
        Offset01(0.85, 0.5),
        Offset01(0.5, 0.9),
        Offset01(0.15, 0.5),
        Offset01(0.5, 0.1),
      ]),
      LetterStroke(
          order: 2, points: const [Offset01(0.55, 0.65), Offset01(0.85, 0.95)]),
    ],
    'R': [
      LetterStroke(
          order: 1, points: const [Offset01(0.22, 0.1), Offset01(0.22, 0.9)]),
      LetterStroke(order: 2, points: const [
        Offset01(0.22, 0.1),
        Offset01(0.65, 0.1),
        Offset01(0.78, 0.3),
        Offset01(0.65, 0.5),
        Offset01(0.22, 0.5),
      ]),
      LetterStroke(
          order: 3, points: const [Offset01(0.4, 0.5), Offset01(0.8, 0.9)]),
    ],
    'S': [
      LetterStroke(order: 1, points: const [
        Offset01(0.8, 0.22),
        Offset01(0.5, 0.1),
        Offset01(0.2, 0.28),
        Offset01(0.5, 0.5),
        Offset01(0.8, 0.72),
        Offset01(0.5, 0.9),
        Offset01(0.2, 0.78),
      ]),
    ],
    'T': [
      LetterStroke(
          order: 1, points: const [Offset01(0.15, 0.1), Offset01(0.85, 0.1)]),
      LetterStroke(
          order: 2, points: const [Offset01(0.5, 0.1), Offset01(0.5, 0.9)]),
    ],
    'U': [
      LetterStroke(order: 1, points: const [
        Offset01(0.2, 0.1),
        Offset01(0.2, 0.65),
        Offset01(0.5, 0.9),
        Offset01(0.8, 0.65),
        Offset01(0.8, 0.1),
      ]),
    ],
    'V': [
      LetterStroke(order: 1, points: const [
        Offset01(0.15, 0.1),
        Offset01(0.5, 0.9),
        Offset01(0.85, 0.1)
      ]),
    ],
    'W': [
      LetterStroke(order: 1, points: const [
        Offset01(0.1, 0.1),
        Offset01(0.3, 0.9),
        Offset01(0.5, 0.45),
        Offset01(0.7, 0.9),
        Offset01(0.9, 0.1),
      ]),
    ],
    'X': [
      LetterStroke(
          order: 1, points: const [Offset01(0.2, 0.1), Offset01(0.8, 0.9)]),
      LetterStroke(
          order: 2, points: const [Offset01(0.8, 0.1), Offset01(0.2, 0.9)]),
    ],
    'Y': [
      LetterStroke(order: 1, points: const [
        Offset01(0.15, 0.1),
        Offset01(0.5, 0.5),
        Offset01(0.85, 0.1)
      ]),
      LetterStroke(
          order: 2, points: const [Offset01(0.5, 0.5), Offset01(0.5, 0.9)]),
    ],
    'Z': [
      LetterStroke(order: 1, points: const [
        Offset01(0.18, 0.1),
        Offset01(0.82, 0.1),
        Offset01(0.18, 0.9),
        Offset01(0.82, 0.9),
      ]),
    ],
  };
}